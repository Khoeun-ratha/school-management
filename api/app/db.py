"""Storage: schema, connection helpers, password hashing and demo seed data.

Runs on MySQL/MariaDB when DATABASE_URL is mysql://user:password@host:3306/database (the school's
server on this PC, opened with Navicat), otherwise on a SQLite file (used by the tests).
The rest of the code writes SQLite-style SQL with `?` placeholders; `MysqlConnection` translates it.
"""
from __future__ import annotations

import datetime as dt
import hashlib
import os
import random
import secrets
import re
import sqlite3
from zoneinfo import ZoneInfo

DEFAULT_DB = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "educonnect.db")

SUBJECTS = ["Mathematics", "Physics", "English", "Chemistry", "Biology", "History"]
SECTIONS = ["10-A", "11-B"]
PERIODS = [(480, 530), (540, 590), (610, 660), (670, 720), (780, 830)]  # minutes after midnight

SCHEMA = """
CREATE TABLE IF NOT EXISTS users(
  id INTEGER PRIMARY KEY, email TEXT NOT NULL UNIQUE COLLATE NOCASE, login_id TEXT UNIQUE COLLATE NOCASE,
  password_hash TEXT NOT NULL, role TEXT NOT NULL, name TEXT NOT NULL, phone TEXT,
  status TEXT NOT NULL DEFAULT 'active', created_at TEXT NOT NULL,
  must_change INTEGER NOT NULL DEFAULT 0, failed_logins INTEGER NOT NULL DEFAULT 0, locked_until TEXT, reset_requested_at TEXT);
CREATE TABLE IF NOT EXISTS sessions(
  token TEXT PRIMARY KEY, user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE, created_at TEXT NOT NULL,
  expires_at TEXT, last_used_at TEXT);
CREATE TABLE IF NOT EXISTS teachers(
  id INTEGER PRIMARY KEY, user_id INTEGER UNIQUE REFERENCES users(id), name TEXT NOT NULL, email TEXT NOT NULL,
  phone TEXT, subject TEXT NOT NULL, status TEXT NOT NULL DEFAULT 'Active');
CREATE TABLE IF NOT EXISTS students(
  id INTEGER PRIMARY KEY, user_id INTEGER UNIQUE REFERENCES users(id), student_no TEXT NOT NULL UNIQUE, name TEXT NOT NULL,
  section TEXT NOT NULL, dob TEXT, gender TEXT, status TEXT NOT NULL DEFAULT 'Active', enrolled_at TEXT NOT NULL);
CREATE TABLE IF NOT EXISTS guardians(
  student_id INTEGER NOT NULL REFERENCES students(id), parent_id INTEGER NOT NULL REFERENCES users(id),
  PRIMARY KEY(student_id, parent_id));
CREATE TABLE IF NOT EXISTS classes(
  id INTEGER PRIMARY KEY, subject TEXT NOT NULL, teacher_id INTEGER NOT NULL REFERENCES teachers(id), section TEXT NOT NULL,
  room TEXT NOT NULL, day INTEGER NOT NULL, start INTEGER NOT NULL, "end" INTEGER NOT NULL);
CREATE TABLE IF NOT EXISTS attendance(
  student_id INTEGER NOT NULL REFERENCES students(id), date TEXT NOT NULL, status TEXT NOT NULL,
  marked_by TEXT, marked_at TEXT, PRIMARY KEY(student_id, date));
CREATE TABLE IF NOT EXISTS assignments(
  id INTEGER PRIMARY KEY, teacher_id INTEGER NOT NULL REFERENCES teachers(id), subject TEXT NOT NULL, section TEXT NOT NULL,
  title TEXT NOT NULL, description TEXT, due TEXT NOT NULL, max_score INTEGER NOT NULL, created_at TEXT NOT NULL);
CREATE TABLE IF NOT EXISTS submissions(
  id INTEGER PRIMARY KEY, assignment_id INTEGER NOT NULL REFERENCES assignments(id) ON DELETE CASCADE,
  student_id INTEGER NOT NULL REFERENCES students(id), text TEXT, submitted_at TEXT NOT NULL,
  score INTEGER, feedback TEXT, graded_at TEXT, UNIQUE(assignment_id, student_id));
CREATE TABLE IF NOT EXISTS grades(
  student_id INTEGER NOT NULL REFERENCES students(id), subject TEXT NOT NULL,
  term1 REAL, mid REAL, term2 REAL, published INTEGER NOT NULL DEFAULT 0, PRIMARY KEY(student_id, subject));
CREATE TABLE IF NOT EXISTS fees(
  id INTEGER PRIMARY KEY, student_id INTEGER NOT NULL REFERENCES students(id), title TEXT NOT NULL, amount REAL NOT NULL,
  due TEXT NOT NULL, paid_at TEXT, method TEXT, receipt_no TEXT, reminded_at TEXT);
CREATE TABLE IF NOT EXISTS leaves(
  id INTEGER PRIMARY KEY, student_id INTEGER NOT NULL REFERENCES students(id), requested_by INTEGER NOT NULL REFERENCES users(id),
  from_date TEXT NOT NULL, to_date TEXT NOT NULL, type TEXT NOT NULL, reason TEXT NOT NULL,
  status TEXT NOT NULL DEFAULT 'pending', decided_by TEXT, note TEXT, created_at TEXT NOT NULL, decided_at TEXT);
CREATE TABLE IF NOT EXISTS announcements(
  id INTEGER PRIMARY KEY, title TEXT NOT NULL, body TEXT NOT NULL, audience TEXT NOT NULL,
  author_id INTEGER REFERENCES users(id), author_name TEXT NOT NULL, created_at TEXT NOT NULL);
CREATE TABLE IF NOT EXISTS events(
  id INTEGER PRIMARY KEY, title TEXT NOT NULL, date TEXT NOT NULL, time TEXT, location TEXT, description TEXT, category TEXT NOT NULL);
CREATE TABLE IF NOT EXISTS messages(
  id INTEGER PRIMARY KEY, from_id INTEGER NOT NULL REFERENCES users(id), to_id INTEGER NOT NULL REFERENCES users(id),
  text TEXT NOT NULL, sent_at TEXT NOT NULL, read INTEGER NOT NULL DEFAULT 0);
CREATE TABLE IF NOT EXISTS notifications(
  id INTEGER PRIMARY KEY, user_id INTEGER NOT NULL REFERENCES users(id), title TEXT NOT NULL, body TEXT,
  icon TEXT, link TEXT, created_at TEXT NOT NULL, read INTEGER NOT NULL DEFAULT 0);
CREATE TABLE IF NOT EXISTS activity(id INTEGER PRIMARY KEY, text TEXT NOT NULL, icon TEXT, created_at TEXT NOT NULL);
CREATE TABLE IF NOT EXISTS changes(
  id INTEGER PRIMARY KEY, kind TEXT NOT NULL, topic TEXT, user_id INTEGER, payload TEXT, created_at TEXT NOT NULL);
"""

