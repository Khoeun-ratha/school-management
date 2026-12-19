"""Process rules: who may do what, in which order, and what happens when a step is wrong."""
import datetime as dt
from zoneinfo import ZoneInfo

import app.db as dbm
from test_api import ADMIN, PARENT, STUDENT, TEACHER, client, login  # noqa: F401  (client is the fixture)

SARAH = ("sarah.lee@educonnect.edu", "teacher123")  # Physics


def day(n=0):
    return (dbm.today() + dt.timedelta(days=n)).isoformat()


def student(c, a, name="Michael Scott"):
    return next(s for s in c.get("/students", headers=a).json() if s["name"] == name)


def register(c, email, role="parent", no="STU-2024-0891"):
    r = c.post("/auth/register", json={"name": "Pat Doe", "email": email, "password": "secret12", "role": role, "student_no": no})
    assert r.status_code == 200, r.text
    return r.json()


def edit(s, **kw):
    return {**{k: s[k] for k in ("name", "section", "dob", "gender", "status")}, **kw}


def unassign(c, a, teacher_name, section):
    """Takes every class of a section away from a teacher."""
    for x in c.get("/classes", headers=a, params={"section": section}).json():
        if x["teacher_name"] == teacher_name:
            assert c.delete(f"/classes/{x['id']}", headers=a).status_code == 200


# ---------------------------------------------------------------- accounts --
def test_editing_a_student_keeps_a_deactivated_login_deactivated(client):
    a = login(client, *ADMIN)
    s = student(client, a)
    assert client.post(f"/users/{s['user_id']}/status", headers=a, json={"active": False}).status_code == 200
    assert client.put(f"/students/{s['id']}", headers=a, json=edit(s, name="Mike Scott")).status_code == 200
    assert client.post("/auth/login", json={"login": STUDENT[0], "password": STUDENT[1]}).status_code == 403


def test_student_status_change_disables_and_restores_login(client):
    a = login(client, *ADMIN)
    s = student(client, a)
    client.put(f"/students/{s['id']}", headers=a, json=edit(s, status="Suspended"))
    assert client.post("/auth/login", json={"login": STUDENT[0], "password": STUDENT[1]}).status_code == 403
    client.put(f"/students/{s['id']}", headers=a, json=edit(s, status="Active"))
    login(client, *STUDENT)


def test_pending_or_rejected_request_cannot_be_activated_without_a_student(client):
    a = login(client, *ADMIN)
    r = register(client, "pat@mail.com")
    uid = r["user_id"]
    assert client.post(f"/users/{uid}/status", headers=a, json={"active": True}).status_code == 409
    assert client.post(f"/users/{uid}/status", headers=a, json={"active": False}).status_code == 200  # reject
    assert client.post(f"/users/{uid}/status", headers=a, json={"active": True}).status_code == 409
    # A request rejected by mistake can still be approved, with a student.
    assert client.post(f"/users/{uid}/approve", headers=a, json={"student_id": r["student_id"]}).status_code == 200
    login(client, "pat@mail.com", "secret12")


def test_deactivated_linked_account_is_activated_not_approved(client):
    a = login(client, *ADMIN)
    p = next(u for u in client.get("/users", headers=a).json() if u["email"] == PARENT[0])
    client.post(f"/users/{p['id']}/status", headers=a, json={"active": False})
    assert client.post(f"/users/{p['id']}/approve", headers=a, json={"student_id": 2}).status_code == 404
    assert client.post(f"/users/{p['id']}/status", headers=a, json={"active": True}).status_code == 200
    login(client, *PARENT)


# ------------------------------------------------------------------ grades --
def test_teacher_cannot_grade_students_outside_the_section(client):
    t = login(client, *TEACHER)
    a = login(client, *ADMIN)
    other = student(client, a, "Ava Nguyen")  # 11-B
    r = client.put("/gradebook", headers=t, json={"section": "10-A", "subject": "Mathematics",
                                                  "rows": [{"student_id": other["id"], "term1": 1, "mid": 1, "term2": 1}]})
    assert r.status_code == 422
    r = client.put("/gradebook", headers=t, json={"section": "10-A", "subject": "Mathematics", "rows": [{"student_id": 9999, "term1": 1}]})
    assert r.status_code == 422


def test_publishing_needs_scores(client):
    a = login(client, *ADMIN)
    rows = [{"student_id": r["student_id"]} for r in client.get("/gradebook", headers=a, params={"section": "10-A", "subject": "History"}).json()["rows"]]
    client.put("/gradebook", headers=a, json={"section": "10-A", "subject": "History", "rows": rows})
    assert client.post("/gradebook/publish", headers=a, json={"section": "10-A", "subject": "History"}).status_code == 422


def test_unknown_subject_is_refused(client):
    a = login(client, *ADMIN)
    sid = student(client, a)["id"]
    assert client.put("/gradebook", headers=a, json={"section": "10-A", "subject": "Magic", "rows": [{"student_id": sid, "term1": 5}]}).status_code == 422


