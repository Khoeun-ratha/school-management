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
  e.g. website `http://192.168.1.135:5080`, phone server `http://192.168.1.135:8000`.
- Allow EduConnect through Windows Firewall once (PowerShell as Administrator):
  `New-NetFirewallRule -DisplayName 'EduConnect' -Direction Inbound -Protocol TCP -LocalPort 8000,5080 -Action Allow -Profile Private`
- The login page (website and phone) shows the demo accounts: one click/tap signs in as Admin, Teacher, Student or
  Parent. `.\start.ps1 -NoDemo` hides them. API docs (Swagger): http://localhost:8000/docs

`api\.env` holds:

| Name | Value |
|---|---|
| `DATABASE_URL` | `mysql://user:password@127.0.0.1:3306/school_management` (unset = SQLite file `api/educonnect.db`) |
| `EDU_SERVICE_KEY` | random secret the website uses for live updates (created by `start.ps1`) |
| `EDU_TZ` | school time zone, default `Asia/Phnom_Penh` |

Check the server: `http://localhost:8000/health` → `"database": "mysql"`.

## Commands: run backend, frontend and mobile yourself

`start.ps1` does all of this for you. To run each part in its own terminal, use these PowerShell commands.
Every block starts by going to its folder with the full path, so it works from wherever the terminal is.
If the project is somewhere else, change `D:\owner\school-management` in the `cd` lines. Start MySQL first.

### 0. First time only

Skip the parts that are already set up (e.g. `api\.venv` already exists).

```powershell
# Backend (Python API)
cd D:\owner\school-management\api
python -m venv .venv
.\.venv\Scripts\pip install -r requirements-dev.txt
# MySQL login + service key in api\.env (or run .\start.ps1 once and answer the questions)
@"
DATABASE_URL=mysql://root:YOUR_PASSWORD@127.0.0.1:3306/school_management
EDU_SERVICE_KEY=$(-join ((48..57) + (97..122) | Get-Random -Count 40 | ForEach-Object { [char]$_ }))
EDU_TZ=Asia/Phnom_Penh
"@ | Set-Content .env -Encoding utf8

# Frontend (C# website)
cd D:\owner\school-management\web
dotnet restore

# Mobile (Flutter app)
cd D:\owner\school-management\mobile
flutter pub get
```

Special characters in the MySQL password (`@ : / # %`) must be URL-encoded in `DATABASE_URL`, e.g. `@` → `%40`.

### 1. Backend: API (terminal 1)

```powershell
cd D:\owner\school-management\api
.\.venv\Scripts\python -m uvicorn app.main:create_app --factory --host 0.0.0.0 --port 8000
```

- Creates the tables (and demo data if empty) in `school_management` on the first start.
- Check: http://localhost:8000/health → `"database": "mysql"` · API docs: http://localhost:8000/docs
- `--host 0.0.0.0` lets phones on the Wi-Fi connect. Use `--host 127.0.0.1` to allow this PC only.
- While coding, add `--reload` to restart automatically when a `.py` file changes.

### 2. Frontend: website (terminal 2)

```powershell
cd D:\owner\school-management\web
$env:Api__ServiceKeys__local = ((Get-Content ..\api\.env | Where-Object { $_ -like 'EDU_SERVICE_KEY=*' }) -split '=', 2)[1]
$env:Auth__ShowDemoAccounts = 'true'      # demo accounts on the login page ('false' hides them)
dotnet run --urls http://0.0.0.0:5080
```

- When it shows `Now listening on: http://0.0.0.0:5080`, open **http://localhost:5080** in the browser
  (`0.0.0.0` only means "all network cards", it is not an address). Other computers on the Wi-Fi: `http://<this PC's address>:5080`.
- Check: http://localhost:5080/healthz → `"live": true` means it gets live updates from the API.
- While coding: `dotnet watch run --urls http://0.0.0.0:5080` reloads on every change.

### 3. Mobile: phone app (terminal 3)

The app connects to the school PC over Wi-Fi: `ServerConfig.school` in `mobile/lib/config.dart`
(now `http://192.168.1.135:8000`; find this PC's address with `ipconfig`, "IPv4 Address" of the Wi-Fi adapter).

```powershell
cd D:\owner\school-management\mobile
flutter devices                                   # the phone (USB debugging on) or an emulator must be listed

# Run on the phone while developing (hot reload with r, restart with R)
flutter run

# Use another server address without editing config.dart
flutter run --dart-define=EDU_SERVER=http://192.168.1.20:8000

# Developer build: "This PC (USB)", offline demo data and the demo accounts
adb reverse tcp:8000 tcp:8000
flutter run --dart-define=EDU_DEV=true

# Install the release app on the phone
flutter build apk --release
adb install -r build\app\outputs\flutter-apk\app-release.apk
```

- The phone must be on the same Wi-Fi as this PC, and the API (step 1) must be running.
- Phones can't connect until Windows Firewall allows ports 8000 and 5080 (once, PowerShell as Administrator):
  `New-NetFirewallRule -DisplayName 'EduConnect' -Direction Inbound -Protocol TCP -LocalPort 8000,5080 -Action Allow -Profile Private`
- If this PC's address changes, tap the server badge on the app's login screen and type the new one
  (e.g. `192.168.1.20:8000`), or give the PC a fixed address in the router. The app remembers it.
- Users stay signed in (the session is kept in the phone's secure storage) until they log out.

### 4. Tests

```powershell
cd D:\owner\school-management\api;    .\.venv\Scripts\python -m pytest -q   # API tests (SQLite, no MySQL needed)
cd D:\owner\school-management\mobile; flutter test                         # app tests (read-only against the API when it is up)
cd D:\owner\school-management\web;    dotnet build                         # website compiles
```

App tests that change data run only on a test server you name, never on the school's own:
`flutter test --dart-define=EDU_SERVER=http://127.0.0.1:8002`.

API tests on MySQL: `$env:EDU_TEST_MYSQL = 'mysql://root:YOUR_PASSWORD@127.0.0.1:3306/educonnect_test'` first
(a separate database, emptied by every test; never use `school_management` here).

### Stop

Press `Ctrl+C` in each terminal (or close the windows `start.ps1` opened).

## Login accounts (demo)

On the login page just click/tap a role in **Demo accounts**. Or type them:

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
- Demo accounts: shown on the login page of the website and the phone; one click/tap signs in as that role.
  Hide them for real use: website `.\start.ps1 -NoDemo` (or `Auth:ShowDemoAccounts` = `false`),
  phone `flutter build apk --release --dart-define=EDU_HIDE_DEMO=true`. Change their passwords too.

## Web portal: processes

| Role | What they can do |
|---|---|
| Admin | Dashboard with live activity · enrol students (creates student + parent logins and an admission fee) · add/edit teachers · approve account requests, deactivate, reset passwords · timetable editor with room/teacher/grade clash checks · issue fees, record cash payments, send reminders · approve/decline leave · gradebook for any subject · announcements, events · reports |
| Teacher | Take attendance (parents alerted instantly; approved leave is excused) · assignments: post, see who turned in, grade with feedback · gradebook: save drafts, publish results · approve/decline leave for their classes · announcements to their students/parents · messages |
| Student | Today's classes, homework turn-in, grades/report card, attendance history, messages |
| Parent | Child dashboard (switch between children) · attendance · homework status · report card · pay fees and get a receipt · request/cancel leave · messages |
| Everyone | Request an account (approved by the office) · notifications with live pop-ups · profile and password change |