def mysql_schema() -> list[str]:
    """SCHEMA for MySQL/MariaDB: auto-increment ids, VARCHAR where a column is a key or has a default,
    backticks around the reserved column names `read` and `end`."""
    long_text = {"description", "text", "body", "payload", "reason", "note", "feedback"}
    out = []
    for stmt in SCHEMA.strip().split(";"):
        if not stmt.strip():
            continue
        t = stmt.replace("id INTEGER PRIMARY KEY", "id INT AUTO_INCREMENT PRIMARY KEY")
        t = t.replace(" COLLATE NOCASE", "").replace(" REAL", " DOUBLE").replace('"end"', "`end`")
        t = re.sub(r"\bread INTEGER", "`read` INTEGER", t)
        t = re.sub(r"\b(\w+) TEXT\b", lambda m: f"{m.group(1)} {'TEXT' if m.group(1) in long_text else 'VARCHAR(255)'}", t)
        out.append(t.strip() + " ENGINE=InnoDB DEFAULT CHARSET=utf8mb4")
    return out


class MysqlConnection:
    """MySQL/MariaDB connection with the small subset of the sqlite3 API this app uses."""

    def __init__(self, url: str):
        import pymysql
        from urllib.parse import unquote, urlparse
        u = urlparse(url)
        self.database = unquote(u.path.lstrip("/"))
        self._con = pymysql.connect(host=u.hostname or "127.0.0.1", port=u.port or 3306, user=unquote(u.username or "root"),
                                    password=unquote(u.password or ""), database=self.database or None, charset="utf8mb4",
                                    autocommit=True, cursorclass=pymysql.cursors.DictCursor, connect_timeout=10)

    @staticmethod
    def translate(sql: str) -> str:
        s = sql.replace("%", "%%")
        s = re.sub(r"(\w+) IS NOT \?", r"NOT (\1 <=> ?)", s)
        s = re.sub(r"(\w+) IS \?", r"\1 <=> ?", s)
        s = s.replace("?", "%s").replace('"end"', "`end`")
        s = re.sub(r"(?<![\w`.'])read\b", "`read`", s)  # column name; MySQL reserves READ
        s = re.sub(r"^\s*INSERT OR IGNORE INTO", "INSERT IGNORE INTO", s, flags=re.I)
        s = re.sub(r"ON CONFLICT\s*\([^)]*\)\s*DO UPDATE SET", "ON DUPLICATE KEY UPDATE", s)
        s = re.sub(r"excluded\.(\w+)", r"VALUES(\1)", s)
        return s

    def execute(self, sql: str, args=()):
        cur = self._con.cursor()
        cur.execute(self.translate(sql), tuple(args) or None)
        return cur

    def executescript(self, script) -> None:
        for stmt in (script if isinstance(script, list) else script.split(";")):
            if stmt.strip():
                self._con.cursor().execute(stmt)

    def close(self) -> None:
        self._con.close()


