"""EduConnect REST API (FastAPI + SQLite).

Run:  uvicorn app.main:create_app --factory --port 8000
Docs: http://127.0.0.1:8000/docs
"""
from __future__ import annotations

import asyncio
import datetime as dt
import json
import math
import os
import secrets
from typing import Annotated, Literal

from fastapi import Depends, FastAPI, Header, HTTPException, Request
from pydantic import BaseModel, Field, StringConstraints

def _load_env_file() -> None:
    """Reads api/.env (KEY=VALUE lines, not in git): the database login and the service key live there.
    Real environment variables win."""
    path = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), ".env")
    if not os.path.exists(path):
        return
    for line in open(path, encoding="utf-8-sig"):
        line = line.strip()
        if line and not line.startswith("#") and "=" in line:
            k, v = line.split("=", 1)
            os.environ.setdefault(k.strip(), v.strip().strip('"').strip("'"))


_load_env_file()

from .db import (DEFAULT_DB, DUMMY_HASH, PASSWORD_MAX, SECTIONS, SUBJECTS, check_password, connect, hash_password,
                 init_db, is_mysql, later, needs_rehash, now, one, password_problem, rows, scalar, temp_password, today,
                 token_hash)

# Key the C# web server uses to read every live event (EDU_SERVICE_KEY in api/.env). The public
# development default is only for tests and quick local runs.
SERVICE_KEY = os.environ.get("EDU_SERVICE_KEY") or "dev-service-key"

# Sign-in rules.
SESSION_DAYS = float(os.environ.get("EDU_SESSION_DAYS", "30"))  # a session ends after this many days without use
LOCK_AFTER = int(os.environ.get("EDU_LOCK_AFTER", "5"))  # wrong passwords in a row before the account is locked
LOCK_MINUTES = float(os.environ.get("EDU_LOCK_MINUTES", "15"))
RESET_REQUEST_GAP = 15  # minutes between "forgot password" alerts to the office for the same account


# ------------------------------------------------------------------ live feed --
LIVE_POLL = float(os.environ.get("EDU_LIVE_POLL", "1"))  # seconds between checks while a client waits
LIVE_WAIT_MAX = float(os.environ.get("EDU_LIVE_WAIT", "25"))  # longest wait per /changes request


class Live:
    """Change log in the database, read by GET /changes (web server and phone apps).

    Stored in the database rather than in memory, so several API processes share it."""

    def __init__(self):
        self.path: str | None = None

    def publish(self, msg: dict, db=None) -> None:
        con = db or (connect(self.path) if self.path else None)
        if con is None:
            return
        try:
            cid = con.execute("INSERT INTO changes(kind,topic,user_id,payload,created_at) VALUES(?,?,?,?,?)",
                              (msg["type"], msg.get("topic"), msg.get("user_id"), json.dumps(msg), now())).lastrowid
            if cid and cid % 100 == 0:  # keep the log short
                con.execute("DELETE FROM changes WHERE id<?", (cid - 1000,))
        finally:
            if db is None:
                con.close()


live = Live()


def changed(topic: str) -> None:
    live.publish({"type": "change", "topic": topic})


def notify(db, user_id: int, title: str, body: str = "", icon: str = "info", link: str = "/") -> None:
    nid = db.execute("INSERT INTO notifications(user_id,title,body,icon,link,created_at) VALUES(?,?,?,?,?,?)",
                     (user_id, title, body, icon, link, now())).lastrowid
    live.publish({"type": "notify", "id": nid, "user_id": user_id, "title": title, "body": body, "icon": icon, "link": link}, db)


def log(db, text: str, icon: str = "info") -> None:
    db.execute("INSERT INTO activity(text,icon,created_at) VALUES(?,?,?)", (text, icon, now()))


# --------------------------------------------------------------- context/auth --
class Ctx:
    def __init__(self, db, user: dict):
        self.db, self.user = db, user
        self.id, self.role, self.name = user["id"], user["role"], user["name"]
        self.teacher = one(db, "SELECT * FROM teachers WHERE user_id=?", self.id) if self.role == "teacher" else None
        self.student = one(db, "SELECT * FROM students WHERE user_id=?", self.id) if self.role == "student" else None
        self.children = [r["student_id"] for r in rows(db, "SELECT student_id FROM guardians WHERE parent_id=?", self.id)] \
            if self.role == "parent" else []

    def sections(self) -> list[str]:
        if self.role == "admin":
            return list(SECTIONS_ALL(self.db))
        if self.teacher:
            return [r["section"] for r in rows(self.db, "SELECT DISTINCT section FROM classes WHERE teacher_id=? ORDER BY section", self.teacher["id"])]
        if self.student:
            return [self.student["section"]]
        if self.children:
            return [r["section"] for r in rows(self.db, f"SELECT DISTINCT section FROM students WHERE id IN ({qs(self.children)})", *self.children)]
        return []

    def student_ids(self) -> list[int]:
        if self.role == "admin":
            return [r["id"] for r in rows(self.db, "SELECT id FROM students")]
        if self.role == "teacher":
            secs = self.sections()
            return [r["id"] for r in rows(self.db, f"SELECT id FROM students WHERE section IN ({qs(secs)})", *secs)] if secs else []
        if self.student:
            return [self.student["id"]]
        return list(self.children)

    def require(self, *roles: str) -> None:
        if self.role not in roles:
            raise HTTPException(403, "You don't have permission for this action")

    def require_student(self, sid: int) -> dict:
        st = one(self.db, "SELECT * FROM students WHERE id=?", sid)
        if not st or sid not in self.student_ids():
            raise HTTPException(404, "Student not found")
        return st


def SECTIONS_ALL(db) -> list[str]:
    found = [r["section"] for r in rows(db, "SELECT DISTINCT section FROM students UNION SELECT DISTINCT section FROM classes")]
    return sorted(set(found) | set(SECTIONS))