# ---------------------------------------------------------------- homework --
def test_blank_homework_and_messages_are_refused(client):
    s = login(client, *STUDENT)
    task = next(x for x in client.get("/assignments", headers=s).json() if not x["submission"])
    assert client.post(f"/assignments/{task['id']}/submit", headers=s, json={"text": "   "}).status_code == 422
    t = next(u for u in client.get("/contacts", headers=s).json())
    assert client.post(f"/messages/{t['id']}", headers=s, json={"text": "  \n "}).status_code == 422


def test_teacher_can_open_own_assignment_after_timetable_change(client):
    a, t = login(client, *ADMIN), login(client, *TEACHER)
    mine = next(x for x in client.get("/assignments", headers=t).json() if x["section"] == "10-A")
    unassign(client, a, "James Anderson", "10-A")
    assert client.get(f"/assignments/{mine['id']}", headers=t).status_code == 200


def test_turned_in_count_ignores_students_who_left(client):
    a, t = login(client, *ADMIN), login(client, *TEACHER)
    for s in client.get("/students", headers=a).json():
        if s["section"] == "10-A":
            client.put(f"/students/{s['id']}", headers=a, json=edit(s, status="Transferred"))
    for x in client.get("/assignments", headers=t).json():
        assert x["submitted"] <= x["students"], x


def test_late_and_due_use_the_school_time_zone(client, monkeypatch):
    """The server's clock may be in another time zone than the school (EDU_TZ)."""
    offset = dt.datetime.now().astimezone().utcoffset()
    far = "Pacific/Kiritimati" if offset < dt.timedelta(hours=6) else "Pacific/Pago_Pago"
    monkeypatch.setattr(dbm, "_TZ", ZoneInfo(far))
    t = login(client, *TEACHER)
    school_now = dt.datetime.fromisoformat(dbm.now())
    post = lambda due: client.post("/assignments", headers=t, json={"section": "10-A", "title": "Zones", "due": due.isoformat(), "max_score": 5})
    assert post(school_now - dt.timedelta(hours=1)).status_code == 422
    assert post(school_now + dt.timedelta(hours=1)).status_code == 200
    p = login(client, *PARENT)
    fee = next(f for f in client.get("/fees", headers=p).json() if f["status"] != "paid")
    paid = client.post(f"/fees/{fee['id']}/pay", headers=p, json={}).json()
    assert abs(dt.datetime.fromisoformat(paid["paid_at"]) - school_now) < dt.timedelta(minutes=5)


# -------------------------------------------------------------------- fees --
def test_fee_for_empty_grade_or_bad_amount_is_refused(client):
    a = login(client, *ADMIN)
    assert client.post("/fees", headers=a, json={"title": "Trip", "amount": 20, "due": day(5), "section": "12-Z"}).status_code == 422
    assert client.post("/fees", headers=a, json={"title": "Trip", "amount": 0.001, "due": day(5), "section": "10-A"}).status_code == 422
    assert client.post("/fees", headers=a, json={"title": "Trip", "amount": 20, "due": day(-1), "section": "10-A"}).status_code == 422


def test_reminder_text_matches_due_date(client):
    a, p = login(client, *ADMIN), login(client, *PARENT)
    sid = student(client, a)["id"]
    client.post("/fees", headers=a, json={"title": "Trip", "amount": 20, "due": day(5), "student_id": sid})
    f = next(f for f in client.get("/fees", headers=a).json() if f["title"] == "Trip")
    client.post(f"/fees/{f['id']}/remind", headers=a)
    n = next(n for n in client.get("/notifications", headers=p).json()["items"] if n["title"] == "Reminder: Trip")
    assert "is due" in n["body"]


# ------------------------------------------------- announcements, messages --
def test_teacher_announcement_reaches_only_their_classes(client):
    a = login(client, *ADMIN)
    unassign(client, a, "Sarah Lee", "11-B")
    sarah = login(client, *SARAH)
    client.post("/announcements", headers=sarah, json={"title": "Physics lab", "body": "Bring goggles", "audience": "students"})
    titles = lambda h: [x["title"] for x in client.get("/announcements", headers=h).json()]
    assert "Physics lab" in titles(sarah)
    assert "Physics lab" in titles(login(client, *STUDENT))  # 10-A
    assert "Physics lab" not in titles(login(client, "ava.nguyen@student.educonnect.edu", "student123"))  # 11-B
    assert "Midterm Results Published" in titles(login(client, "ava.nguyen@student.educonnect.edu", "student123"))


def test_contacts_exclude_deactivated_accounts(client):
    a, t = login(client, *ADMIN), login(client, *TEACHER)
    p = next(u for u in client.get("/users", headers=a).json() if u["email"] == PARENT[0])
    client.post(f"/users/{p['id']}/status", headers=a, json={"active": False})
    assert p["id"] not in [u["id"] for u in client.get("/contacts", headers=t).json()]