def is_mysql(path: str) -> bool:
    return path.startswith(("mysql://", "mariadb://"))


def create_mysql_database(url: str) -> None:
    """Creates the database named in a mysql:// URL if it doesn't exist yet."""
    from urllib.parse import urlparse
    u = urlparse(url)
    name = u.path.lstrip("/")
    if not re.fullmatch(r"\w+", name or ""):
        raise ValueError("Use a database name made of letters, numbers and _ in DATABASE_URL")
    con = MysqlConnection(u._replace(path="").geturl())
    try:
        con.execute(f"CREATE DATABASE IF NOT EXISTS `{name}` CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci")
    finally:
        con.close()


def connect(path: str):
    """`path` is a mysql:// URL or a SQLite file path."""
    if is_mysql(path):
        return MysqlConnection(path)
    con = sqlite3.connect(path, check_same_thread=False, isolation_level=None, timeout=10)
    con.row_factory = sqlite3.Row
    con.execute("PRAGMA foreign_keys=ON")
    return con


def rows(con, sql, *args) -> list[dict]:
    return [dict(r) for r in con.execute(sql, args).fetchall()]


def one(con, sql, *args) -> dict | None:
    r = con.execute(sql, args).fetchone()
    return dict(r) if r else None


def scalar(con, sql, *args):
    r = con.execute(sql, args).fetchone()
    if r is None:
        return None
    return next(iter(r.values())) if isinstance(r, dict) else r[0]


# School time zone (EDU_TZ, e.g. Asia/Phnom_Penh); default: this PC's time zone.
_TZ = ZoneInfo(os.environ["EDU_TZ"]) if os.environ.get("EDU_TZ") else None


def now() -> str:
    return dt.datetime.now(_TZ).replace(microsecond=0, tzinfo=None).isoformat()


def today() -> dt.date:
    return dt.datetime.now(_TZ).date()


# ------------------------------------------------------------------ passwords --
# PBKDF2-SHA256 cost. Raise EDU_PBKDF2_ITERATIONS when the server is fast enough (OWASP suggests 600 000);
# existing hashes are upgraded automatically the next time each user logs in.
PBKDF2_ITERATIONS = int(os.environ.get("EDU_PBKDF2_ITERATIONS", "120000"))
_LEGACY_ITERATIONS = 120_000  # hashes stored as pbkdf2$salt$hash (before the cost was recorded)
PASSWORD_MIN, PASSWORD_MAX = 8, 128


def hash_password(pw: str, iterations: int | None = None) -> str:
    n = iterations or PBKDF2_ITERATIONS
    salt = secrets.token_hex(16)
    h = hashlib.pbkdf2_hmac("sha256", pw.encode(), bytes.fromhex(salt), n).hex()
    return f"pbkdf2_sha256${n}${salt}${h}"


def _parse_hash(stored: str) -> tuple[int, str, str] | None:
    parts = (stored or "").split("$")
    try:
        if len(parts) == 4 and parts[0] == "pbkdf2_sha256":
            return int(parts[1]), parts[2], parts[3]
        if len(parts) == 3 and parts[0] == "pbkdf2":
            return _LEGACY_ITERATIONS, parts[1], parts[2]
    except ValueError:
        pass
    return None


