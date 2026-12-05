import datetime as dt
import os

import pytest
from fastapi.testclient import TestClient

import app.main as m
from app.main import create_app


# Set EDU_TEST_MYSQL=mysql://user:password@127.0.0.1:3306/educonnect_test to run every test on MySQL instead of
# SQLite. Use a database only for tests: it is emptied before every test.
MYSQL = os.environ.get("EDU_TEST_MYSQL")


@pytest.fixture()
def client(tmp_path):
    if MYSQL:
        from app.db import MysqlConnection
        from urllib.parse import urlparse
        name = urlparse(MYSQL).path.lstrip("/")
        assert name.endswith("_test"), "EDU_TEST_MYSQL must name a database ending in _test"
        con = MysqlConnection(urlparse(MYSQL)._replace(path="").geturl())
        con.execute(f"DROP DATABASE IF EXISTS `{name}`")
        con.close()
    with TestClient(create_app(MYSQL or str(tmp_path / "test.db"))) as c:
        yield c


def login(c, who, pw):
    r = c.post("/auth/login", json={"login": who, "password": pw})
    assert r.status_code == 200, r.text
    return {"Authorization": f"Bearer {r.json()['token']}"}


ADMIN = ("admin@educonnect.edu", "admin123")
TEACHER = ("teacher@educonnect.edu", "teacher123")
STUDENT = ("STU-2024-0891", "student123")
PARENT = ("parent@educonnect.edu", "parent123")


def test_login_each_role_and_errors(client):
    for who, pw, role in [(*ADMIN, "admin"), (*TEACHER, "teacher"), (*STUDENT, "student"), (*PARENT, "parent")]:
        h = login(client, who, pw)
        assert client.get("/me", headers=h).json()["role"] == role
        assert client.get("/dashboard", headers=h).status_code == 200
    # Unknown login and wrong password get the same answer (doesn't reveal which accounts exist).
    assert client.post("/auth/login", json={"login": "x@y.z", "password": "a"}).json()["detail"] == "Incorrect email, ID or password"
    assert client.post("/auth/login", json={"login": ADMIN[0], "password": "bad"}).json()["detail"] == "Incorrect email, ID or password"
    assert client.get("/me").status_code == 401


def test_role_permissions(client):
    p = login(client, *PARENT)
    assert client.get("/users", headers=p).status_code == 403
    assert client.post("/events", headers=p, json={"title": "Party", "date": "2099-01-01"}).status_code == 403
    students = client.get("/students", headers=p).json()
    assert [s["name"] for s in students] == ["Michael Scott"]  # only own child
    s = login(client, *STUDENT)
    assert client.get("/fees", headers=s).status_code == 403


def test_register_approve_login(client):
    weak = client.post("/auth/register", json={"name": "Jane Doe", "email": "jane@mail.com", "password": "secret",
                                               "role": "parent", "student_no": "STU-2024-0891"})
    assert weak.status_code == 422 and "8 characters" in weak.json()["detail"]
    r = client.post("/auth/register", json={"name": "Jane Doe", "email": "jane@mail.com", "password": "secret12",
                                            "role": "parent", "student_no": "STU-2024-0891"})
    assert r.status_code == 200
    assert client.post("/auth/login", json={"login": "jane@mail.com", "password": "secret12"}).status_code == 403  # pending
    a = login(client, *ADMIN)
    assert client.post(f"/users/{r.json()['user_id']}/approve", headers=a, json={"student_id": r.json()["student_id"]}).status_code == 200
    h = login(client, "jane@mail.com", "secret12")
    assert client.get("/me", headers=h).json()["children"][0]["name"] == "Michael Scott"
    assert client.post("/auth/register", json={"name": "Jo", "email": "jane@mail.com", "password": "secret12",
                                               "role": "parent", "student_no": "STU-2024-0891"}).status_code == 409


