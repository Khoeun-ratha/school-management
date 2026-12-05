# EduConnect — School Management System

| Folder | What | Tech |
|---|---|---|
| `mobile/` | Phone app (Android/iOS) | Flutter 3 / Dart |
| `web/` | Web portal for admin, teachers, students and parents | C# · ASP.NET Core **.NET 10 (LTS)** Blazor |
| `api/` | REST API + database shared by the web portal and the phone app | Python 3.12 · FastAPI · SQLite (local) / Postgres (online) |

```
Browser ──► web/ (C# Blazor, :5080) ──HTTP──► api/ (Python FastAPI, :8000) ──► SQLite (api/educonnect.db)
                     ▲                                │  ▲
                     └──── live events (GET /changes) ◄┘  │
Phone   ──► mobile/ (Flutter) ── /sync + actions ────────┘
                     ▲                                │
                     └──── live events (GET /changes) ◄┘   → web and phone update each other within ~1 s
```

## Run

Like the phone app, the website uses the **online server** (Vercel) by default. Requirements: .NET 10 SDK.

```powershell
powershell -ExecutionPolicy Bypass -File .\start.ps1          # website on this PC, data from the online server
```

- Web portal: http://localhost:5080 (or deploy it: see **Deploy the website**)
- Live updates from the online server need its service key once: `cd web && dotnet user-secrets set "Api:ServiceKeys:online" "<EDU_SERVICE_KEY>"`

Developers: test on this PC with a local API and test data (Python 3.12+ also needed; demo accounts are shown):

```powershell
powershell -ExecutionPolicy Bypass -File .\start.ps1 -Server local
```

Or start each part by hand:

```bash
# 1. API (first time: python -m venv .venv && .venv/Scripts/pip install -r requirements-dev.txt)
cd api && .venv/Scripts/python -m uvicorn app.main:create_app --factory --port 8000
# 2. Web using that API
cd web && Api__Server=local Auth__ShowDemoAccounts=true dotnet run --urls http://localhost:5080
```

- API docs (Swagger): http://127.0.0.1:8000/docs
- The local database `api/educonnect.db` is created with demo data on first start. Delete it to reset.

## Local or online server: where to change it

| Part | Setting | Values |
|---|---|---|
| Website | `web/appsettings.json` → `Api:Server` (default `online`; `start.ps1 -Server local` for developers) | `online` / `local`, addresses in `Api:Servers` |
| Phone app | `mobile/lib/config.dart` → `ServerConfig.online` | always the online server; developer builds (`--dart-define=EDU_DEV=true`) can switch |
| API | environment variable `DATABASE_URL` | unset = SQLite file `api/educonnect.db`; `postgresql://…` = Postgres |

How to check which one is used:
- Website: top bar shows **Live · Local server** or **Live · Online · host** (red **Offline** if it can't reach it).
- Phone: badge on the login screen: **Connected · Online** (green) or **Can't reach …** (red). Tap it to check again.
- API: open `<server>/health` → `"server": "vercel" | "local"`, `"database": "postgres" | "sqlite"`.
  On Vercel it must say `postgres`; with `sqlite` the data is temporary and `/health` shows a `warning`.
- Website when deployed: `<site>/healthz` → API address and whether live updates are connected.

Moving to your own domain later: add the domain to the Vercel project, then change `Api:Servers:online` in
`web/appsettings.json` and `ServerConfig.online` in `mobile/lib/config.dart` (and rebuild the app). Nothing else.

## Online server on Vercel (free)

The API in `api/` deploys to Vercel as a Python function (`api/index.py`, `api/vercel.json`, region Singapore `sin1`)
with a free **Neon Postgres** database. Vercel can't keep a SQLite file or run the C# website: the website runs on
this PC (`start.ps1`) or on a host that runs .NET (see **Deploy the website** below).

Deploy a new API version: `cd api && npx vercel --prod` (or connect the GitHub repo to the Vercel project with
Root Directory `api`, then every push to `main` deploys).

Environment variables on the Vercel project:

| Name | Value |
|---|---|
| `DATABASE_URL` | added automatically when you connect the Neon database (Storage tab) |
| `EDU_SERVICE_KEY` | a long random secret; the website uses the same value (user-secrets `Api:ServiceKeys:online`) |
| `EDU_TZ` | optional, default `Asia/Phnom_Penh` |

The first request creates the tables and the demo data. Live updates use long-polling (`GET /changes`) because
serverless functions can't hold permanent connections.

> The demo accounts and passwords below are public. Change them (or remove the demo users) before real use.

## Deploy the website

The website can run on this PC (above) or on any host that runs Docker or .NET 10 (Render, Railway, Fly.io,
Azure App Service, a VPS). `web/Dockerfile` builds it; it listens on port 8080 (or `PORT` if the host sets one)
and works behind the host's HTTPS proxy. It needs WebSockets (Blazor Server), which these hosts support.

Settings on the host (environment variables):

| Name | Value |
|---|---|
| `Api__Server` | `online` (already set in the Dockerfile) |
| `Api__ServiceKeys__online` | the same secret as `EDU_SERVICE_KEY` on Vercel (live updates) |
| `Auth__ShowDemoAccounts` | `false` (default) hides the demo accounts on the login page |
| `DataProtection__KeysPath` | a folder on a persistent disk, so logins survive redeploys (default `/app/keys`) |

Check it at `<site>/healthz` → `"live": true` means it receives live updates from the API.

## Phone app

A normal build always connects to the online server (`ServerConfig.online` in `mobile/lib/config.dart`):

```bash
cd mobile && flutter build apk --release && adb install -r build/app/outputs/flutter-apk/app-release.apk
```

- Users stay signed in (the session is kept in the phone's secure storage) until they log out.
- Same accounts as the web. Anything done on the phone appears on the web instantly, and the other way round.

Developer build, to also pick **This PC (USB)**, type an address, use offline demo data, and see the demo accounts:

```bash
adb reverse tcp:8000 tcp:8000          # lets the phone reach the API on this PC; repeat after reconnecting
cd mobile && flutter run --dart-define=EDU_DEV=true
```

- Plain HTTP is allowed only to `127.0.0.1`/`localhost` (`android/app/src/main/res/xml/network_security_config.xml`).
  For a real school server use HTTPS.
- Build an offline-only app with `flutter build apk --dart-define=EDU_SERVER=`.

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
- Settings (API environment variables): `EDU_SESSION_DAYS` (30), `EDU_LOCK_AFTER` (5), `EDU_LOCK_MINUTES` (15),
  `EDU_PBKDF2_ITERATIONS` (120000; existing hashes are upgraded at the next login when raised).
- Website: set `Auth:ShowDemoAccounts` to `false` in `web/appsettings.json` to hide the demo accounts on the login page.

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
cd api && .venv/Scripts/python -m pytest -q     # API process tests (EDU_TEST_PG=postgresql://... to run them on Postgres)
cd mobile && flutter test                        # mobile app tests (server tests run when the API is up)
```