def check_password(pw: str, stored: str) -> bool:
    parsed = _parse_hash(stored)
    if not parsed or len(pw) > PASSWORD_MAX:
        return False
    n, salt, h = parsed
    calc = hashlib.pbkdf2_hmac("sha256", pw.encode(), bytes.fromhex(salt), n).hex()
    return secrets.compare_digest(calc, h)


def needs_rehash(stored: str) -> bool:
    parsed = _parse_hash(stored)
    return parsed is None or not stored.startswith("pbkdf2_sha256$") or parsed[0] != PBKDF2_ITERATIONS


# Hash of a random password: checked when the login is unknown so that a wrong login takes as long as a
# wrong password (the response time doesn't reveal which accounts exist).
DUMMY_HASH = hash_password(secrets.token_hex(8))


def password_problem(pw: str, *avoid: str | None) -> str | None:
    """Why a new password is not acceptable, or None."""
    if len(pw) < PASSWORD_MIN:
        return f"Use at least {PASSWORD_MIN} characters for the password"
    if len(pw) > PASSWORD_MAX:
        return f"Use at most {PASSWORD_MAX} characters for the password"
    if not re.search(r"[A-Za-z]", pw) or not re.search(r"\d", pw):
        return "Use both letters and numbers in the password"
    low = pw.lower()
    for a in avoid:
        if a and len(a) >= 3 and (a.lower() in low or low in a.lower()):
            return "The password can't contain your email, ID or name"
    return None


_TEMP_ALPHABET = "ABCDEFGHJKMNPQRSTUVWXYZabcdefghjkmnpqrstuvwxyz23456789"  # no 0/O, 1/l/I


def temp_password() -> str:
    """One-time password handed out by the office (the user must change it at first login)."""
    while True:
        pw = "".join(secrets.choice(_TEMP_ALPHABET) for _ in range(10))
        if re.search(r"[A-Za-z]", pw) and re.search(r"\d", pw):
            return pw


def token_hash(token: str) -> str:
    """Sessions are stored by the SHA-256 of their token, so a leaked database holds no usable tokens."""
    return hashlib.sha256(token.encode()).hexdigest()


def later(**delta) -> str:
    """now() plus a timedelta, in the same text format (comparable as strings)."""
    return (dt.datetime.fromisoformat(now()) + dt.timedelta(**delta)).isoformat()


# Columns added after the first release: (table, column, definition).
_ADDED_COLUMNS = [
    ("users", "must_change", "INTEGER NOT NULL DEFAULT 0"),
    ("users", "failed_logins", "INTEGER NOT NULL DEFAULT 0"),
    ("users", "locked_until", "TEXT"),
    ("users", "reset_requested_at", "TEXT"),
    ("sessions", "expires_at", "TEXT"),
    ("sessions", "last_used_at", "TEXT"),
]


def migrate(con, mysql: bool) -> None:
    """Brings a database created by an older version up to the current schema."""
    for table, col, definition in _ADDED_COLUMNS:
        if mysql:
            have = scalar(con, "SELECT COUNT(*) FROM information_schema.columns WHERE table_schema=DATABASE() AND table_name=? AND column_name=?", table, col)
            definition = definition.replace("TEXT", "VARCHAR(255)")
        else:
            have = any(r["name"] == col for r in rows(con, f"PRAGMA table_info({table})"))
        if not have:
            con.execute(f"ALTER TABLE {table} ADD COLUMN {col} {definition}")
            if (table, col) == ("sessions", "expires_at"):
                # Old sessions stored the raw token; they can't be matched any more. Users log in again.
                con.execute("DELETE FROM sessions")


# ----------------------------------------------------------------------- init --
def init_db(path: str, seed: bool = True) -> None:
    if is_mysql(path):
        create_mysql_database(path)
    con = connect(path)
    try:
        if is_mysql(path):
            con.executescript(mysql_schema())
            migrate(con, True)
            if seed and scalar(con, "SELECT COUNT(*) FROM users") == 0:
                seed_demo(con)
        else:
            con.execute("PRAGMA journal_mode=WAL")
            con.executescript(SCHEMA)
            migrate(con, False)
            if seed and scalar(con, "SELECT COUNT(*) FROM users") == 0:
                seed_demo(con)
    finally:
        con.close()