def test_attendance_notifies_parent_and_respects_leave(client):
    t = login(client, *TEACHER)
    today = dt.date.today().isoformat()
    sheet = client.get("/attendance/sheet", headers=t, params={"section": "10-A", "date": today}).json()
    mike = next(r for r in sheet if r["name"] == "Michael Scott")
    recs = [{"student_id": r["student_id"], "status": "A" if r is mike else "P"} for r in sheet]
    r = client.post("/attendance", headers=t, json={"section": "10-A", "date": today, "records": recs})
    assert r.json()["absent"] == ["Michael Scott"]
    p = login(client, *PARENT)
    items = client.get("/notifications", headers=p).json()["items"]
    assert items[0]["title"] == "Michael Scott marked absent"
    assert client.get("/attendance/sheet", headers=t, params={"section": "11-B", "date": today}).status_code == 200


def test_leave_request_and_decision(client):
    p = login(client, *PARENT)
    me = client.get("/me", headers=p).json()
    sid = me["children"][0]["id"]
    d = (dt.date.today() + dt.timedelta(days=3)).isoformat()
    r = client.post("/leaves", headers=p, json={"student_id": sid, "from_date": d, "to_date": d, "type": "Sick", "reason": "Dentist"})
    assert r.status_code == 200
    lid = r.json()["id"]
    assert client.post("/leaves", headers=p, json={"student_id": sid, "from_date": d, "to_date": d, "type": "Sick", "reason": "Again"}).status_code == 409
    t = login(client, *TEACHER)
    assert client.post(f"/leaves/{lid}/decide", headers=t, json={"approve": False}).status_code == 422  # note required
    assert client.post(f"/leaves/{lid}/decide", headers=t, json={"approve": True}).json()["status"] == "approved"
    assert client.get("/notifications", headers=p).json()["items"][0]["title"] == "Leave approved"
    sheet = client.get("/attendance/sheet", headers=t, params={"section": "10-A", "date": d}).json()
    assert next(r for r in sheet if r["student_id"] == sid)["on_leave"]


def test_fee_pay_receipt_and_admin_notified(client):
    p = login(client, *PARENT)
    unpaid = [f for f in client.get("/fees", headers=p).json() if f["status"] != "paid"]
    assert unpaid
    r = client.post(f"/fees/{unpaid[0]['id']}/pay", headers=p, json={"method": "Card"})
    assert r.json()["status"] == "paid" and r.json()["receipt_no"].startswith("RC-")
    assert client.post(f"/fees/{unpaid[0]['id']}/pay", headers=p, json={"method": "Card"}).status_code == 409
    a = login(client, *ADMIN)
    assert client.get("/notifications", headers=a).json()["items"][0]["title"] == "Payment received"


def test_homework_flow(client):
    t = login(client, *TEACHER)
    due = (dt.datetime.now() + dt.timedelta(days=2)).replace(microsecond=0).isoformat()
    a = client.post("/assignments", headers=t, json={"section": "10-A", "title": "Fractions", "due": due, "max_score": 10}).json()
    s = login(client, *STUDENT)
    assert client.post(f"/assignments/{a['id']}/submit", headers=s, json={"text": "My answers"}).status_code == 200
    detail = client.get(f"/assignments/{a['id']}", headers=t).json()
    sub = next(r["submission"] for r in detail["roster"] if r["name"] == "Michael Scott")
    assert client.post(f"/submissions/{sub['id']}/grade", headers=t, json={"score": 11}).status_code == 422
    assert client.post(f"/submissions/{sub['id']}/grade", headers=t, json={"score": 9, "feedback": "Nice"}).status_code == 200
    mine = client.get(f"/assignments/{a['id']}", headers=s).json()
    assert mine["submission"]["score"] == 9


def test_gradebook_publish(client):
    t = login(client, *TEACHER)
    book = client.get("/gradebook", headers=t, params={"section": "10-A"}).json()
    rows = [{"student_id": r["student_id"], "term1": r["term1"], "mid": r["mid"], "term2": 95} for r in book["rows"]]
    client.put("/gradebook", headers=t, json={"section": "10-A", "subject": "Mathematics", "rows": rows})
    s = login(client, *STUDENT)
    sid = client.get("/me", headers=s).json()["student"]["id"]
    math = lambda: next(g for g in client.get(f"/students/{sid}", headers=s).json()["grades"] if g["subject"] == "Mathematics")
    assert math()["term2"] is None  # draft not visible
    client.post("/gradebook/publish", headers=t, json={"section": "10-A", "subject": "Mathematics"})
    assert math()["term2"] == 95