def test_reading_a_conversation_updates_other_screens(client):
    p, t = login(client, *PARENT), login(client, *TEACHER)
    uid = client.get("/me", headers=t).json()["id"]
    last = client.get("/changes", headers=p).json()["last"]
    client.get(f"/messages/{uid}", headers=p)  # has one unread message
    ev = client.get("/changes", headers=p, params={"since": last, "wait": 0}).json()
    assert [e["topic"] for e in ev["events"] if e["type"] == "change"] == ["messages"]
    client.get(f"/messages/{uid}", headers=p)  # nothing new: no event, so screens don't reload in a loop
    assert client.get("/changes", headers=p, params={"since": ev["last"], "wait": 0}).json()["events"] == []


# ------------------------------------------------------ attendance, leaves --
def test_attendance_is_saved_completely_or_not_at_all(client):
    a, t = login(client, *ADMIN), login(client, *TEACHER)
    mike, ava = student(client, a)["id"], student(client, a, "Ava Nguyen")["id"]
    r = client.post("/attendance", headers=t, json={"section": "10-A", "date": day(), "records": [
        {"student_id": mike, "status": "A"}, {"student_id": ava, "status": "P"}]})
    assert r.status_code == 422
    sheet = client.get("/attendance/sheet", headers=t, params={"section": "10-A", "date": day()}).json()
    assert not any(x["saved"] for x in sheet)


def test_excused_absence_is_not_reported_as_an_alert(client):
    p, t, a = login(client, *PARENT), login(client, *TEACHER), login(client, *ADMIN)
    sid = student(client, a)["id"]
    lid = client.post("/leaves", headers=p, json={"student_id": sid, "from_date": day(), "to_date": day(), "type": "Sick", "reason": "Fever"}).json()["id"]
    client.post(f"/leaves/{lid}/decide", headers=t, json={"approve": True})
    r = client.post("/attendance", headers=t, json={"section": "10-A", "date": day(), "records": [{"student_id": sid, "status": "A"}]}).json()
    assert r["absent"] == ["Michael Scott"] and r["alerted"] == 0
    assert not any(n["title"].startswith("Absence report") for n in client.get("/notifications", headers=a).json()["items"])


def test_cancelled_leave_tells_the_teacher(client):
    p, t, a = login(client, *PARENT), login(client, *TEACHER), login(client, *ADMIN)
    sid = student(client, a)["id"]
    lid = client.post("/leaves", headers=p, json={"student_id": sid, "from_date": day(2), "to_date": day(2), "type": "Sick", "reason": "Fever"}).json()["id"]
    client.post(f"/leaves/{lid}/cancel", headers=p)
    assert client.get("/notifications", headers=t).json()["items"][0]["title"] == "Leave request cancelled"


# ---------------------------------------------------------- office records --
def test_unknown_section_or_blank_name_is_refused(client):
    a = login(client, *ADMIN)
    assert client.post("/students", headers=a, json={"name": "Nina Park", "section": ""}).status_code == 422
    assert client.post("/students", headers=a, json={"name": "    ", "section": "10-A"}).status_code == 422
    assert client.post("/students", headers=a, json={"name": "Nina Park", "section": "10-A", "dob": "soon"}).status_code == 422
    assert client.post("/students", headers=a, json={"name": "Nina Park", "section": "10-A", "dob": day(3)}).status_code == 422


def test_too_long_text_is_refused_not_a_server_error(client):
    """MySQL columns hold 255 characters; a longer value must give a clear message, not error 500."""
    a, t, p = login(client, *ADMIN), login(client, *TEACHER), login(client, *PARENT)
    long = "x" * 400
    sid = student(client, a)["id"]
    due = day(3) + "T10:00:00"
    for h, method, url, body in [
        (a, "post", "/announcements", {"title": long, "body": "Hello", "audience": "all"}),
        (a, "post", "/events", {"title": long, "date": day(3)}),
        (a, "post", "/events", {"title": "Fair", "date": day(3), "location": long}),
        (a, "post", "/fees", {"title": long, "amount": 5, "due": day(3), "student_id": sid}),
        (a, "post", "/students", {"name": long, "section": "10-A"}),
        (a, "post", "/teachers", {"name": long, "email": "a@b.co", "subject": "History"}),
        (t, "post", "/assignments", {"section": "10-A", "title": long, "due": due, "max_score": 5}),
        (p, "put", "/me", {"email": PARENT[0], "phone": long}),
        (p, "post", "/leaves", {"student_id": sid, "from_date": day(3), "to_date": day(3), "type": long, "reason": "Fever"}),
    ]:
        r = getattr(client, method)(url, headers=h, json=body)
        assert r.status_code == 422, (url, r.status_code)


def test_class_rules(client):
    a = login(client, *ADMIN)
    x = client.get("/classes", headers=a, params={"section": "10-A"}).json()[0]
    body = {**{k: x[k] for k in ("subject", "teacher_id", "section", "day")}, "room": "   ", "start": 900, "end": 950}
    assert client.post("/classes", headers=a, json=body).status_code == 422  # blank room
    assert client.post("/classes", headers=a, json={**body, "room": "Lab 1", "section": ""}).status_code == 422
    assert client.put(f"/classes/{x['id']}", headers=a, json={**body, "room": x["room"], "start": x["start"], "end": x["end"]}).status_code == 200