DAYS = ["", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday"]


def qs(items) -> str:
    return ",".join("?" * len(items)) or "NULL"


def get_db(request: Request):
    con = connect(request.app.state.db_path)
    try:
        yield con
    finally:
        con.close()


def bearer(authorization: str | None) -> str:
    return (authorization or "").removeprefix("Bearer ").strip()


def session_user(db, token: str) -> dict | None:
    """The active user signed in with `token`, or None. Keeps the session alive (sliding expiry)."""
    if not token:
        return None
    u = one(db, "SELECT u.*, s.token AS session_key, s.expires_at AS session_expires, s.last_used_at AS session_used "
                "FROM sessions s JOIN users u ON u.id=s.user_id WHERE s.token=?", token_hash(token))
    if not u:
        return None
    t = now()
    if u["session_expires"] and u["session_expires"] <= t:
        db.execute("DELETE FROM sessions WHERE token=?", (u["session_key"],))
        return None
    if u["status"] != "active":
        return None
    if not u["session_used"] or u["session_used"] < later(hours=-1):  # write at most once an hour
        db.execute("UPDATE sessions SET last_used_at=?, expires_at=? WHERE token=?", (t, later(days=SESSION_DAYS), u["session_key"]))
    return u


# What a user with a one-time password may do before choosing their own password.
MUST_CHANGE_ALLOWED = {("GET", "/me"), ("POST", "/me/password")}


def ctx(request: Request, db=Depends(get_db), authorization: str | None = Header(None)) -> Ctx:
    u = session_user(db, bearer(authorization))
    if not u:
        raise HTTPException(401, "Not signed in")
    route = getattr(request.scope.get("route"), "path", request.url.path)
    if u["must_change"] and (request.method, route) not in MUST_CHANGE_ALLOWED:
        raise HTTPException(403, "Choose a new password first: your current password is a one-time password from the school office")
    return Ctx(db, u)


def public_user(u: dict) -> dict:
    out = {k: u[k] for k in ("id", "name", "email", "role", "phone", "login_id", "status")}
    out["must_change_password"] = bool(u.get("must_change"))
    return out


# ------------------------------------------------------------------- helpers --
def fee_status(f: dict) -> str:
    if f["paid_at"]:
        return "paid"
    return "overdue" if f["due"] < today().isoformat() else "pending"


def fee_out(db, f: dict) -> dict:
    s = one(db, "SELECT name, section, student_no FROM students WHERE id=?", f["student_id"])
    return {**f, "status": fee_status(f), "student_name": s["name"], "section": s["section"], "student_no": s["student_no"]}


def parents_of(db, sid: int) -> list[int]:
    return [r["parent_id"] for r in rows(db, "SELECT parent_id FROM guardians WHERE student_id=?", sid)]


def admins(db) -> list[int]:
    return [r["id"] for r in rows(db, "SELECT id FROM users WHERE role='admin' AND status='active'")]


def section_teacher_users(db, section: str) -> list[int]:
    return [r["user_id"] for r in rows(db, "SELECT DISTINCT t.user_id FROM classes c JOIN teachers t ON t.id=c.teacher_id "
                                           "WHERE c.section=? AND t.user_id IS NOT NULL", section)]


def section_student_users(db, section: str) -> list[int]:
    return [r["user_id"] for r in rows(db, "SELECT user_id FROM students WHERE section=? AND status='Active' AND user_id IS NOT NULL", section)]


def section_parent_users(db, section: str) -> list[int]:
    return [r["parent_id"] for r in rows(db, "SELECT DISTINCT g.parent_id FROM guardians g JOIN students s ON s.id=g.student_id "
                                             "WHERE s.section=? AND s.status='Active'", section)]


def on_leave(db, sid: int, date: str) -> bool:
    return bool(scalar(db, "SELECT 1 FROM leaves WHERE student_id=? AND status='approved' AND from_date<=? AND to_date>=?", sid, date, date))


def attendance_summary(db, sid: int, days: int = 30) -> dict:
    since = (today() - dt.timedelta(days=days)).isoformat()
    recs = rows(db, "SELECT status FROM attendance WHERE student_id=? AND date>=?", sid, since)
    p = sum(r["status"] == "P" for r in recs)
    late = sum(r["status"] == "L" for r in recs)
    a = sum(r["status"] == "A" for r in recs)
    total = len(recs)
    return {"present": p, "late": late, "absent": a, "total": total,
            "rate": round((p + late) * 100 / total, 1) if total else None}


def letter(score: float | None) -> str:
    if score is None:
        return "-"
    for cut, l in [(93, "A"), (90, "A-"), (87, "B+"), (83, "B"), (80, "B-"), (77, "C+"), (73, "C"), (70, "C-"), (65, "D")]:
        if score >= cut:
            return l
    return "F"


def gpa_points(score: float) -> float:
    for cut, g in [(93, 4.0), (90, 3.7), (87, 3.3), (83, 3.0), (80, 2.7), (77, 2.3), (73, 2.0), (70, 1.7), (65, 1.0)]:
        if score >= cut:
            return g
    return 0.0


def grade_rows(db, sid: int, published_only: bool) -> list[dict]:
    out = []
    for g in rows(db, "SELECT * FROM grades WHERE student_id=? ORDER BY subject", sid):
        if published_only and not g["published"]:
            out.append({"subject": g["subject"], "term1": None, "mid": None, "term2": None, "average": None,
                        "letter": "-", "published": False})
            continue
        vals = [v for v in (g["term1"], g["mid"], g["term2"]) if v is not None]
        avg = round(sum(vals) / len(vals), 1) if vals else None
        out.append({**{k: g[k] for k in ("subject", "term1", "mid", "term2")}, "average": avg, "letter": letter(avg),
                    "published": bool(g["published"])})
    return out


def student_overall(db, sid: int, published_only: bool = True) -> float | None:
    avgs = [g["average"] for g in grade_rows(db, sid, published_only) if g["average"] is not None]
    return round(sum(avgs) / len(avgs), 1) if avgs else None


def gpa(db, sid: int) -> float | None:
    avgs = [g["average"] for g in grade_rows(db, sid, True) if g["average"] is not None]
    return round(sum(gpa_points(a) for a in avgs) / len(avgs), 2) if avgs else None


def rank(db, sid: int) -> int | None:
    st = one(db, "SELECT section FROM students WHERE id=?", sid)
    scores = []
    for r in rows(db, "SELECT id FROM students WHERE section=? AND status='Active'", st["section"]):
        o = student_overall(db, r["id"])
        if o is not None:
            scores.append((o, r["id"]))
    scores.sort(reverse=True)
    for i, (_, s) in enumerate(scores):
        if s == sid:
            return i + 1
    return None


def class_out(db, c: dict) -> dict:
    t = one(db, "SELECT name FROM teachers WHERE id=?", c["teacher_id"])
    return {**c, "teacher_name": t["name"] if t else "-"}


def clash(db, c: dict, exclude_id: int | None) -> str | None:
    for o in rows(db, 'SELECT * FROM classes WHERE day=? AND start<? AND "end">? AND id IS NOT ?', c["day"], c["end"], c["start"], exclude_id):
        if o["room"].lower() == c["room"].lower():
            return f"{o['room']} is already used by {o['subject']} ({o['section']}) at that time"
        if o["teacher_id"] == c["teacher_id"]:
            return f"The teacher already teaches {o['subject']} ({o['section']}) at that time"
        if o["section"] == c["section"]:
            return f"Grade {o['section']} already has {o['subject']} at that time"
    return None


def student_out(db, s: dict) -> dict:
    parents = rows(db, "SELECT u.id, u.name, u.email, u.phone FROM guardians g JOIN users u ON u.id=g.parent_id WHERE g.student_id=?", s["id"])
    login = one(db, "SELECT email, status FROM users WHERE id=?", s["user_id"]) if s["user_id"] else None
    return {**s, "parents": parents, "login_email": login["email"] if login else None}


def assignment_out(db, a: dict, sid: int | None = None) -> dict:
    total = scalar(db, "SELECT COUNT(*) FROM students WHERE section=? AND status='Active'", a["section"])
    # Only students still in the class: the same people as the roster and the "students" total.
    handed_in = ("SELECT COUNT(*) FROM submissions x JOIN students s ON s.id=x.student_id "
                 "WHERE x.assignment_id=? AND s.section=? AND s.status='Active'")
    subs = scalar(db, handed_in, a["id"], a["section"])
    graded = scalar(db, handed_in + " AND x.score IS NOT NULL", a["id"], a["section"])
    t = one(db, "SELECT name FROM teachers WHERE id=?", a["teacher_id"])
    out = {**a, "teacher_name": t["name"] if t else "-", "students": total, "submitted": subs, "graded": graded}
    if sid is not None:
        out["submission"] = one(db, "SELECT * FROM submissions WHERE assignment_id=? AND student_id=?", a["id"], sid)
    return out


def school_now() -> dt.datetime:
    """The school's wall clock (EDU_TZ), which may differ from the server's."""
    return dt.datetime.fromisoformat(now())


def check_dob(dob: str | None) -> None:
    if dob and parse_date(dob, "date of birth") >= today():
        raise HTTPException(422, "Date of birth must be in the past")


def check_subject(subject: str) -> None:
    if subject not in SUBJECTS:
        raise HTTPException(422, "Unknown subject")


def credentials(role: str, login: str, password: str, name: str) -> dict:
    return {"role": role, "login": login, "password": password, "name": name}


def parse_date(s: str, field: str) -> dt.date:
    try:
        return dt.date.fromisoformat(s)
    except ValueError:
        raise HTTPException(422, f"Invalid {field}")


# ---------------------------------------------------------------- body models --
def text(min_length: int = 0, max_length: int = 200):
    """Text without surrounding spaces. MySQL's VARCHAR columns hold 255 characters, so every field has a limit."""
    return Annotated[str, StringConstraints(strip_whitespace=True, min_length=min_length, max_length=max_length)]


Name, Email, Phone, Section, Title = text(2, 120), text(0, 200), text(0, 40), text(1, 20), text(3, 150)


class LoginIn(BaseModel):
    login: str = Field(max_length=200)
    password: str = Field(max_length=PASSWORD_MAX)


class ForgotIn(BaseModel):
    login: str = Field(max_length=200)


class RegisterIn(BaseModel):
    name: Name
    email: Email
    password: str = Field(max_length=PASSWORD_MAX)
    role: Literal["parent", "student"]
    phone: Phone | None = None
    student_no: Email | None = None  # the student's ID (own ID for students, child's ID for parents)


class ProfileIn(BaseModel):
    email: Email
    phone: Phone | None = None


class PasswordIn(BaseModel):
    current: str = Field(max_length=PASSWORD_MAX)
    new: str = Field(max_length=PASSWORD_MAX)


class StudentIn(BaseModel):
    name: Name
    section: Section
    dob: str | None = None
    gender: text(0, 20) | None = None
    status: text(1, 40) | None = None
    parent_name: text(0, 120) | None = None
    parent_email: Email | None = None
    parent_phone: Phone | None = None


class TeacherIn(BaseModel):
    name: Name
    email: Email | None = None
    phone: Phone | None = None
    subject: text(1, 60)
    status: text(1, 40) | None = None


class ApproveIn(BaseModel):
    student_id: int


class ActiveIn(BaseModel):
    active: bool


class ClassIn(BaseModel):
    subject: text(1, 60)
    teacher_id: int
    section: Section
    room: text(1, 60)
    day: int = Field(ge=1, le=5)
    start: int = Field(ge=0, lt=1440)
    end: int = Field(gt=0, le=1440)


class AttRec(BaseModel):
    student_id: int
    status: Literal["P", "A", "L"]


class AttendanceIn(BaseModel):
    section: Section
    date: str
    records: list[AttRec]


class AssignmentIn(BaseModel):
    section: Section
    title: Title
    description: text(0, 5000) = ""
    due: str
    max_score: int = Field(ge=1, le=1000)


class SubmitIn(BaseModel):
    text: text(1, 15000)


class GradeIn(BaseModel):
    score: int = Field(ge=0)
    feedback: text(0, 2000) = ""


class GradeRowIn(BaseModel):
    student_id: int
    term1: float | None = Field(None, ge=0, le=100)
    mid: float | None = Field(None, ge=0, le=100)
    term2: float | None = Field(None, ge=0, le=100)


class GradebookIn(BaseModel):
    section: Section
    subject: text(1, 60)
    rows: list[GradeRowIn]


class PublishIn(BaseModel):
    section: Section
    subject: text(1, 60)


class FeeIn(BaseModel):
    title: text(2, 150)
    amount: float = Field(ge=0.01, le=1_000_000)
    due: str
    student_id: int | None = None
    section: Section | None = None


class PayIn(BaseModel):
    method: text(1, 60) = "Card"


class LeaveIn(BaseModel):
    student_id: int
    from_date: str
    to_date: str
    type: text(1, 40)
    reason: text(3, 1000)


class DecideIn(BaseModel):
    approve: bool
    note: text(0, 1000) = ""


class AnnouncementIn(BaseModel):
    title: Title
    body: text(3, 5000)
    audience: Literal["all", "teachers", "students", "parents"]


class EventIn(BaseModel):
    title: Title
    date: str
    time: text(0, 20) | None = None
    location: text(0, 150) | None = None
    description: text(0, 5000) | None = None
    category: text(1, 40) = "General"


class MessageIn(BaseModel):
    text: text(1, 5000)


# ------------------------------------------------------------------------ app --
def create_app(db_path: str | None = None, seed: bool = True) -> FastAPI:
    path = db_path or os.environ.get("DATABASE_URL") or os.environ.get("EDU_DB", DEFAULT_DB)
    init_db(path, seed)

    live.path = path
    app = FastAPI(title="EduConnect API", version="1.0.0")
    app.state.db_path = path

    # ------------------------------------------------------------------ auth --
    @app.get("/health")
    def health():
        """Lets apps check which server they are connected to."""
        return {"ok": True, "name": "EduConnect API", "version": app.version, "server": "local",
                "database": "mysql" if is_mysql(path) else "sqlite", "time": now()}

    @app.post("/auth/login")
    def login(body: LoginIn, db=Depends(get_db)):
        """Signs in with email or student ID. The same message is used for an unknown login and a wrong
        password, and both take as long, so the answer doesn't reveal which accounts exist. After
        LOCK_AFTER wrong passwords in a row the account is locked for LOCK_MINUTES."""
        key = body.login.strip()
        u = one(db, "SELECT * FROM users WHERE email=? OR login_id=?", key, key) if key else None
        t = now()
        if u and u["locked_until"] and u["locked_until"] > t:
            mins = max(1, math.ceil((dt.datetime.fromisoformat(u["locked_until"]) - dt.datetime.fromisoformat(t)).total_seconds() / 60))
            raise HTTPException(429, f"Too many wrong passwords. Try again in {mins} minute{'s' if mins != 1 else ''}, "
                                     "or ask the school office to reset your password.")
        ok = check_password(body.password, u["password_hash"] if u else DUMMY_HASH)
        if not u or not ok:
            if u:
                db.execute("UPDATE users SET failed_logins=failed_logins+1 WHERE id=?", (u["id"],))
                if scalar(db, "SELECT failed_logins FROM users WHERE id=?", u["id"]) >= LOCK_AFTER:
                    db.execute("UPDATE users SET failed_logins=0, locked_until=? WHERE id=?", (later(minutes=LOCK_MINUTES), u["id"]))
                    log(db, f"Login locked for {LOCK_MINUTES:g} min after {LOCK_AFTER} wrong passwords: {u['name']}", "lock")
            raise HTTPException(401, "Incorrect email, ID or password")
        if u["status"] == "pending":
            raise HTTPException(403, "Your account is waiting for approval by the school office")
        if u["status"] != "active":
            raise HTTPException(403, "This account has been deactivated. Contact the school office.")
        db.execute("UPDATE users SET failed_logins=0, locked_until=NULL WHERE id=?", (u["id"],))
        if needs_rehash(u["password_hash"]):
            db.execute("UPDATE users SET password_hash=? WHERE id=?", (hash_password(body.password), u["id"]))
        db.execute("DELETE FROM sessions WHERE expires_at<?", (t,))  # tidy up ended sessions
        token = secrets.token_urlsafe(32)
        expires = later(days=SESSION_DAYS)
        db.execute("INSERT INTO sessions(token,user_id,created_at,expires_at,last_used_at) VALUES(?,?,?,?,?)",
                   (token_hash(token), u["id"], t, expires, t))
        return {"token": token, "expires_at": expires, "user": public_user(u)}

    @app.post("/auth/logout")
    def logout(authorization: str | None = Header(None), db=Depends(get_db)):
        token = bearer(authorization)
        if token:
            db.execute("DELETE FROM sessions WHERE token=?", (token_hash(token),))
        return {"ok": True}

    @app.post("/auth/forgot")
    def forgot(body: ForgotIn, db=Depends(get_db)):
        """Forgot password: asks the school office to reset it. The answer is the same whether or not
        the account exists. The office then uses Accounts → Reset password and hands over a one-time password."""
        key = body.login.strip()
        u = one(db, "SELECT * FROM users WHERE email=? OR login_id=?", key, key) if key else None
        if u and u["status"] == "active" and (not u["reset_requested_at"] or u["reset_requested_at"] < later(minutes=-RESET_REQUEST_GAP)):
            db.execute("UPDATE users SET reset_requested_at=? WHERE id=?", (now(), u["id"]))
            for a in admins(db):
                notify(db, a, "Password reset requested", f"{u['name']} ({u['role']}, {u['login_id'] or u['email']}) can't log in.",
                       "key", f"/users?reset={u['id']}")
            log(db, f"Password reset requested: {u['name']}", "key")
            changed("users")
        return {"ok": True, "message": "If this account exists, the school office has been asked to reset its password. "
                                       "They will give you a one-time password."}

    @app.post("/auth/register")
    def register(body: RegisterIn, db=Depends(get_db)):
        email = body.email.strip()
        if "@" not in email or "." not in email.split("@")[-1]:
            raise HTTPException(422, "Enter a valid email")
        if one(db, "SELECT id FROM users WHERE email=?", email):
            raise HTTPException(409, "This email is already registered")
        st = one(db, "SELECT * FROM students WHERE student_no=?", (body.student_no or "").strip())
        if not st:
            raise HTTPException(422, "Student ID not found. Check the ID on the school card.")
        if body.role == "student" and st["user_id"]:
            raise HTTPException(409, "This student already has an account")
        if problem := password_problem(body.password, email, body.name.strip()):
            raise HTTPException(422, problem)
        cur = db.execute("INSERT INTO users(email,login_id,password_hash,role,name,phone,status,created_at) VALUES(?,?,?,?,?,?, 'pending', ?)",
                         (email, None, hash_password(body.password), body.role, body.name.strip(), body.phone, now()))
        uid = cur.lastrowid
        db.execute("INSERT INTO notifications(user_id,title,body,icon,link,created_at) SELECT id,?,?,?,?,? FROM users WHERE role='admin'",
                   ("New account request", f"{body.name} ({body.role}) for student {st['student_no']} {st['name']}", "user", f"/users?pending={st['id']}", now()))
        for a in admins(db):
            live.publish({"type": "notify", "user_id": a, "title": "New account request", "body": body.name, "link": "/users"})
        log(db, f"{body.name} requested a {body.role} account", "user")
        changed("users")
        return {"ok": True, "status": "pending", "user_id": uid, "student_id": st["id"]}

    @app.get("/me")
    def me(c: Ctx = Depends(ctx)):
        out = public_user(c.user)
        out["teacher"] = c.teacher
        out["student"] = c.student
        out["children"] = [student_out(c.db, one(c.db, "SELECT * FROM students WHERE id=?", s)) for s in c.children]
        return out

    @app.put("/me")
    def update_me(body: ProfileIn, c: Ctx = Depends(ctx)):
        email = body.email.strip()
        if "@" not in email or "." not in email.split("@")[-1]:
            raise HTTPException(422, "Enter a valid email")
        if one(c.db, "SELECT id FROM users WHERE email=? AND id<>?", email, c.id):
            raise HTTPException(409, "This email is already used by another account")
        c.db.execute("UPDATE users SET email=?, phone=? WHERE id=?", (email, body.phone, c.id))
        if c.teacher:
            c.db.execute("UPDATE teachers SET email=?, phone=? WHERE id=?", (email, body.phone, c.teacher["id"]))
        changed("users")
        return public_user(one(c.db, "SELECT * FROM users WHERE id=?", c.id))

    @app.post("/me/password")
    def change_password(body: PasswordIn, c: Ctx = Depends(ctx)):
        """Changes the password and signs out every other device of this user."""
        if not check_password(body.current, c.user["password_hash"]):
            raise HTTPException(422, "Current password is incorrect")
        if body.new == body.current:
            raise HTTPException(422, "Choose a password different from the current one")
        if problem := password_problem(body.new, c.user["email"], c.user["login_id"], c.name):
            raise HTTPException(422, problem)
        c.db.execute("UPDATE users SET password_hash=?, must_change=0, reset_requested_at=NULL WHERE id=?", (hash_password(body.new), c.id))
        others = scalar(c.db, "SELECT COUNT(*) FROM sessions WHERE user_id=? AND token<>?", c.id, c.user["session_key"])
        c.db.execute("DELETE FROM sessions WHERE user_id=? AND token<>?", (c.id, c.user["session_key"]))
        notify(c.db, c.id, "Password changed", "If this wasn't you, contact the school office right away.", "key", "/profile")
        changed("users")
        return {"ok": True, "signed_out_devices": others}

    # --------------------------------------------------------------- live --
    @app.get("/changes")
    async def changes(request: Request, since: int | None = None, wait: float = 25,
                      authorization: str | None = Header(None), x_service_key: str | None = Header(None)):
        """Live updates by long-polling (no permanent connection needed).

        Without `since` it returns the latest change id at once. With `since` it waits up to `wait`
        seconds for newer changes and returns them as soon as there are any. A user token sees change
        topics and their own notifications; the web server's service key sees everything.
        """
        path = request.app.state.db_path

        def who():
            if x_service_key is not None:
                if not SERVICE_KEY or not secrets.compare_digest(x_service_key, SERVICE_KEY):
                    raise HTTPException(401, "Wrong service key")
                return None
            con = connect(path)
            try:
                u = session_user(con, bearer(authorization))
            finally:
                con.close()
            if not u:
                raise HTTPException(401, "Not signed in")
            return u["id"]

        def fetch(con, after: int):
            if after < 0:
                return scalar(con, "SELECT MAX(id) FROM changes") or 0, []
            return after, rows(con, "SELECT * FROM changes WHERE id>? ORDER BY id LIMIT 200", after)

        uid = await asyncio.to_thread(who)
        con = await asyncio.to_thread(connect, path)  # one connection for the whole wait
        try:
            if since is None:
                last, _ = await asyncio.to_thread(fetch, con, -1)
                return {"last": last, "events": []}
            loop = asyncio.get_running_loop()
            deadline = loop.time() + max(0.0, min(wait, LIVE_WAIT_MAX))
            last = since
            while True:
                _, found = await asyncio.to_thread(fetch, con, last)
                events = []
                for r in found:
                    last = r["id"]
                    if r["kind"] == "notify" and uid is not None and r["user_id"] != uid:
                        continue
                    events.append({"seq": r["id"], **json.loads(r["payload"])})
                if events or loop.time() >= deadline or await request.is_disconnected():
                    return {"last": last, "events": events}
                await asyncio.sleep(LIVE_POLL)
        finally:
            await asyncio.to_thread(con.close)

    @app.get("/sync")
    def sync(c: Ctx = Depends(ctx)):
        """Everything the signed-in user may see, in one payload (used by the mobile app)."""
        db = c.db
        sids = c.student_ids()
        students = rows(db, f"SELECT * FROM students WHERE id IN ({qs(sids)}) ORDER BY section, name", *sids)
        secs = sorted({s["section"] for s in students} | set(c.sections()))
        parents = {}
        for g in rows(db, f"SELECT g.student_id, u.id, u.name, u.email, u.phone FROM guardians g JOIN users u ON u.id=g.parent_id "
                          f"WHERE g.student_id IN ({qs(sids)})", *sids):
            p = parents.setdefault(g["id"], {"id": g["id"], "name": g["name"], "email": g["email"], "phone": g["phone"], "children": []})
            p["children"].append(g["student_id"])
        if c.role == "parent" and c.id not in parents:
            parents[c.id] = {"id": c.id, "name": c.name, "email": c.user["email"], "phone": c.user["phone"], "children": list(c.children)}
        if c.role == "admin":
            classes = rows(db, "SELECT * FROM classes ORDER BY day, start")
        else:
            classes = rows(db, f"SELECT * FROM classes WHERE section IN ({qs(secs)}) ORDER BY day, start", *secs)
        since = (today() - dt.timedelta(days=30)).isoformat()
        attendance = rows(db, f"SELECT student_id, date, status FROM attendance WHERE date>=? AND student_id IN ({qs(sids)})", since, *sids)
        published_only = c.role in ("student", "parent")
        grades = []
        for s in students:
            for g in grade_rows(db, s["id"], published_only):
                grades.append({"student_id": s["id"], **g})
        stats = [{"student_id": s["id"], "gpa": gpa(db, s["id"]), "rank": rank(db, s["id"])} for s in students]
        if c.teacher:
            alist = rows(db, "SELECT * FROM assignments WHERE teacher_id=? ORDER BY due DESC", c.teacher["id"])
        else:
            alist = rows(db, f"SELECT * FROM assignments WHERE section IN ({qs(secs)}) ORDER BY due DESC", *secs)
        for a in alist:
            subs = rows(db, "SELECT * FROM submissions WHERE assignment_id=?", a["id"])
            a["submissions"] = [x for x in subs if x["student_id"] in sids]
        fees = [fee_out(db, f) for f in rows(db, f"SELECT * FROM fees WHERE student_id IN ({qs(sids)})", *sids)] if c.role in ("admin", "parent") else []
        return {
            "me": {**public_user(c.user), "teacher_id": c.teacher["id"] if c.teacher else None,
                   "student_id": c.student["id"] if c.student else None, "children": c.children},
            "subjects": SUBJECTS, "sections": SECTIONS_ALL(db),
            "admins": rows(db, "SELECT id, name, email, phone FROM users WHERE role='admin' ORDER BY id"),
            "teachers": rows(db, "SELECT * FROM teachers ORDER BY id"),
            "students": students, "parents": list(parents.values()), "classes": classes,
            "attendance": attendance, "grades": grades, "stats": stats, "assignments": alist, "fees": fees,
            "leaves": [leave_out(db, l) for l in rows(db, f"SELECT * FROM leaves WHERE student_id IN ({qs(sids)}) ORDER BY created_at DESC", *sids)],
            "announcements": announcements_for(c),
            "events": rows(db, "SELECT * FROM events ORDER BY date"),
            "messages": rows(db, "SELECT * FROM messages WHERE from_id=? OR to_id=? ORDER BY id", c.id, c.id),
            "notifications": rows(db, "SELECT * FROM notifications WHERE user_id=? ORDER BY id DESC LIMIT 60", c.id),
            "activity": rows(db, "SELECT * FROM activity ORDER BY id DESC LIMIT 30") if c.role == "admin" else [],
            "contacts": contacts_of(c),
            "users": rows(db, f"SELECT id, name, role FROM users WHERE id IN (SELECT from_id FROM messages WHERE to_id=? UNION SELECT to_id FROM messages WHERE from_id=?)", c.id, c.id),
        }

    # ---------------------------------------------------------- dashboard --
    @app.get("/dashboard")
    def dashboard(c: Ctx = Depends(ctx)):
        db, t0 = c.db, today().isoformat()
        wd = today().isoweekday()
        ann = announcements_for(c)[:3]
        events = rows(db, "SELECT * FROM events WHERE date>=? ORDER BY date LIMIT 3", t0)
        out: dict = {"role": c.role, "announcements": ann, "events": events, "today": t0}
        if c.role == "admin":
            fees = [fee_out(db, f) for f in rows(db, "SELECT * FROM fees")]
            att = rows(db, "SELECT status FROM attendance WHERE date>=?", (today() - dt.timedelta(days=30)).isoformat())
            out.update({
                "students": scalar(db, "SELECT COUNT(*) FROM students WHERE status='Active'"),
                "teachers": scalar(db, "SELECT COUNT(*) FROM teachers"),
                "classes": scalar(db, "SELECT COUNT(*) FROM classes"),
                "attendance_rate": round(sum(a["status"] != "A" for a in att) * 100 / len(att), 1) if att else None,
                "absent_today": scalar(db, "SELECT COUNT(*) FROM attendance WHERE date=? AND status='A'", t0),
                "marked_today": scalar(db, "SELECT COUNT(*) FROM attendance WHERE date=?", t0),
                "collected": sum(f["amount"] for f in fees if f["status"] == "paid"),
                "outstanding": sum(f["amount"] for f in fees if f["status"] != "paid"),
                "overdue_count": sum(f["status"] == "overdue" for f in fees),
                "pending_leaves": scalar(db, "SELECT COUNT(*) FROM leaves WHERE status='pending'"),
                "pending_accounts": scalar(db, "SELECT COUNT(*) FROM users WHERE status='pending'"),
                "activity": rows(db, "SELECT * FROM activity ORDER BY id DESC LIMIT 8"),
            })
        elif c.role == "teacher":
            tid = c.teacher["id"]
            secs = c.sections()
            classes = [class_out(db, x) for x in rows(db, "SELECT * FROM classes WHERE teacher_id=? AND day=? ORDER BY start", tid, wd)]
            for x in classes:
                x["marked"] = bool(scalar(db, "SELECT COUNT(*) FROM attendance a JOIN students s ON s.id=a.student_id WHERE s.section=? AND a.date=?", x["section"], t0))
            out.update({
                "classes_today": classes,
                "my_students": len(c.student_ids()),
                "to_grade": scalar(db, "SELECT COUNT(*) FROM submissions s JOIN assignments a ON a.id=s.assignment_id "
                                      "JOIN students st ON st.id=s.student_id "
                                      "WHERE a.teacher_id=? AND s.score IS NULL AND st.section=a.section AND st.status='Active'", tid),
                "pending_leaves": scalar(db, f"SELECT COUNT(*) FROM leaves l JOIN students s ON s.id=l.student_id WHERE l.status='pending' AND s.section IN ({qs(secs)})", *secs),
                "assignments": [assignment_out(db, a) for a in rows(db, "SELECT * FROM assignments WHERE teacher_id=? ORDER BY due DESC LIMIT 4", tid)],
            })
        elif c.role == "student":
            out["child"] = child_card(c, c.student["id"])
        else:
            out["children"] = [child_card(c, s) for s in c.children]
        out["unread_messages"] = scalar(db, "SELECT COUNT(*) FROM messages WHERE to_id=? AND read=0", c.id)
        return out

    def child_card(c: Ctx, sid: int) -> dict:
        db, t0 = c.db, today().isoformat()
        s = one(db, "SELECT * FROM students WHERE id=?", sid)
        todays = one(db, "SELECT status FROM attendance WHERE student_id=? AND date=?", sid, t0)
        classes = [class_out(db, x) for x in rows(db, "SELECT * FROM classes WHERE section=? AND day=? ORDER BY start", s["section"], today().isoweekday())]
        tasks = [assignment_out(db, a, sid) for a in rows(db, "SELECT * FROM assignments WHERE section=? ORDER BY due", s["section"])]
        fees = [fee_status(f) != "paid" and f["amount"] or 0 for f in rows(db, "SELECT * FROM fees WHERE student_id=?", sid)]
        recent = rows(db, "SELECT a.title, a.subject, a.max_score, s.score, s.graded_at FROM submissions s JOIN assignments a ON a.id=s.assignment_id "
                          "WHERE s.student_id=? AND s.score IS NOT NULL ORDER BY s.graded_at DESC LIMIT 3", sid)
        return {"student": s, "attendance": attendance_summary(db, sid), "today_status": todays["status"] if todays else None,
                "on_leave_today": on_leave(db, sid, t0), "gpa": gpa(db, sid), "rank": rank(db, sid),
                "classes_today": classes, "outstanding": sum(fees),
                "tasks_due": [t for t in tasks if not t["submission"] and t["due"] >= now()][:5],
                "recent_grades": recent}

    # ------------------------------------------------------------ students --
    @app.get("/sections")
    def sections(c: Ctx = Depends(ctx)):
        return {"sections": c.sections(), "all": SECTIONS_ALL(c.db), "subjects": SUBJECTS}

    @app.get("/students")
    def list_students(section: str | None = None, q: str | None = None, c: Ctx = Depends(ctx)):
        ids = c.student_ids()
        out = []
        for s in rows(c.db, f"SELECT * FROM students WHERE id IN ({qs(ids)}) ORDER BY section, name", *ids):
            if section and s["section"] != section:
                continue
            if q and q.lower() not in (s["name"] + " " + s["student_no"]).lower():
                continue
            out.append({**student_out(c.db, s), "attendance": attendance_summary(c.db, s["id"])["rate"]})
        return out

    @app.get("/students/{sid}")
    def get_student(sid: int, c: Ctx = Depends(ctx)):
        s = c.require_student(sid)
        out = student_out(c.db, s)
        out["attendance"] = attendance_summary(c.db, sid)
        out["grades"] = grade_rows(c.db, sid, c.role in ("student", "parent"))
        out["gpa"] = gpa(c.db, sid)
        out["rank"] = rank(c.db, sid)
        out["fees"] = [fee_out(c.db, f) for f in rows(c.db, "SELECT * FROM fees WHERE student_id=? ORDER BY due", sid)] if c.role in ("admin", "parent") else []
        out["recent_attendance"] = rows(c.db, "SELECT date, status FROM attendance WHERE student_id=? ORDER BY date DESC LIMIT 30", sid)
        return out

    @app.post("/students")
    def create_student(body: StudentIn, c: Ctx = Depends(ctx)):
        c.require("admin")
        db, year = c.db, today().year
        if body.parent_email and "@" not in body.parent_email:
            raise HTTPException(422, "Enter a valid parent email")
        check_dob(body.dob)
        creds = []
        db.execute("BEGIN")
        try:
            n = 1000 + (scalar(db, "SELECT MAX(id) FROM students") or 0)
            no = f"STU-{year}-{n:04d}"
            while one(db, "SELECT id FROM students WHERE student_no=?", no):
                n += 1
                no = f"STU-{year}-{n:04d}"
            spw = temp_password()
            base = body.name.strip().lower().replace(" ", ".")
            semail = f"{base}.{n}@student.educonnect.edu"
            suid = db.execute("INSERT INTO users(email,login_id,password_hash,role,name,status,created_at,must_change) VALUES(?,?,?,?,?, 'active', ?, 1)",
                              (semail, no, hash_password(spw), "student", body.name.strip(), now())).lastrowid
            sid = db.execute("INSERT INTO students(user_id,student_no,name,section,dob,gender,status,enrolled_at) VALUES(?,?,?,?,?,?, 'Active', ?)",
                             (suid, no, body.name.strip(), body.section, body.dob, body.gender, today().isoformat())).lastrowid
            creds.append(credentials("student", no, spw, body.name.strip()))
            pemail = (body.parent_email or "").strip() or f"parent.{n}@family.educonnect.edu"
            parent = one(db, "SELECT * FROM users WHERE email=?", pemail)
            if parent and parent["role"] != "parent":
                raise HTTPException(409, "The parent email belongs to a non-parent account")
            if parent:
                puid = parent["id"]
            else:
                ppw = temp_password()
                puid = db.execute("INSERT INTO users(email,password_hash,role,name,phone,status,created_at,must_change) VALUES(?,?,?,?,?, 'active', ?, 1)",
                                  (pemail, hash_password(ppw), "parent", (body.parent_name or "Parent").strip(), body.parent_phone, now())).lastrowid
                creds.append(credentials("parent", pemail, ppw, (body.parent_name or "Parent").strip()))
            db.execute("INSERT INTO guardians(student_id,parent_id) VALUES(?,?)", (sid, puid))
            for subj in SUBJECTS:
                db.execute("INSERT INTO grades(student_id,subject,published) VALUES(?,?,0)", (sid, subj))
            fid = db.execute("INSERT INTO fees(student_id,title,amount,due) VALUES(?,?,?,?)",
                             (sid, "Admission Fee", 250, (today() + dt.timedelta(days=14)).isoformat())).lastrowid
            db.execute("COMMIT")
        except Exception:
            db.execute("ROLLBACK")
            raise
        notify(db, puid, "Welcome to EduConnect", f"{body.name} is enrolled in {body.section}. Admission fee of $250 is due in 14 days.", "school", "/fees")
        for t in section_teacher_users(db, body.section):
            notify(db, t, "New student", f"{body.name} joined {body.section}.", "user", f"/students/{sid}")
        log(db, f"New student enrolled: {body.name} ({body.section})", "user")
        changed("students")
        return {"student": student_out(db, one(db, "SELECT * FROM students WHERE id=?", sid)), "credentials": creds, "fee_id": fid}

    @app.put("/students/{sid}")
    def update_student(sid: int, body: StudentIn, c: Ctx = Depends(ctx)):
        c.require("admin")
        s = c.require_student(sid)
        check_dob(body.dob)
        status = body.status or s["status"]
        c.db.execute("UPDATE students SET name=?, section=?, dob=?, gender=?, status=? WHERE id=?",
                     (body.name.strip(), body.section, body.dob, body.gender, status, sid))
        if s["user_id"]:
            c.db.execute("UPDATE users SET name=? WHERE id=?", (body.name, s["user_id"]))
            if status != s["status"]:  # other edits must not switch a deactivated login back on
                c.db.execute("UPDATE users SET status=? WHERE id=?", ("active" if status == "Active" else "disabled", s["user_id"]))
            if status != "Active":
                c.db.execute("DELETE FROM sessions WHERE user_id=?", (s["user_id"],))
        if status != s["status"]:
            log(c.db, f"{body.name} marked {status}", "user")
        changed("students")
        return student_out(c.db, one(c.db, "SELECT * FROM students WHERE id=?", sid))

    # ------------------------------------------------------------ teachers --
    @app.get("/teachers")
    def list_teachers(c: Ctx = Depends(ctx)):
        out = []
        for t in rows(c.db, "SELECT * FROM teachers ORDER BY name"):
            cls = rows(c.db, "SELECT DISTINCT section FROM classes WHERE teacher_id=?", t["id"])
            out.append({**t, "sections": [x["section"] for x in cls],
                        "periods": scalar(c.db, "SELECT COUNT(*) FROM classes WHERE teacher_id=?", t["id"])})
        return out

    @app.get("/teachers/{tid}")
    def get_teacher(tid: int, c: Ctx = Depends(ctx)):
        t = one(c.db, "SELECT * FROM teachers WHERE id=?", tid)
        if not t:
            raise HTTPException(404, "Teacher not found")
        cls = [class_out(c.db, x) for x in rows(c.db, "SELECT * FROM classes WHERE teacher_id=? ORDER BY day, start", tid)]
        return {**t, "classes": cls, "sections": sorted({x["section"] for x in cls})}

    @app.post("/teachers")
    def create_teacher(body: TeacherIn, c: Ctx = Depends(ctx)):
        c.require("admin")
        email = (body.email or "").strip()
        if "@" not in email:
            raise HTTPException(422, "Enter a valid email")
        if one(c.db, "SELECT id FROM users WHERE email=?", email):
            raise HTTPException(409, "This email is already registered")
        pw = temp_password()
        uid = c.db.execute("INSERT INTO users(email,password_hash,role,name,phone,status,created_at,must_change) VALUES(?,?,?,?,?, 'active', ?, 1)",
                           (email, hash_password(pw), "teacher", body.name.strip(), body.phone, now())).lastrowid
        tid = c.db.execute("INSERT INTO teachers(user_id,name,email,phone,subject,status) VALUES(?,?,?,?,?, 'Active')",
                           (uid, body.name.strip(), email, body.phone, body.subject)).lastrowid
        log(c.db, f"New teacher added: {body.name} ({body.subject})", "teacher")
        changed("teachers")
        return {"teacher": one(c.db, "SELECT * FROM teachers WHERE id=?", tid), "credentials": [credentials("teacher", email, pw, body.name.strip())]}

    @app.put("/teachers/{tid}")
    def update_teacher(tid: int, body: TeacherIn, c: Ctx = Depends(ctx)):
        c.require("admin")
        t = one(c.db, "SELECT * FROM teachers WHERE id=?", tid)
        if not t:
            raise HTTPException(404, "Teacher not found")
        status = body.status or t["status"]
        c.db.execute("UPDATE teachers SET name=?, phone=?, subject=?, status=? WHERE id=?", (body.name.strip(), body.phone, body.subject, status, tid))
        if t["user_id"]:
            c.db.execute("UPDATE users SET name=?, phone=? WHERE id=?", (body.name.strip(), body.phone, t["user_id"]))
        if status != t["status"]:
            log(c.db, f"{body.name} is now {status}", "teacher")
        changed("teachers")
        return one(c.db, "SELECT * FROM teachers WHERE id=?", tid)

    # --------------------------------------------------------------- users --
    @app.get("/users")
    def list_users(c: Ctx = Depends(ctx)):
        c.require("admin")
        out = []
        for u in rows(c.db, "SELECT * FROM users ORDER BY CASE status WHEN 'pending' THEN 0 ELSE 1 END, role, name"):
            linked = []
            if u["role"] == "student":
                linked = [x["name"] for x in rows(c.db, "SELECT name FROM students WHERE user_id=?", u["id"])]
            elif u["role"] == "parent":
                linked = [x["name"] for x in rows(c.db, "SELECT s.name FROM guardians g JOIN students s ON s.id=g.student_id WHERE g.parent_id=?", u["id"])]
            out.append({**public_user(u), "created_at": u["created_at"], "linked": linked,
                        "locked": bool(u["locked_until"] and u["locked_until"] > now()),
                        "reset_requested": bool(u["reset_requested_at"])})
        return out

    def is_linked(db, u: dict) -> bool:
        """Whether a student or parent account belongs to a student record (staff accounts don't need one)."""
        if u["role"] == "student":
            return bool(one(db, "SELECT id FROM students WHERE user_id=?", u["id"]))
        if u["role"] == "parent":
            return bool(one(db, "SELECT student_id FROM guardians WHERE parent_id=?", u["id"]))
        return True

    @app.post("/users/{uid}/approve")
    def approve_user(uid: int, body: ApproveIn, c: Ctx = Depends(ctx)):
        c.require("admin")
        u = one(c.db, "SELECT * FROM users WHERE id=?", uid)
        st = one(c.db, "SELECT * FROM students WHERE id=?", body.student_id)
        # A request rejected by mistake (disabled, never linked) can still be approved.
        if not u or not (u["status"] == "pending" or (u["status"] == "disabled" and not is_linked(c.db, u))):
            raise HTTPException(404, "No pending account")
        if not st:
            raise HTTPException(404, "Student not found")
        if u["role"] == "student":
            if st["user_id"]:
                raise HTTPException(409, "This student already has an account")
            if st["status"] != "Active":
                raise HTTPException(409, f"{st['name']} is {st['status'].lower()}. Set the student to Active first.")
            c.db.execute("UPDATE students SET user_id=? WHERE id=?", (uid, st["id"]))
            c.db.execute("UPDATE users SET login_id=? WHERE id=?", (st["student_no"], uid))
        else:
            c.db.execute("INSERT OR IGNORE INTO guardians(student_id,parent_id) VALUES(?,?)", (st["id"], uid))
        c.db.execute("UPDATE users SET status='active' WHERE id=?", (uid,))
        notify(c.db, uid, "Account approved", f"Your account is linked to {st['name']}. Welcome!", "check", "/")
        log(c.db, f"Account approved: {u['name']} ({u['role']})", "user")
        changed("users")
        return {"ok": True}

    @app.post("/users/{uid}/status")
    def set_user_status(uid: int, body: ActiveIn, c: Ctx = Depends(ctx)):
        c.require("admin")
        if uid == c.id:
            raise HTTPException(422, "You can't deactivate your own account")
        u = one(c.db, "SELECT * FROM users WHERE id=?", uid)
        if not u:
            raise HTTPException(404, "User not found")
        if body.active:
            if not is_linked(c.db, u):
                raise HTTPException(409, "Review this request and choose the student before activating the account")
            st = one(c.db, "SELECT * FROM students WHERE user_id=?", uid) if u["role"] == "student" else None
            if st and st["status"] != "Active":
                raise HTTPException(409, f"{st['name']} is {st['status'].lower()}. Set the student to Active on the Students page instead.")
        c.db.execute("UPDATE users SET status=?, failed_logins=0, locked_until=NULL WHERE id=?", ("active" if body.active else "disabled", uid))
        if not body.active:
            c.db.execute("DELETE FROM sessions WHERE user_id=?", (uid,))
        log(c.db, f"Account {'activated' if body.active else 'deactivated'}: {u['name']}", "user")
        changed("users")
        return {"ok": True}

    @app.post("/users/{uid}/reset-password")
    def reset_password(uid: int, c: Ctx = Depends(ctx)):
        c.require("admin")
        u = one(c.db, "SELECT * FROM users WHERE id=?", uid)
        if not u:
            raise HTTPException(404, "User not found")
        pw = temp_password()
        c.db.execute("UPDATE users SET password_hash=?, must_change=1, failed_logins=0, locked_until=NULL, reset_requested_at=NULL WHERE id=?",
                     (hash_password(pw), uid))
        c.db.execute("DELETE FROM sessions WHERE user_id=?", (uid,))
        log(c.db, f"Password reset for {u['name']}", "key")
        changed("users")
        return credentials(u["role"], u["login_id"] or u["email"], pw, u["name"])

    # ------------------------------------------------------------- classes --
    @app.get("/classes")
    def list_classes(section: str | None = None, teacher_id: int | None = None, c: Ctx = Depends(ctx)):
        sql, args = "SELECT * FROM classes WHERE 1=1", []
        if section:
            sql += " AND section=?"
            args.append(section)
        if teacher_id:
            sql += " AND teacher_id=?"
            args.append(teacher_id)
        if not section and not teacher_id:
            if c.teacher:
                sql += " AND teacher_id=?"
                args.append(c.teacher["id"])
            elif c.role != "admin":
                secs = c.sections()
                sql += f" AND section IN ({qs(secs)})"
                args += secs
        return [class_out(c.db, x) for x in rows(c.db, sql + " ORDER BY day, start", *args)]

    def tell_removed(c: Ctx, x: dict) -> None:
        """Tells a teacher that a class is no longer theirs."""
        uid = scalar(c.db, "SELECT user_id FROM teachers WHERE id=?", x["teacher_id"])
        if uid:
            notify(c.db, uid, "Timetable updated", f"{x['subject']} with {x['section']}, {DAYS[x['day']]} {x['start'] // 60:02d}:{x['start'] % 60:02d} "
                                                   "was removed from your timetable.", "schedule", "/timetable")

    def save_class(c: Ctx, body: ClassIn, cid: int | None):
        c.require("admin")
        if body.end <= body.start:
            raise HTTPException(422, "End time must be after start time")
        if not one(c.db, "SELECT id FROM teachers WHERE id=?", body.teacher_id):
            raise HTTPException(404, "Teacher not found")
        old = one(c.db, "SELECT * FROM classes WHERE id=?", cid) if cid else None
        data = body.model_dump()
        msg = clash(c.db, data, cid)
        if msg:
            raise HTTPException(409, msg)
        if cid:
            c.db.execute('UPDATE classes SET subject=?, teacher_id=?, section=?, room=?, day=?, start=?, "end"=? WHERE id=?',
                         (body.subject, body.teacher_id, body.section, body.room, body.day, body.start, body.end, cid))
        else:
            cid = c.db.execute('INSERT INTO classes(subject,teacher_id,section,room,day,start,"end") VALUES(?,?,?,?,?,?,?)',
                               (body.subject, body.teacher_id, body.section, body.room, body.day, body.start, body.end)).lastrowid
        if old and old["teacher_id"] != body.teacher_id:
            tell_removed(c, old)
        t = one(c.db, "SELECT * FROM teachers WHERE id=?", body.teacher_id)
        if t["user_id"]:
            notify(c.db, t["user_id"], "Timetable updated", f"{body.subject} with {body.section}, {DAYS[body.day]} {body.start // 60:02d}:{body.start % 60:02d} in {body.room}.", "schedule", "/timetable")
        log(c.db, f"Timetable: {body.subject} ({body.section}) saved", "schedule")
        changed("classes")
        return class_out(c.db, one(c.db, "SELECT * FROM classes WHERE id=?", cid))

    @app.post("/classes")
    def create_class(body: ClassIn, c: Ctx = Depends(ctx)):
        return save_class(c, body, None)

    @app.put("/classes/{cid}")
    def update_class(cid: int, body: ClassIn, c: Ctx = Depends(ctx)):
        if not one(c.db, "SELECT id FROM classes WHERE id=?", cid):
            raise HTTPException(404, "Class not found")
        return save_class(c, body, cid)

    @app.delete("/classes/{cid}")
    def delete_class(cid: int, c: Ctx = Depends(ctx)):
        c.require("admin")
        x = one(c.db, "SELECT * FROM classes WHERE id=?", cid)
        if not x:
            raise HTTPException(404, "Class not found")
        c.db.execute("DELETE FROM classes WHERE id=?", (cid,))
        tell_removed(c, x)
        log(c.db, f"Timetable: {x['subject']} ({x['section']}) removed", "schedule")
        changed("classes")
        return {"ok": True}

    # ---------------------------------------------------------- attendance --
    @app.get("/attendance/sheet")
    def attendance_sheet(section: str, date: str, c: Ctx = Depends(ctx)):
        c.require("admin", "teacher")
        if section not in c.sections():
            raise HTTPException(403, "You don't teach this section")
        parse_date(date, "date")
        out = []
        for s in rows(c.db, "SELECT * FROM students WHERE section=? AND status='Active' ORDER BY name", section):
            rec = one(c.db, "SELECT status, marked_by, marked_at FROM attendance WHERE student_id=? AND date=?", s["id"], date)
            leave = on_leave(c.db, s["id"], date)
            out.append({"student_id": s["id"], "name": s["name"], "student_no": s["student_no"],
                        "status": rec["status"] if rec else ("A" if leave else None), "saved": bool(rec),
                        "on_leave": leave, "marked_by": rec["marked_by"] if rec else None})
        return out

    @app.post("/attendance")
    def save_attendance(body: AttendanceIn, c: Ctx = Depends(ctx)):
        c.require("admin", "teacher")
        if body.section not in c.sections():
            raise HTTPException(403, "You don't teach this section")
        d = parse_date(body.date, "date")
        if d > today():
            raise HTTPException(422, "Attendance can't be taken for a future date")
        valid = {r["id"]: r for r in rows(c.db, "SELECT * FROM students WHERE section=?", body.section)}
        if any(r.student_id not in valid for r in body.records):  # checked first: save everything or nothing
            raise HTTPException(422, "Student is not in this section")
        absent, late, unexcused, alerted = [], [], [], 0
        for r in body.records:
            s = valid[r.student_id]
            prev = one(c.db, "SELECT status FROM attendance WHERE student_id=? AND date=?", r.student_id, body.date)
            c.db.execute("INSERT INTO attendance(student_id,date,status,marked_by,marked_at) VALUES(?,?,?,?,?) "
                         "ON CONFLICT(student_id,date) DO UPDATE SET status=excluded.status, marked_by=excluded.marked_by, marked_at=excluded.marked_at",
                         (r.student_id, body.date, r.status, c.name, now()))
            if r.status in ("A", "L") and (not prev or prev["status"] != r.status):
                excused = on_leave(c.db, r.student_id, body.date)
                (absent if r.status == "A" else late).append(s["name"])
                if not excused:
                    word = "absent" if r.status == "A" else "late"
                    alerted += 1
                    if r.status == "A":
                        unexcused.append(s["name"])
                    for p in parents_of(c.db, r.student_id):
                        notify(c.db, p, f"{s['name']} marked {word}", f"{s['name']} was marked {word} on {body.date} by {c.name}.", "attendance", "/attendance")
        if unexcused:
            for a in admins(c.db):
                if a != c.id:
                    notify(c.db, a, f"Absence report · {body.section}", f"{len(unexcused)} absent: {', '.join(unexcused)}", "attendance", "/reports")
        log(c.db, f"{c.name} took attendance for {body.section} ({len(absent)} absent, {len(late)} late)", "attendance")
        changed("attendance")
        return {"ok": True, "absent": absent, "late": late, "alerted": alerted}

    @app.get("/attendance/student/{sid}")
    def student_attendance(sid: int, days: int = 60, c: Ctx = Depends(ctx)):
        c.require_student(sid)
        since = (today() - dt.timedelta(days=days)).isoformat()
        return {"summary": attendance_summary(c.db, sid, days),
                "records": rows(c.db, "SELECT date, status, marked_by FROM attendance WHERE student_id=? AND date>=? ORDER BY date DESC", sid, since),
                "leaves": rows(c.db, "SELECT * FROM leaves WHERE student_id=? AND status='approved' ORDER BY from_date DESC", sid)}

    # --------------------------------------------------------- assignments --
    @app.get("/assignments")
    def list_assignments(student_id: int | None = None, c: Ctx = Depends(ctx)):
        if c.teacher:
            return [assignment_out(c.db, a) for a in rows(c.db, "SELECT * FROM assignments WHERE teacher_id=? ORDER BY due DESC", c.teacher["id"])]
        if c.role == "admin":
            return [assignment_out(c.db, a) for a in rows(c.db, "SELECT * FROM assignments ORDER BY due DESC")]
        sid = student_id or (c.student["id"] if c.student else (c.children[0] if c.children else None))
        if sid is None:
            return []
        s = c.require_student(sid)
        return [assignment_out(c.db, a, sid) for a in rows(c.db, "SELECT * FROM assignments WHERE section=? ORDER BY due DESC", s["section"])]

    @app.post("/assignments")
    def create_assignment(body: AssignmentIn, c: Ctx = Depends(ctx)):
        c.require("teacher")
        if body.section not in c.sections():
            raise HTTPException(403, "You don't teach this section")
        try:
            due = dt.datetime.fromisoformat(body.due)
        except ValueError:
            raise HTTPException(422, "Invalid due date")
        if due.tzinfo:
            raise HTTPException(422, "Invalid due date")
        if due < school_now():
            raise HTTPException(422, "Due date must be in the future")
        subj = c.teacher["subject"]
        aid = c.db.execute("INSERT INTO assignments(teacher_id,subject,section,title,description,due,max_score,created_at) VALUES(?,?,?,?,?,?,?,?)",
                           (c.teacher["id"], subj, body.section, body.title.strip(), body.description, due.isoformat(), body.max_score, now())).lastrowid
        for u in section_student_users(c.db, body.section):
            notify(c.db, u, f"New {subj} homework", f"{body.title} · due {due:%b %d}", "task", f"/tasks/{aid}")
        for p in section_parent_users(c.db, body.section):
            notify(c.db, p, f"New {subj} homework", f"{body.title} · due {due:%b %d}", "task", "/tasks")
        log(c.db, f"{c.name} posted '{body.title}' to {body.section}", "task")
        changed("assignments")
        return assignment_out(c.db, one(c.db, "SELECT * FROM assignments WHERE id=?", aid))

    @app.get("/assignments/{aid}")
    def get_assignment(aid: int, student_id: int | None = None, c: Ctx = Depends(ctx)):
        a = one(c.db, "SELECT * FROM assignments WHERE id=?", aid)
        own = bool(a and c.teacher and a["teacher_id"] == c.teacher["id"])  # also after a timetable change
        if not a or not (own or a["section"] in c.sections()):
            raise HTTPException(404, "Assignment not found")
        if c.role in ("teacher", "admin"):
            out = assignment_out(c.db, a)
            subs = []
            for s in rows(c.db, "SELECT * FROM students WHERE section=? AND status='Active' ORDER BY name", a["section"]):
                sub = one(c.db, "SELECT * FROM submissions WHERE assignment_id=? AND student_id=?", aid, s["id"])
                subs.append({"student_id": s["id"], "name": s["name"], "submission": sub})
            out["roster"] = subs
            return out
        sid = c.student["id"] if c.student else (student_id or c.children[0])
        c.require_student(sid)
        return assignment_out(c.db, a, sid)

    @app.post("/assignments/{aid}/submit")
    def submit(aid: int, body: SubmitIn, c: Ctx = Depends(ctx)):
        c.require("student")
        a = one(c.db, "SELECT * FROM assignments WHERE id=?", aid)
        if not a or a["section"] != c.student["section"]:
            raise HTTPException(404, "Assignment not found")
        prev = one(c.db, "SELECT * FROM submissions WHERE assignment_id=? AND student_id=?", aid, c.student["id"])
        if prev and prev["score"] is not None:
            raise HTTPException(409, "This work has already been graded")
        late = school_now() > dt.datetime.fromisoformat(a["due"])
        c.db.execute("INSERT INTO submissions(assignment_id,student_id,text,submitted_at) VALUES(?,?,?,?) "
                     "ON CONFLICT(assignment_id,student_id) DO UPDATE SET text=excluded.text, submitted_at=excluded.submitted_at",
                     (aid, c.student["id"], body.text, now()))
        t = one(c.db, "SELECT user_id FROM teachers WHERE id=?", a["teacher_id"])
        if t and t["user_id"]:
            notify(c.db, t["user_id"], "New submission", f"{c.name} turned in {a['title']}{' (late)' if late else ''}.", "task", f"/assignments/{aid}")
        changed("assignments")
        return {"ok": True, "late": late}

    @app.post("/submissions/{subid}/grade")
    def grade(subid: int, body: GradeIn, c: Ctx = Depends(ctx)):
        c.require("teacher")
        sub = one(c.db, "SELECT * FROM submissions WHERE id=?", subid)
        a = one(c.db, "SELECT * FROM assignments WHERE id=?", sub["assignment_id"]) if sub else None
        if not a or a["teacher_id"] != c.teacher["id"]:
            raise HTTPException(404, "Submission not found")
        if body.score > a["max_score"]:
            raise HTTPException(422, f"Score can't be more than {a['max_score']}")
        c.db.execute("UPDATE submissions SET score=?, feedback=?, graded_at=? WHERE id=?", (body.score, body.feedback, now(), subid))
        s = one(c.db, "SELECT * FROM students WHERE id=?", sub["student_id"])
        text = f"{a['title']}: {body.score}/{a['max_score']}"
        if s["user_id"]:
            notify(c.db, s["user_id"], "Homework graded", text, "grade", f"/tasks/{a['id']}")
        for p in parents_of(c.db, s["id"]):
            notify(c.db, p, f"{s['name']}'s homework graded", text, "grade", "/tasks")
        changed("assignments")
        return {"ok": True}

    # -------------------------------------------------------------- grades --
    @app.get("/gradebook")
    def gradebook(section: str, subject: str | None = None, c: Ctx = Depends(ctx)):
        c.require("teacher", "admin")
        subject = c.teacher["subject"] if c.teacher else (subject or SUBJECTS[0])
        if section not in c.sections():
            raise HTTPException(403, "You don't teach this section")
        out = []
        for s in rows(c.db, "SELECT * FROM students WHERE section=? AND status='Active' ORDER BY name", section):
            g = one(c.db, "SELECT * FROM grades WHERE student_id=? AND subject=?", s["id"], subject) or {}
            vals = [v for v in (g.get("term1"), g.get("mid"), g.get("term2")) if v is not None]
            avg = round(sum(vals) / len(vals), 1) if vals else None
            out.append({"student_id": s["id"], "name": s["name"], "term1": g.get("term1"), "mid": g.get("mid"), "term2": g.get("term2"),
                        "average": avg, "letter": letter(avg), "published": bool(g.get("published"))})
        return {"section": section, "subject": subject, "rows": out}

    @app.put("/gradebook")
    def save_gradebook(body: GradebookIn, c: Ctx = Depends(ctx)):
        c.require("teacher", "admin")
        subject = c.teacher["subject"] if c.teacher else body.subject
        if body.section not in c.sections():
            raise HTTPException(403, "You don't teach this section")
        check_subject(subject)
        allowed = {r["id"] for r in rows(c.db, "SELECT id FROM students WHERE section=?", body.section)}
        if any(r.student_id not in allowed for r in body.rows):
            raise HTTPException(422, "Student is not in this section")
        for r in body.rows:
            old = one(c.db, "SELECT * FROM grades WHERE student_id=? AND subject=?", r.student_id, subject)
            same = old and (old["term1"], old["mid"], old["term2"]) == (r.term1, r.mid, r.term2)
            if same:
                continue
            c.db.execute("INSERT INTO grades(student_id,subject,term1,mid,term2,published) VALUES(?,?,?,?,?,0) "
                         "ON CONFLICT(student_id,subject) DO UPDATE SET term1=excluded.term1, mid=excluded.mid, term2=excluded.term2, published=0",
                         (r.student_id, subject, r.term1, r.mid, r.term2))
        changed("grades")
        return {"ok": True}

    @app.post("/gradebook/publish")
    def publish(body: PublishIn, c: Ctx = Depends(ctx)):
        c.require("teacher", "admin")
        subject = c.teacher["subject"] if c.teacher else body.subject
        if body.section not in c.sections():
            raise HTTPException(403, "You don't teach this section")
        if not scalar(c.db, "SELECT COUNT(*) FROM grades g JOIN students s ON s.id=g.student_id WHERE g.subject=? AND s.section=? "
                            "AND s.status='Active' AND (g.term1 IS NOT NULL OR g.mid IS NOT NULL OR g.term2 IS NOT NULL)", subject, body.section):
            raise HTTPException(422, "Enter at least one score before publishing")
        c.db.execute("UPDATE grades SET published=1 WHERE subject=? AND student_id IN (SELECT id FROM students WHERE section=?)", (subject, body.section))
        for u in section_student_users(c.db, body.section) + section_parent_users(c.db, body.section):
            notify(c.db, u, f"{subject} results published", f"New {subject} results are available for {body.section}.", "grade", "/grades")
        log(c.db, f"{c.name} published {subject} results for {body.section}", "grade")
        changed("grades")
        return {"ok": True}

    # ---------------------------------------------------------------- fees --
    @app.get("/fees")
    def list_fees(student_id: int | None = None, status: str | None = None, c: Ctx = Depends(ctx)):
        c.require("admin", "parent")
        ids = [student_id] if student_id else c.student_ids()
        if student_id:
            c.require_student(student_id)
        out = [fee_out(c.db, f) for f in rows(c.db, f"SELECT * FROM fees WHERE student_id IN ({qs(ids)}) ORDER BY due DESC", *ids)]
        return [f for f in out if not status or f["status"] == status]

    @app.get("/fees/{fid}")
    def get_fee(fid: int, c: Ctx = Depends(ctx)):
        f = one(c.db, "SELECT * FROM fees WHERE id=?", fid)
        if not f or f["student_id"] not in c.student_ids() or c.role not in ("admin", "parent"):
            raise HTTPException(404, "Fee not found")
        return fee_out(c.db, f)

    @app.post("/fees")
    def issue_fee(body: FeeIn, c: Ctx = Depends(ctx)):
        c.require("admin")
        if parse_date(body.due, "due date") < today():
            raise HTTPException(422, "Due date can't be in the past")
        if body.student_id:
            targets = [c.require_student(body.student_id)]
        elif body.section:
            targets = rows(c.db, "SELECT * FROM students WHERE section=? AND status='Active'", body.section)
        else:
            raise HTTPException(422, "Choose a student or a section")
        if not targets:
            raise HTTPException(422, f"There are no active students in {body.section}")
        for s in targets:
            c.db.execute("INSERT INTO fees(student_id,title,amount,due) VALUES(?,?,?,?)", (s["id"], body.title.strip(), body.amount, body.due))
            for p in parents_of(c.db, s["id"]):
                notify(c.db, p, f"New fee: {body.title}", f"${body.amount:,.2f} for {s['name']}, due {body.due}.", "fees", "/fees")
        log(c.db, f"Fee issued: {body.title} (${body.amount:,.0f}) to {len(targets)} student(s)", "fees")
        changed("fees")
        return {"ok": True, "count": len(targets)}

    @app.post("/fees/{fid}/pay")
    def pay_fee(fid: int, body: PayIn, c: Ctx = Depends(ctx)):
        c.require("admin", "parent")
        f = one(c.db, "SELECT * FROM fees WHERE id=?", fid)
        if not f or f["student_id"] not in c.student_ids():
            raise HTTPException(404, "Fee not found")
        if f["paid_at"]:
            raise HTTPException(409, "This fee is already paid")
        ts = school_now()
        receipt = f"RC-{ts:%Y%m%d}-{fid:04d}"
        method = body.method if c.role == "parent" else f"{body.method} (recorded by office)"
        done = c.db.execute("UPDATE fees SET paid_at=?, method=?, receipt_no=? WHERE id=? AND paid_at IS NULL", (ts.isoformat(), method, receipt, fid))
        if not done.rowcount:  # someone else paid it a moment ago
            raise HTTPException(409, "This fee is already paid")
        s = one(c.db, "SELECT * FROM students WHERE id=?", f["student_id"])
        text = f"${f['amount']:,.2f} {f['title']} for {s['name']}"
        for a in admins(c.db):
            if a != c.id:
                notify(c.db, a, "Payment received", text, "fees", "/fees")
        for p in parents_of(c.db, s["id"]):
            notify(c.db, p, "Payment confirmed", f"{text} · receipt {receipt}", "fees", f"/fees/{fid}/receipt")
        log(c.db, f"Payment received: {text}", "fees")
        changed("fees")
        return fee_out(c.db, one(c.db, "SELECT * FROM fees WHERE id=?", fid))

    @app.post("/fees/{fid}/remind")
    def remind_fee(fid: int, c: Ctx = Depends(ctx)):
        c.require("admin")
        f = one(c.db, "SELECT * FROM fees WHERE id=?", fid)
        if not f or f["paid_at"]:
            raise HTTPException(404, "No unpaid fee found")
        s = one(c.db, "SELECT * FROM students WHERE id=?", f["student_id"])
        for p in parents_of(c.db, s["id"]):
            notify(c.db, p, f"Reminder: {f['title']}", f"${f['amount']:,.2f} for {s['name']} {'was' if fee_status(f) == 'overdue' else 'is'} due {f['due']}.", "fees", "/fees")
        c.db.execute("UPDATE fees SET reminded_at=? WHERE id=?", (now(), fid))
        changed("fees")
        return {"ok": True}

    # -------------------------------------------------------------- leaves --
    def leave_out(db, l: dict) -> dict:
        s = one(db, "SELECT name, section FROM students WHERE id=?", l["student_id"])
        u = one(db, "SELECT name FROM users WHERE id=?", l["requested_by"])
        days = (dt.date.fromisoformat(l["to_date"]) - dt.date.fromisoformat(l["from_date"])).days + 1
        return {**l, "student_name": s["name"], "section": s["section"], "requested_by_name": u["name"] if u else "-", "days": days}

    @app.get("/leaves")
    def list_leaves(c: Ctx = Depends(ctx)):
        ids = c.student_ids()
        return [leave_out(c.db, l) for l in rows(c.db, f"SELECT * FROM leaves WHERE student_id IN ({qs(ids)}) "
                                                         "ORDER BY CASE status WHEN 'pending' THEN 0 ELSE 1 END, created_at DESC", *ids)]

    @app.post("/leaves")
    def request_leave(body: LeaveIn, c: Ctx = Depends(ctx)):
        c.require("parent")
        s = c.require_student(body.student_id)
        f, t = parse_date(body.from_date, "start date"), parse_date(body.to_date, "end date")
        if t < f:
            raise HTTPException(422, "End date must be on or after the start date")
        if f < today():
            raise HTTPException(422, "Leave can't start in the past")
        if one(c.db, "SELECT id FROM leaves WHERE student_id=? AND status<>'declined' AND from_date<=? AND to_date>=?", s["id"], t.isoformat(), f.isoformat()):
            raise HTTPException(409, "There is already a leave request for these dates")
        lid = c.db.execute("INSERT INTO leaves(student_id,requested_by,from_date,to_date,type,reason,status,created_at) VALUES(?,?,?,?,?,?, 'pending', ?)",
                           (s["id"], c.id, f.isoformat(), t.isoformat(), body.type, body.reason.strip(), now())).lastrowid
        for u in section_teacher_users(c.db, s["section"]) + admins(c.db):
            notify(c.db, u, "Leave request", f"{c.name} requested {body.type.lower()} leave for {s['name']} ({f:%b %d}–{t:%b %d}).", "leave", "/leaves")
        changed("leaves")
        return leave_out(c.db, one(c.db, "SELECT * FROM leaves WHERE id=?", lid))

    @app.post("/leaves/{lid}/decide")
    def decide_leave(lid: int, body: DecideIn, c: Ctx = Depends(ctx)):
        c.require("admin", "teacher")
        l = one(c.db, "SELECT * FROM leaves WHERE id=?", lid)
        if not l or l["student_id"] not in c.student_ids():
            raise HTTPException(404, "Leave request not found")
        if l["status"] != "pending":
            raise HTTPException(409, f"This request was already {l['status']}")
        if not body.approve and not body.note.strip():
            raise HTTPException(422, "Add a note explaining why the request is declined")
        status = "approved" if body.approve else "declined"
        c.db.execute("UPDATE leaves SET status=?, decided_by=?, note=?, decided_at=? WHERE id=?", (status, c.name, body.note.strip() or None, now(), lid))
        s = one(c.db, "SELECT * FROM students WHERE id=?", l["student_id"])
        msg = f"Leave for {s['name']} ({l['from_date']} to {l['to_date']}) was {status} by {c.name}." + (f" Note: {body.note}" if body.note.strip() else "")
        for u in [l["requested_by"]] + ([s["user_id"]] if s["user_id"] else []):
            notify(c.db, u, f"Leave {status}", msg, "leave", "/leaves")
        log(c.db, f"Leave {status} for {s['name']}", "leave")
        changed("leaves")
        return leave_out(c.db, one(c.db, "SELECT * FROM leaves WHERE id=?", lid))

    @app.post("/leaves/{lid}/cancel")
    def cancel_leave(lid: int, c: Ctx = Depends(ctx)):
        c.require("parent")
        l = one(c.db, "SELECT * FROM leaves WHERE id=?", lid)
        if not l or l["requested_by"] != c.id:
            raise HTTPException(404, "Leave request not found")
        if l["status"] != "pending":
            raise HTTPException(409, "Only pending requests can be cancelled")
        c.db.execute("DELETE FROM leaves WHERE id=?", (lid,))
        s = one(c.db, "SELECT * FROM students WHERE id=?", l["student_id"])
        for u in section_teacher_users(c.db, s["section"]) + admins(c.db):
            notify(c.db, u, "Leave request cancelled", f"{c.name} cancelled the leave request for {s['name']} ({l['from_date']} to {l['to_date']}).", "leave", "/leaves")
        changed("leaves")
        return {"ok": True}

    # ------------------------------------------------------- announcements --
    def announcements_for(c: Ctx) -> list[dict]:
        if c.role == "admin":
            return rows(c.db, "SELECT * FROM announcements ORDER BY id DESC")
        aud = {"teacher": "teachers", "student": "students", "parent": "parents"}[c.role]
        out = rows(c.db, "SELECT a.*, u.role AS author_role FROM announcements a LEFT JOIN users u ON u.id=a.author_id "
                         "WHERE a.audience IN ('all', ?) OR a.author_id=? ORDER BY a.id DESC", aud, c.id)
        # A teacher's announcement is only for the classes they teach.
        mine = {u for s in c.sections() for u in section_teacher_users(c.db, s)} | {c.id}
        return [{k: v for k, v in a.items() if k != "author_role"} for a in out if a["author_role"] != "teacher" or a["author_id"] in mine]

    @app.get("/announcements")
    def list_announcements(c: Ctx = Depends(ctx)):
        return announcements_for(c)

    @app.post("/announcements")
    def post_announcement(body: AnnouncementIn, c: Ctx = Depends(ctx)):
        c.require("admin", "teacher")
        if c.role == "teacher" and body.audience not in ("students", "parents"):
            raise HTTPException(403, "Teachers can post to students or parents")
        aid = c.db.execute("INSERT INTO announcements(title,body,audience,author_id,author_name,created_at) VALUES(?,?,?,?,?,?)",
                           (body.title.strip(), body.body.strip(), body.audience, c.id, c.name, now())).lastrowid
        if c.role == "teacher":
            secs = c.sections()
            targets = set()
            for s in secs:
                targets |= set(section_student_users(c.db, s) if body.audience == "students" else section_parent_users(c.db, s))
        else:
            roles = {"all": ("teacher", "student", "parent"), "teachers": ("teacher",), "students": ("student",), "parents": ("parent",)}[body.audience]
            targets = {r["id"] for r in rows(c.db, f"SELECT id FROM users WHERE status='active' AND role IN ({qs(roles)})", *roles)}
        for u in targets - {c.id}:
            notify(c.db, u, f"📢 {body.title}", body.body[:120], "announcement", "/announcements")
        log(c.db, f"{c.name} posted announcement '{body.title}'", "announcement")
        changed("announcements")
        return one(c.db, "SELECT * FROM announcements WHERE id=?", aid)

    @app.delete("/announcements/{aid}")
    def delete_announcement(aid: int, c: Ctx = Depends(ctx)):
        a = one(c.db, "SELECT * FROM announcements WHERE id=?", aid)
        if not a:
            raise HTTPException(404, "Announcement not found")
        if c.role != "admin" and a["author_id"] != c.id:
            raise HTTPException(403, "Only the author or an admin can delete this")
        c.db.execute("DELETE FROM announcements WHERE id=?", (aid,))
        changed("announcements")
        return {"ok": True}

    # -------------------------------------------------------------- events --
    @app.get("/events")
    def list_events(c: Ctx = Depends(ctx)):
        return rows(c.db, "SELECT * FROM events ORDER BY date")

    @app.post("/events")
    def add_event(body: EventIn, c: Ctx = Depends(ctx)):
        c.require("admin")
        d = parse_date(body.date, "date")
        if d < today():
            raise HTTPException(422, "Event date can't be in the past")
        eid = c.db.execute("INSERT INTO events(title,date,time,location,description,category) VALUES(?,?,?,?,?,?)",
                           (body.title.strip(), body.date, body.time, body.location, body.description, body.category)).lastrowid
        for u in rows(c.db, "SELECT id FROM users WHERE status='active' AND id<>?", c.id):
            notify(c.db, u["id"], f"New event: {body.title}", f"{d:%a, %b %d}{' · ' + body.location if body.location else ''}", "event", "/events")
        log(c.db, f"Event added: {body.title}", "event")
        changed("events")
        return one(c.db, "SELECT * FROM events WHERE id=?", eid)

    @app.delete("/events/{eid}")
    def delete_event(eid: int, c: Ctx = Depends(ctx)):
        c.require("admin")
        e = one(c.db, "SELECT * FROM events WHERE id=?", eid)
        if not e:
            raise HTTPException(404, "Event not found")
        c.db.execute("DELETE FROM events WHERE id=?", (eid,))
        for u in rows(c.db, "SELECT id FROM users WHERE status='active' AND id<>?", c.id):
            notify(c.db, u["id"], f"Event cancelled: {e['title']}", f"{e['title']} on {e['date']} has been cancelled.", "event", "/events")
        log(c.db, f"Event cancelled: {e['title']}", "event")
        changed("events")
        return {"ok": True}

    # ------------------------------------------------------------ messages --
    def contacts_of(c: Ctx) -> list[dict]:
        db = c.db
        if c.role == "admin":
            q = rows(db, "SELECT id, name, role FROM users WHERE status='active' AND role IN ('teacher','parent') ORDER BY role DESC, name")
        elif c.role == "teacher":
            secs = c.sections()
            ids = set(admins(db))
            for s in secs:
                ids |= set(section_parent_users(db, s)) | set(section_student_users(db, s))
            q = rows(db, f"SELECT id, name, role FROM users WHERE status='active' AND id IN ({qs(list(ids))}) ORDER BY role, name", *ids)
        else:
            ids = set(admins(db)) if c.role == "parent" else set()
            for s in c.sections():
                ids |= set(section_teacher_users(db, s))
            q = rows(db, f"SELECT id, name, role FROM users WHERE status='active' AND id IN ({qs(list(ids))}) ORDER BY role DESC, name", *ids)
        for u in q:
            u["detail"] = contact_detail(db, u)
        return [u for u in q if u["id"] != c.id]

    def contact_detail(db, u: dict) -> str:
        if u["role"] == "teacher":
            t = one(db, "SELECT subject FROM teachers WHERE user_id=?", u["id"])
            return f"{t['subject']} teacher" if t else "Teacher"
        if u["role"] == "parent":
            kids = rows(db, "SELECT s.name FROM guardians g JOIN students s ON s.id=g.student_id WHERE g.parent_id=?", u["id"])
            return "Parent of " + ", ".join(k["name"] for k in kids) if kids else "Parent"
        if u["role"] == "student":
            s = one(db, "SELECT section FROM students WHERE user_id=?", u["id"])
            return f"Student · {s['section']}" if s else "Student"
        return "School office"

    @app.get("/contacts")
    def contacts(c: Ctx = Depends(ctx)):
        return contacts_of(c)

    @app.get("/messages")
    def threads(c: Ctx = Depends(ctx)):
        out = {}
        for m in rows(c.db, "SELECT * FROM messages WHERE from_id=? OR to_id=? ORDER BY id DESC", c.id, c.id):
            other = m["to_id"] if m["from_id"] == c.id else m["from_id"]
            if other not in out:
                u = one(c.db, "SELECT id, name, role FROM users WHERE id=?", other)
                out[other] = {"user": {**u, "detail": contact_detail(c.db, u)}, "last": m, "unread": 0}
            if m["to_id"] == c.id and not m["read"]:
                out[other]["unread"] += 1
        return list(out.values())

    @app.get("/messages/{uid}")
    def thread(uid: int, c: Ctx = Depends(ctx)):
        u = one(c.db, "SELECT id, name, role FROM users WHERE id=?", uid)
        if not u:
            raise HTTPException(404, "User not found")
        if c.db.execute("UPDATE messages SET read=1 WHERE from_id=? AND to_id=? AND read=0", (uid, c.id)).rowcount:
            changed("messages")  # the unread counter on this user's other screens
        msgs = rows(c.db, "SELECT * FROM messages WHERE (from_id=? AND to_id=?) OR (from_id=? AND to_id=?) ORDER BY id", c.id, uid, uid, c.id)
        return {"user": {**u, "detail": contact_detail(c.db, u)}, "messages": msgs}

    @app.post("/messages/{uid}")
    def send(uid: int, body: MessageIn, c: Ctx = Depends(ctx)):
        allowed = {u["id"] for u in contacts_of(c)} | {r["from_id"] for r in rows(c.db, "SELECT DISTINCT m.from_id FROM messages m JOIN users u ON u.id=m.from_id "
                                                                           "WHERE m.to_id=? AND u.status='active'", c.id)}
        if uid not in allowed:
            raise HTTPException(403, "You can't message this person")
        mid = c.db.execute("INSERT INTO messages(from_id,to_id,text,sent_at) VALUES(?,?,?,?)", (c.id, uid, body.text.strip(), now())).lastrowid
        live.publish({"type": "notify", "user_id": uid, "title": f"💬 {c.name}", "body": body.text.strip()[:100], "link": f"/messages/{c.id}"})
        changed("messages")
        return one(c.db, "SELECT * FROM messages WHERE id=?", mid)

    # ------------------------------------------------------- notifications --
    @app.get("/notifications")
    def notifications(c: Ctx = Depends(ctx)):
        return {"unread": scalar(c.db, "SELECT COUNT(*) FROM notifications WHERE user_id=? AND read=0", c.id),
                "unread_messages": scalar(c.db, "SELECT COUNT(*) FROM messages WHERE to_id=? AND read=0", c.id),
                "items": rows(c.db, "SELECT * FROM notifications WHERE user_id=? ORDER BY id DESC LIMIT 60", c.id)}

    @app.post("/notifications/read-all")
    def read_all(c: Ctx = Depends(ctx)):
        c.db.execute("UPDATE notifications SET read=1 WHERE user_id=?", (c.id,))
        changed("notifications")
        return {"ok": True}

    @app.post("/notifications/{nid}/read")
    def read_one(nid: int, c: Ctx = Depends(ctx)):
        c.db.execute("UPDATE notifications SET read=1 WHERE id=? AND user_id=?", (nid, c.id))
        changed("notifications")
        return {"ok": True}

    # ------------------------------------------------------------- reports --
    @app.get("/reports")
    def reports(c: Ctx = Depends(ctx)):
        c.require("admin")
        db = c.db
        since = (today() - dt.timedelta(days=30)).isoformat()
        by_section = []
        for sec in SECTIONS_ALL(db):
            recs = rows(db, "SELECT a.status FROM attendance a JOIN students s ON s.id=a.student_id WHERE s.section=? AND a.date>=?", sec, since)
            by_section.append({"section": sec, "students": scalar(db, "SELECT COUNT(*) FROM students WHERE section=? AND status='Active'", sec),
                               "rate": round(sum(r["status"] != "A" for r in recs) * 100 / len(recs), 1) if recs else None})
        subjects = []
        for subj in SUBJECTS:
            vals = [v for g in rows(db, "SELECT term1, mid, term2 FROM grades WHERE subject=?", subj) for v in (g["term1"], g["mid"], g["term2"]) if v is not None]
            subjects.append({"subject": subj, "average": round(sum(vals) / len(vals), 1) if vals else None})
        fees = [fee_out(db, f) for f in rows(db, "SELECT * FROM fees")]
        by_title: dict[str, dict] = {}
        for f in fees:
            b = by_title.setdefault(f["title"], {"title": f["title"], "billed": 0, "collected": 0})
            b["billed"] += f["amount"]
            if f["status"] == "paid":
                b["collected"] += f["amount"]
        trend = []
        for d in sorted({r["date"] for r in rows(db, "SELECT DISTINCT date FROM attendance WHERE date>=?", since)}):
            recs = rows(db, "SELECT status FROM attendance WHERE date=?", d)
            trend.append({"date": d, "rate": round(sum(r["status"] != "A" for r in recs) * 100 / len(recs), 1)})
        top = sorted(((student_overall(db, s["id"], False) or 0, s["name"], s["section"]) for s in rows(db, "SELECT * FROM students WHERE status='Active'")), reverse=True)[:5]
        return {"attendance_by_section": by_section, "subjects": subjects, "fees_by_title": list(by_title.values()),
                "attendance_trend": trend, "top_students": [{"name": n, "section": s, "average": a} for a, n, s in top],
                "absentees_30d": rows(db, "SELECT s.name, s.section, COUNT(*) AS days FROM attendance a JOIN students s ON s.id=a.student_id "
                                          "WHERE a.status='A' AND a.date>=? GROUP BY s.id ORDER BY days DESC LIMIT 5", since)}

    @app.get("/activity")
    def activity(c: Ctx = Depends(ctx)):
        c.require("admin")
        return rows(c.db, "SELECT * FROM activity ORDER BY id DESC LIMIT 100")

    return app