def test_enrol_student_creates_logins(client):
    a = login(client, *ADMIN)
    r = client.post("/students", headers=a, json={"name": "Nina Park", "section": "10-A", "parent_name": "Sun Park", "parent_email": "sun@mail.com"})
    creds = {c["role"]: c for c in r.json()["credentials"]}
    s = login(client, creds["student"]["login"], creds["student"]["password"])
    assert client.get("/me", headers=s).json()["student"]["name"] == "Nina Park"
    p = login(client, creds["parent"]["login"], creds["parent"]["password"])
    # One-time password: nothing else works until the parent picks their own password.
    assert client.get("/fees", headers=p).status_code == 403
    assert client.post("/me/password", headers=p, json={"current": creds["parent"]["password"], "new": "SunPark2024"}).status_code == 200
    fees = client.get("/fees", headers=p).json()
    assert fees[0]["title"] == "Admission Fee"


def test_class_clash(client):
    a = login(client, *ADMIN)
    existing = client.get("/classes", headers=a, params={"section": "10-A"}).json()[0]
    body = {k: existing[k] for k in ("subject", "teacher_id", "section", "room", "day", "start", "end")}
    r = client.post("/classes", headers=a, json=body)
    assert r.status_code == 409
    body.update(start=900, end=950, room="Lab 3")
    assert client.post("/classes", headers=a, json=body).status_code == 200


def test_messages_and_password_change(client):
    p = login(client, *PARENT)
    teacher = next(u for u in client.get("/contacts", headers=p).json() if u["role"] == "teacher")
    assert client.post(f"/messages/{teacher['id']}", headers=p, json={"text": "Hi"}).status_code == 200
    assert client.post("/me/password", headers=p, json={"current": "wrong", "new": "newpass1"}).status_code == 422
    assert client.post("/me/password", headers=p, json={"current": "parent123", "new": "newpass1"}).status_code == 200
    login(client, PARENT[0], "newpass1")


def test_sync_is_scoped_per_role(client):
    p = login(client, *PARENT)
    d = client.get("/sync", headers=p).json()
    assert [s["name"] for s in d["students"]] == ["Michael Scott"]
    assert d["me"]["children"] == [d["students"][0]["id"]]
    assert d["fees"] and all(f["student_id"] == d["students"][0]["id"] for f in d["fees"])
    assert all(g["published"] or g["term1"] is None for g in d["grades"])
    t = login(client, *TEACHER)
    d = client.get("/sync", headers=t).json()
    assert d["me"]["teacher_id"] and d["fees"] == [] and len(d["students"]) == 12
    a = login(client, *ADMIN)
    assert len(client.get("/sync", headers=a).json()["activity"]) > 0


def test_enrol_without_parent_email(client):
    a = login(client, *ADMIN)
    r = client.post("/students", headers=a, json={"name": "Kai Lee", "section": "11-B", "parent_name": "Mia Lee", "parent_phone": "+1 555"})
    assert r.status_code == 200 and len(r.json()["credentials"]) == 2


