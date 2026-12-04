import datetime as dt
import os

import pytest
from fastapi.testclient import TestClient

from app.main import create_app


# Set EDU_TEST_PG=postgresql://... to run every test on an empty Postgres database instead of SQLite.
PG = os.environ.get("EDU_TEST_PG")


@pytest.fixture()
def client(tmp_path):
    if PG:
        import psycopg
        with psycopg.connect(PG, autocommit=True) as con:
            con.execute("DROP SCHEMA public CASCADE")
            con.execute("CREATE SCHEMA public")
    with TestClient(create_app(PG or str(tmp_path / "test.db"))) as c:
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
    assert client.post("/auth/login", json={"login": "x@y.z", "password": "a"}).json()["detail"].startswith("No account")
    assert client.post("/auth/login", json={"login": ADMIN[0], "password": "bad"}).json()["detail"] == "Incorrect password"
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
    r = client.post("/auth/register", json={"name": "Jane Doe", "email": "jane@mail.com", "password": "secret1",
                                            "role": "parent", "student_no": "STU-2024-0891"})
    assert r.status_code == 200
    assert client.post("/auth/login", json={"login": "jane@mail.com", "password": "secret1"}).status_code == 403  # pending
    a = login(client, *ADMIN)
    assert client.post(f"/users/{r.json()['user_id']}/approve", headers=a, json={"student_id": r.json()["student_id"]}).status_code == 200
    h = login(client, "jane@mail.com", "secret1")
    assert client.get("/me", headers=h).json()["children"][0]["name"] == "Michael Scott"
    assert client.post("/auth/register", json={"name": "Jo", "email": "jane@mail.com", "password": "secret1",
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
    every = client.get(f"/changes?since={start}&wait=1", headers={"X-Service-Key": "dev-service-key"}).json()
    assert len(every["events"]) > len(mine["events"])  # admins' absence alerts too
    assert client.get("/health").json()["database"] == ("postgres" if PG else "sqlite")


def test_postgres_sql_translation():
    from app.db import PgConnection
    q, ret = PgConnection.translate("INSERT INTO fees(title,amount) VALUES(?,?)")
    assert q == "INSERT INTO fees(title,amount) VALUES(%s,%s) RETURNING id" and ret
    q, ret = PgConnection.translate("INSERT OR IGNORE INTO guardians(student_id,parent_id) VALUES(?,?)")
    assert q == "INSERT INTO guardians(student_id,parent_id) VALUES(%s,%s) ON CONFLICT DO NOTHING" and not ret
    q, ret = PgConnection.translate("SELECT * FROM users WHERE name LIKE '%a%' AND id=?")
    assert q == "SELECT * FROM users WHERE name LIKE '%%a%%' AND id=%s" and not ret
    assert PgConnection.translate("SELECT 1 FROM classes WHERE id IS NOT ?")[0] == "SELECT 1 FROM classes WHERE id IS DISTINCT FROM %s"
