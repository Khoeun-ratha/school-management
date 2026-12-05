# EduConnect — School Management System

| Folder | What | Tech |
|---|---|---|
| `mobile/` | Phone app (Android/iOS) | Flutter 3 / Dart |
| `web/` | Web portal for admin, teachers, students and parents | C# · ASP.NET Core **.NET 10 (LTS)** Blazor |
| `api/` | REST API + database shared by the web portal and the phone app | Python 3.12 · FastAPI · **MySQL** (this PC, open it in Navicat) |

Everything runs on one school PC. Phones and other computers use it over the school Wi-Fi.

```
Browser ──► web/ (C# Blazor, :5080) ──HTTP──► api/ (Python FastAPI, :8000) ──► MySQL school_management (:3306, Navicat)
                     ▲                                │  ▲
                     └──── live events (GET /changes) ◄┘  │
Phone   ──► mobile/ (Flutter) ── Wi-Fi ───────────────┘
                     ▲                                │
                     └──── live events (GET /changes) ◄┘   → web and phone update each other within ~1 s
```

## Run

Requirements on the school PC: MySQL/MariaDB (e.g. XAMPP), Python 3.12+, .NET 10 SDK.

```powershell
powershell -ExecutionPolicy Bypass -File .\start.ps1
```

- The first start asks for the MySQL user, password and database name and saves them in `api\.env`
  (this PC only, not in git). Change them later with `.\start.ps1 -Setup`.
- The tables and demo data are created in that database on the first start. Open it in **Navicat** to see the data.
- Website: http://localhost:5080 on this PC; other computers and phones use the addresses `start.ps1` prints,
  e.g. website `http://192.168.1.16:5080`, phone server `http://192.168.1.16:8000`.
- Allow EduConnect through Windows Firewall once (PowerShell as Administrator):
  `New-NetFirewallRule -DisplayName 'EduConnect' -Direction Inbound -Protocol TCP -LocalPort 8000,5080 -Action Allow -Profile Private`
- `.\start.ps1 -Demo` shows the demo accounts on the login page. API docs (Swagger): http://localhost:8000/docs

`api\.env` holds:

| Name | Value |
|---|---|
| `DATABASE_URL` | `mysql://user:password@127.0.0.1:3306/school_management` (unset = SQLite file `api/educonnect.db`) |
| `EDU_SERVICE_KEY` | random secret the website uses for live updates (created by `start.ps1`) |
| `EDU_TZ` | school time zone, default `Asia/Phnom_Penh` |

Check the server: `http://localhost:8000/health` → `"database": "mysql"`.

## Phone app

The app connects to the school PC over the Wi-Fi (`ServerConfig.school` in `mobile/lib/config.dart`,
now `http://192.168.1.16:8000`). Build and install:

```bash
cd mobile && flutter build apk --release && adb install -r build/app/outputs/flutter-apk/app-release.apk
```

- The phone must be on the same Wi-Fi as the school PC, and the PC must be running `start.ps1`.
- If the PC's address changes, tap the server badge on the login screen and type the new one
  (e.g. `192.168.1.20:8000`), or give the PC a fixed address in the router. The app remembers it.
- Users stay signed in (the session is kept in the phone's secure storage) until they log out.
- Developer build with "This PC (USB)", offline demo data and the demo accounts:
  `adb reverse tcp:8000 tcp:8000` then `flutter run --dart-define=EDU_DEV=true`.

## Login accounts

| Role | Email (or ID) | Password |
|---|---|---|
| Admin | `admin@educonnect.edu` | `admin123` |
| Teacher | `teacher@educonnect.edu` | `teacher123` |
| Student | `STU-2024-0891` or `student@educonnect.edu` | `student123` |
| Parent | `parent@educonnect.edu` | `parent123` |

Other seeded teachers use `teacher123`, and students/parents use `student123` / `parent123`.
Passwords are stored hashed (PBKDF2). Accounts created in the portal get a one-time password shown to the admin.

### Sign-in rules (API, web and phone)

- **Passwords:** at least 8 characters with letters and numbers; they can't contain the user's email, ID or name.
- **One-time passwords:** accounts made by the office (enrolment, new teacher, **Reset**) must choose their own
  password at the first login. The API allows nothing else until they do.
- **Wrong passwords:** the answer is always "Incorrect email, ID or password". After 5 wrong passwords in a row the
  account is locked for 15 minutes (**Locked** in Accounts). A reset by the office also unlocks it.
- **Forgot password:** the login screen sends a request to the office (notification + **Reset requested** in Accounts).
  The office presses **Reset** and gives the person the one-time password.
- **Sessions:** end after 30 days without use, at logout, on deactivation or reset, and on every other device when the
  password is changed. Only a hash of each session token is stored. The phone keeps its session in secure storage
  and opens signed in; when the server ends a session, the web and phone return to the login screen.
- Settings (in `api\.env`): `EDU_SESSION_DAYS` (30), `EDU_LOCK_AFTER` (5), `EDU_LOCK_MINUTES` (15),
  `EDU_PBKDF2_ITERATIONS` (120000; existing hashes are upgraded at the next login when raised).
- Website: the demo accounts are hidden on the login page unless you start with `.\start.ps1 -Demo`.

## Web portal: processes

| Role | What they can do |
|---|---|
| Admin | Dashboard with live activity · enrol students (creates student + parent logins and an admission fee) · add/edit teachers · approve account requests, deactivate, reset passwords · timetable editor with room/teacher/grade clash checks · issue fees, record cash payments, send reminders · approve/decline leave · gradebook for any subject · announcements, events · reports |
| Teacher | Take attendance (parents alerted instantly; approved leave is excused) · assignments: post, see who turned in, grade with feedback · gradebook: save drafts, publish results · approve/decline leave for their classes · announcements to their students/parents · messages |
| Student | Today's classes, homework turn-in, grades/report card, attendance history, messages |
| Parent | Child dashboard (switch between children) · attendance · homework status · report card · pay fees and get a receipt · request/cancel leave · messages |
| Everyone | Request an account (approved by the office) · notifications with live pop-ups · profile and password change |

## Tests

```bash
cd api && .venv/Scripts/python -m pytest -q     # API process tests on SQLite
# on MySQL: set EDU_TEST_MYSQL=mysql://user:password@127.0.0.1:3306/educonnect_test (emptied by every test)
cd mobile && flutter test                        # mobile app tests (server tests run when the API is up)
```