def test_live_changes_long_poll(client):
    p = login(client, *PARENT)
    t = login(client, *TEACHER)
    start = client.get("/changes", headers=p).json()["last"]
    assert client.get("/changes", headers={"X-Service-Key": "wrong"}).status_code == 401
    assert client.get("/changes").status_code == 401
    # nothing new: returns empty after the wait
    r = client.get(f"/changes?since={start}&wait=0", headers=p).json()
    assert r["events"] == [] and r["last"] == start
    # teacher marks attendance -> parent receives their own notification, web server receives everything
    day = dt.date.today().isoformat()
    sheet = client.get("/attendance/sheet", headers=t, params={"section": "10-A", "date": day}).json()
    recs = [{"student_id": x["student_id"], "status": "A" if x["name"] == "Michael Scott" else "P"} for x in sheet]
    assert client.post("/attendance", headers=t, json={"section": "10-A", "date": day, "records": recs}).status_code == 200
    mine = client.get(f"/changes?since={start}&wait=1", headers=p).json()
    kinds = {e["type"] for e in mine["events"]}
    assert "change" in kinds and any(e["type"] == "notify" and "absent" in e["title"] for e in mine["events"])
    me = client.get("/me", headers=p).json()
    assert all(e["user_id"] == me["id"] for e in mine["events"] if e["type"] == "notify")
    every = client.get(f"/changes?since={start}&wait=1", headers={"X-Service-Key": m.SERVICE_KEY}).json()
    assert len(every["events"]) > len(mine["events"])  # admins' absence alerts too
    assert client.get("/health").json()["database"] == ("mysql" if MYSQL else "sqlite")


def test_mysql_sql_translation():
    from app.db import MysqlConnection, mysql_schema
    t = MysqlConnection.translate
    assert t("INSERT OR IGNORE INTO guardians(student_id,parent_id) VALUES(?,?)") == "INSERT IGNORE INTO guardians(student_id,parent_id) VALUES(%s,%s)"
    assert t("SELECT * FROM users WHERE name LIKE '%a%' AND id=?") == "SELECT * FROM users WHERE name LIKE '%%a%%' AND id=%s"
    assert t('SELECT 1 FROM classes WHERE "end">? AND id IS NOT ?') == "SELECT 1 FROM classes WHERE `end`>%s AND NOT (id <=> %s)"
    assert t("UPDATE messages SET read=1 WHERE to_id=? AND read=0") == "UPDATE messages SET `read`=1 WHERE to_id=%s AND `read`=0"
    assert t("INSERT INTO grades(a) VALUES(?) ON CONFLICT(student_id,subject) DO UPDATE SET term1=excluded.term1") ==         "INSERT INTO grades(a) VALUES(%s) ON DUPLICATE KEY UPDATE term1=VALUES(term1)"
    users = mysql_schema()[0]
    assert "id INT AUTO_INCREMENT PRIMARY KEY" in users and "email VARCHAR(255) NOT NULL UNIQUE" in users


def test_session_token_is_stored_hashed_and_logout_ends_it(client, tmp_path):
    h = login(client, *PARENT)
    token = h["Authorization"].split()[1]
    if not MYSQL:
        import sqlite3
        con = sqlite3.connect(tmp_path / "test.db")
        stored = [r[0] for r in con.execute("SELECT token FROM sessions")]
        con.close()
        assert token not in stored and all(len(t) == 64 for t in stored)
    assert client.post("/auth/logout", headers=h).status_code == 200
    assert client.get("/me", headers=h).status_code == 401


def test_expired_session_is_refused(client, monkeypatch):
    import app.main as m
    monkeypatch.setattr(m, "SESSION_DAYS", -1)  # every new session is already over
    h = login(client, *PARENT)
    assert client.get("/me", headers=h).status_code == 401


def test_lockout_after_wrong_passwords(client):
    for _ in range(5):
        assert client.post("/auth/login", json={"login": TEACHER[0], "password": "wrong"}).status_code == 401
    r = client.post("/auth/login", json={"login": TEACHER[0], "password": TEACHER[1]})
    assert r.status_code == 429 and "Try again in 15 minutes" in r.json()["detail"]
    a = login(client, *ADMIN)
    t = next(u for u in client.get("/users", headers=a).json() if u["email"] == TEACHER[0])
    assert t["locked"]
    # The office resets the password: that unlocks the account and hands out a one-time password.
    pw = client.post(f"/users/{t['id']}/reset-password", headers=a).json()["password"]
    assert len(pw) == 10
    h = login(client, TEACHER[0], pw)
    me = client.get("/me", headers=h).json()
    assert me["must_change_password"]
    assert client.get("/dashboard", headers=h).status_code == 403
    assert client.post("/me/password", headers=h, json={"current": pw, "new": "short"}).status_code == 422
    assert client.post("/me/password", headers=h, json={"current": pw, "new": "Teach2025x"}).status_code == 200
    assert client.get("/dashboard", headers=h).status_code == 200