def school_days_before(d: dt.date, n: int) -> list[dt.date]:
    out, cur = [], d
    while len(out) < n:
        cur -= dt.timedelta(days=1)
        if cur.weekday() < 5:
            out.append(cur)
    return out


def seed_demo(con) -> None:
    rnd = random.Random(7)
    t0 = today()
    ts = now()
    cached: dict[str, str] = {}

    def pw(p):  # hashing is slow on purpose; reuse one hash per demo password
        if p not in cached:
            cached[p] = hash_password(p)
        return cached[p]

    def user(email, name, role, password, phone=None, login_id=None):
        cur = con.execute(
            "INSERT INTO users(email,login_id,password_hash,role,name,phone,status,created_at) VALUES(?,?,?,?,?,?, 'active', ?)",
            (email, login_id, pw(password), role, name, phone, ts))
        return cur.lastrowid

    con.execute("BEGIN")
    user("admin@educonnect.edu", "Principal Smith", "admin", "admin123", "+1 555 0100")

    teachers = [("James Anderson", "teacher@educonnect.edu", "Mathematics"),
                ("Sarah Lee", "sarah.lee@educonnect.edu", "Physics"),
                ("Robert Chen", "robert.chen@educonnect.edu", "English"),
                ("Emily Davis", "emily.davis@educonnect.edu", "Chemistry"),
                ("Michael Brown", "michael.brown@educonnect.edu", "Biology"),
                ("Laura Wilson", "laura.wilson@educonnect.edu", "History")]
    tid_by_subject = {}
    for i, (name, email, subj) in enumerate(teachers):
        phone = f"+1 555 02{i:02d}"
        uid = user(email, name, "teacher", "teacher123", phone)
        cur = con.execute("INSERT INTO teachers(user_id,name,email,phone,subject,status) VALUES(?,?,?,?,?, 'Active')",
                          (uid, name, email, phone, subj))
        tid_by_subject[subj] = cur.lastrowid

    kids = [("Michael Scott", "10-A", "M", "David Scott", "parent@educonnect.edu"),
            ("Tyler Lockwood", "10-A", "M", "Carol Lockwood", "carol.lockwood@mail.com"),
            ("Sarah Connor", "10-A", "F", "Linda Connor", "linda.connor@mail.com"),
            ("Liam Carter", "10-A", "M", "Mark Carter", "mark.carter@mail.com"),
            ("Olivia Brooks", "10-A", "F", "Rachel Brooks", "rachel.brooks@mail.com"),
            ("Noah Patel", "10-A", "M", "Raj Patel", "raj.patel@mail.com"),
            ("Ava Nguyen", "11-B", "F", "Hoa Nguyen", "hoa.nguyen@mail.com"),
            ("Ethan Rivera", "11-B", "M", "Maria Rivera", "maria.rivera@mail.com"),
            ("Mia Thompson", "11-B", "F", "Paul Thompson", "paul.thompson@mail.com"),
            ("Lucas Kim", "11-B", "M", "Jin Kim", "jin.kim@mail.com"),
            ("Sophia Rossi", "11-B", "F", "Marco Rossi", "marco.rossi@mail.com"),
            ("Daniel Okafor", "11-B", "M", "Grace Okafor", "grace.okafor@mail.com")]
    sids = []
    for i, (name, section, gender, pname, pemail) in enumerate(kids):
        no = "STU-2024-0891" if i == 0 else f"STU-2024-{900 + i:04d}"
        semail = "student@educonnect.edu" if i == 0 else f"{name.lower().replace(' ', '.')}@student.educonnect.edu"
        suid = user(semail, name, "student", "student123", None, no)
        year = 2010 if section == "10-A" else 2009
        dob = dt.date(year, 1 + (i * 5) % 12, 1 + (i * 7) % 27).isoformat()
        cur = con.execute("INSERT INTO students(user_id,student_no,name,section,dob,gender,status,enrolled_at) VALUES(?,?,?,?,?,?, 'Active', ?)",
                          (suid, no, name, section, dob, gender, "2024-08-20"))
        sid = cur.lastrowid
        sids.append((sid, section))
        puid = user(pemail, pname, "parent", "parent123", f"+1 555 03{i:02d}")
        con.execute("INSERT INTO guardians(student_id,parent_id) VALUES(?,?)", (sid, puid))

    # Timetable: 5 periods a day, subjects rotate; sections are offset so no teacher clashes.
    for si, section in enumerate(SECTIONS):
        room = "Room 101" if section == "10-A" else "Room 204"
        for day in range(1, 6):
            for p, (s, e) in enumerate(PERIODS):
                subj = SUBJECTS[(day * 5 + p + si * 3) % 6]
                con.execute('INSERT INTO classes(subject,teacher_id,section,room,day,start,"end") VALUES(?,?,?,?,?,?,?)',
                            (subj, tid_by_subject[subj], section, room, day, s, e))

    # Attendance for the past 20 school days.
    for d in school_days_before(t0, 20):
        for sid, _ in sids:
            r = rnd.random()
            st = "A" if r < 0.05 else "L" if r < 0.12 else "P"
            con.execute("INSERT INTO attendance(student_id,date,status,marked_by,marked_at) VALUES(?,?,?,?,?)",
                        (sid, d.isoformat(), st, "James Anderson", d.isoformat() + "T08:05:00"))

    # Grades: term 1 and midterm published, term 2 not entered yet.
    for sid, _ in sids:
        base = rnd.randint(68, 92)
        for subj in SUBJECTS:
            con.execute("INSERT INTO grades(student_id,subject,term1,mid,term2,published) VALUES(?,?,?,?,NULL,1)",
                        (sid, subj, min(100, base + rnd.randint(-8, 8)), min(100, base + rnd.randint(-8, 8))))

    # Assignments and submissions.
    a_specs = [("Mathematics", "10-A", "Quadratic Equations Worksheet", "Solve problems 1-20 on page 84. Show your working.", 2, 20),
               ("Physics", "10-A", "Lab Report: Pendulum", "Write up the pendulum experiment with graphs.", 5, 30),
               ("English", "10-A", "Essay: A Book That Changed Me", "500 words. Typed, double spaced.", -1, 25),
               ("Biology", "10-A", "Cell Structure Diagram", "Label all organelles of an animal cell.", -4, 15),
               ("Mathematics", "11-B", "Calculus Practice Set", "Derivatives, problems 1-15.", 3, 20)]
    for subj, section, title, desc, due_in, mx in a_specs:
        due = dt.datetime.combine(t0 + dt.timedelta(days=due_in), dt.time(23, 59)).isoformat()
        created = dt.datetime.combine(t0 - dt.timedelta(days=7), dt.time(9, 0)).isoformat()
        cur = con.execute("INSERT INTO assignments(teacher_id,subject,section,title,description,due,max_score,created_at) VALUES(?,?,?,?,?,?,?,?)",
                          (tid_by_subject[subj], subj, section, title, desc, due, mx, created))
        aid = cur.lastrowid
        for sid, sec in sids:
            if sec != section or sid == sids[0][0] and due_in > 0:
                continue  # Michael still has the upcoming ones to do
            if rnd.random() < (0.9 if due_in < 0 else 0.4):
                graded = due_in < 0
                con.execute("INSERT INTO submissions(assignment_id,student_id,text,submitted_at,score,feedback,graded_at) VALUES(?,?,?,?,?,?,?)",
                            (aid, sid, "Submitted work.", created, rnd.randint(int(mx * .6), mx) if graded else None,
                             "Good work." if graded else None, ts if graded else None))

    # Fees.
    for i, (sid, _) in enumerate(sids):
        items = [("Term 1 Tuition", 1200, -60, True), ("Term 2 Tuition", 1200, 10, i % 2 == 1),
                 ("Lab Fee", 150, -5, i % 3 != 0), ("Sports Fee", 80, 20, i % 4 == 3)]
        for title, amount, due_in, paid in items:
            due = (t0 + dt.timedelta(days=due_in)).isoformat()
            cur = con.execute("INSERT INTO fees(student_id,title,amount,due) VALUES(?,?,?,?)", (sid, title, amount, due))
            if paid:
                fid = cur.lastrowid
                paid_at = dt.datetime.combine(t0 + dt.timedelta(days=min(due_in, 0) - 3), dt.time(10, 0))
                con.execute("UPDATE fees SET paid_at=?, method='Bank transfer', receipt_no=? WHERE id=?",
                            (paid_at.isoformat(), f"RC-{paid_at:%Y%m%d}-{fid:04d}", fid))

    # Leave requests.
    tyler, sarah = sids[1][0], sids[2][0]
    carol = scalar(con, "SELECT parent_id FROM guardians WHERE student_id=?", tyler)
    linda = scalar(con, "SELECT parent_id FROM guardians WHERE student_id=?", sarah)
    nxt = t0 + dt.timedelta(days=1)
    con.execute("INSERT INTO leaves(student_id,requested_by,from_date,to_date,type,reason,status,created_at) VALUES(?,?,?,?,?,?, 'pending', ?)",
                (tyler, carol, nxt.isoformat(), (nxt + dt.timedelta(days=1)).isoformat(), "Family", "Family wedding out of town.", ts))
    past = school_days_before(t0, 4)[-1]
    con.execute("INSERT INTO leaves(student_id,requested_by,from_date,to_date,type,reason,status,decided_by,created_at,decided_at) VALUES(?,?,?,?,?,?, 'approved', 'James Anderson', ?, ?)",
                (sarah, linda, past.isoformat(), past.isoformat(), "Sick", "Fever, doctor advised rest.", ts, ts))

    # Announcements and events.
    con.execute("INSERT INTO announcements(title,body,audience,author_id,author_name,created_at) VALUES(?,?,?,?,?,?)",
                ("Parent-Teacher Meeting", "Meetings are on Friday from 2 PM in the main hall. Please book a slot with your class teacher.", "all", 1, "Principal Smith", ts))
    con.execute("INSERT INTO announcements(title,body,audience,author_id,author_name,created_at) VALUES(?,?,?,?,?,?)",
                ("Staff Briefing", "Short staff briefing tomorrow at 7:40 AM in the staff room.", "teachers", 1, "Principal Smith", ts))
    con.execute("INSERT INTO announcements(title,body,audience,author_id,author_name,created_at) VALUES(?,?,?,?,?,?)",
                ("Midterm Results Published", "Midterm results are now available in the Grades section.", "students", 1, "Principal Smith", ts))
    for title, days, time, loc, cat, desc in [
        ("Science Fair", 6, "09:00", "Main Hall", "Academic", "Students present their science projects."),
        ("Parent-Teacher Meeting", 2, "14:00", "Main Hall", "Meeting", "Discuss your child's progress with teachers."),
        ("Sports Day", 15, "08:30", "Sports Ground", "Sports", "Annual inter-house sports competition."),
        ("Winter Break Begins", 20, None, "School", "Holiday", "School closes for winter break.")]:
        con.execute("INSERT INTO events(title,date,time,location,description,category) VALUES(?,?,?,?,?,?)",
                    (title, (t0 + dt.timedelta(days=days)).isoformat(), time, loc, desc, cat))

    # Messages and notifications.
    teacher_uid = scalar(con, "SELECT id FROM users WHERE email='teacher@educonnect.edu'")
    parent_uid = scalar(con, "SELECT id FROM users WHERE email='parent@educonnect.edu'")
    student_uid = scalar(con, "SELECT id FROM users WHERE email='student@educonnect.edu'")
    for f, t, text, read in [(parent_uid, teacher_uid, "Hello Mr. Anderson, how is Michael doing in maths?", 1),
                             (teacher_uid, parent_uid, "He is doing well! He should practise quadratic equations a bit more.", 0),
                             (student_uid, teacher_uid, "Sir, is problem 18 on the worksheet required?", 0)]:
        con.execute("INSERT INTO messages(from_id,to_id,text,sent_at,read) VALUES(?,?,?,?,?)", (f, t, text, ts, read))
    con.execute("INSERT INTO notifications(user_id,title,body,icon,link,created_at) VALUES(?,?,?,?,?,?)",
                (parent_uid, "Lab Fee overdue", "Michael Scott's Lab Fee ($150) is overdue.", "fees", "/fees", ts))
    con.execute("INSERT INTO notifications(user_id,title,body,icon,link,created_at) VALUES(?,?,?,?,?,?)",
                (1, "Leave request", "Carol Lockwood requested leave for Tyler Lockwood.", "leave", "/leaves", ts))
    con.execute("INSERT INTO activity(text,icon,created_at) VALUES(?,?,?)", ("Term 2 timetable published", "schedule", ts))
    con.execute("COMMIT")