def test_successful_login_resets_failed_count(client):
    for _ in range(4):
        client.post("/auth/login", json={"login": PARENT[0], "password": "wrong"})
    login(client, *PARENT)
    for _ in range(4):
        client.post("/auth/login", json={"login": PARENT[0], "password": "wrong"})
    login(client, *PARENT)  # not locked: the count started again


def test_password_change_signs_out_other_devices(client):
    phone = login(client, *PARENT)
    web = login(client, *PARENT)
    assert client.post("/me/password", headers=web, json={"current": PARENT[1], "new": PARENT[1]}).status_code == 422  # same
    assert client.post("/me/password", headers=web, json={"current": PARENT[1], "new": "parent-parent"}).status_code == 422  # contains no digit
    r = client.post("/me/password", headers=web, json={"current": PARENT[1], "new": "Garden2025"})
    assert r.status_code == 200 and r.json()["signed_out_devices"] == 1
    assert client.get("/me", headers=phone).status_code == 401
    assert client.get("/me", headers=web).status_code == 200
    n = client.get("/notifications", headers=web).json()["items"][0]
    assert n["title"] == "Password changed"


def test_forgot_password_alerts_office_once(client):
    for who in ("nobody@mail.com", PARENT[0], PARENT[0]):
        r = client.post("/auth/forgot", json={"login": who})
        assert r.status_code == 200 and r.json()["ok"]  # same answer for unknown accounts
    a = login(client, *ADMIN)
    alerts = [n for n in client.get("/notifications", headers=a).json()["items"] if n["title"] == "Password reset requested"]
    assert len(alerts) == 1 and "David Scott" in alerts[0]["body"]
    parent = next(u for u in client.get("/users", headers=a).json() if u["email"] == PARENT[0])
    assert parent["reset_requested"] and alerts[0]["link"] == f"/users?reset={parent['id']}"


def test_old_database_is_migrated(tmp_path):
    """A database made by the first release (raw tokens, old hash format) keeps working."""
    import sqlite3
    from app import db as dbm
    path = tmp_path / "old.db"
    con = sqlite3.connect(path)
    con.executescript("""
CREATE TABLE users(id INTEGER PRIMARY KEY, email TEXT NOT NULL UNIQUE COLLATE NOCASE, login_id TEXT UNIQUE COLLATE NOCASE,
  password_hash TEXT NOT NULL, role TEXT NOT NULL, name TEXT NOT NULL, phone TEXT, status TEXT NOT NULL DEFAULT 'active', created_at TEXT NOT NULL);
CREATE TABLE sessions(token TEXT PRIMARY KEY, user_id INTEGER NOT NULL, created_at TEXT NOT NULL);
""")
    import hashlib
    legacy = "pbkdf2$" + "ab" * 16 + "$" + hashlib.pbkdf2_hmac("sha256", b"oldpass1", bytes.fromhex("ab" * 16), 120_000).hex()
    con.execute("INSERT INTO users(email,password_hash,role,name,created_at) VALUES('old@mail.com',?,'admin','Old Admin','2024-01-01')", (legacy,))
    con.execute("INSERT INTO sessions VALUES('raw-token', 1, '2024-01-01')")
    con.commit()
    con.close()
    with TestClient(create_app(str(path), seed=False)) as c:
        assert c.get("/me", headers={"Authorization": "Bearer raw-token"}).status_code == 401  # old sessions end
        h = login(c, "old@mail.com", "oldpass1")
        assert c.get("/me", headers=h).json()["name"] == "Old Admin"
    con = sqlite3.connect(path)
    stored = con.execute("SELECT password_hash FROM users").fetchone()[0]
    con.close()
    assert stored.startswith("pbkdf2_sha256$") and dbm.check_password("oldpass1", stored)  # upgraded at login
