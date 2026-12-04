# EduConnect — School Management (Mobile UI, Flutter)

UI-only Flutter app built from the EduConnect Stitch design (dark navy + blue).
There is no backend: all data is in memory (`lib/data/store.dart`), and every screen
updates **in real time** when that data changes.

## Run

```bash
flutter pub get
flutter run              # Android / iOS device or emulator
flutter run -d chrome    # web preview (shown inside a phone frame)
flutter test             # 83 tests: every screen per role + end-to-end process flows
```

## Login accounts

| Role | Email (or ID) | Password | Opens |
|---|---|---|---|
| Admin | `admin@educonnect.edu` | `admin123` | Principal Smith — admin dashboard |
| Teacher | `teacher@educonnect.edu` | `teacher123` | Mr. Anderson — teacher dashboard |
| Student | `student@educonnect.edu` or `STU-2024-0891` | `student123` | Michael Scott — student dashboard |
| Parent | `parent@educonnect.edu` | `parent123` | David Scott (Michael's father) — parent dashboard |

- The login screen lists these accounts under **Demo accounts**. Tap one to fill it in.
- A wrong email shows "No account found…", and a wrong password shows "Incorrect password".
- **Register** creates a new account that can log in afterwards. **Forgot password** and **Change password** update the stored password.
- The fingerprint button signs back in to the last account used.
- Everything is kept in memory, so new accounts and changed passwords reset when the app is restarted.
- OTP: any 4 digits.

## Screens

| Area | Screens |
|---|---|
| Auth (from Stitch) | Splash, Login, Register, Role Selection, Forgot Password, OTP Verification, **Reset Password** |
| Admin | Dashboard (live activity), Student Directory, Teachers, Student Profile (Info / Academic / Attendance / Fees tabs), Edit/Add Student, **Teacher Profile, Add Teacher, School Timetable, Fee Management, Issue Fee, New Announcement, Reports & Analytics, Activity Feed, Add Event** |
| Teacher | Dashboard (from Stitch), **Mark Attendance, My Students, Assignments, New Assignment, Assignment Submissions + Grading, Gradebook + Publish Results, Weekly Schedule** |
| Student | **Dashboard (live next-class countdown), Timetable, Tasks, Task Detail + Turn In, Grades, Attendance History, Report Card** |
| Parent | **Dashboard (child status, today's attendance), Attendance, Fees, Payment (demo checkout) + Receipt, Report Card, Homework, Child Profile** |
| Shared | **Notifications, Messages, Chat (typing indicator + auto replies), Announcements, Events & Calendar, Menu/Settings, Switch Role, Digital ID card** |

**Bold** = added beyond the Stitch screens. Stitch's Student and Parent dashboards were still blank, so they were designed to match the rest of the project.

## Complete processes (covered by `test/flows_test.dart`)

| Process | Steps |
|---|---|
| Sign in | Login (validated) → Role selection → role dashboard → Log out (confirm) |
| Registration | Register (validated) → OTP → dashboard for the chosen role |
| Password recovery | Forgot password → OTP → Reset (strength meter) → back to Login |
| Attendance | Teacher marks P/A/L → Submit/Update → parent alert + admin absence report |
| Leave request | Parent submits (type, dates, reason) → teacher/admin Approve/Decline (with note) → parent notified; approved leave is excused in attendance |
| Homework | Teacher posts → student Turns in → teacher grades → student + parent see score |
| Results | Teacher edits Gradebook → Publish → students/parents notified → Report card |
| Fees | Admin issues fee → parent pays (method) → receipt → admin dashboard updates; overdue is automatic; admin can record cash payments and send reminders |
| Enrolment | Admin adds student → profile + directory + admission fee; edit, suspend or reactivate |
| Staff | Admin adds/edits teacher, marks on leave/active, assigns classes |
| Timetable | Admin adds/edits/deletes classes with clash checks (room, teacher, grade) |
| Communication | Announcements (admin to anyone, teacher to students/parents, delete), events (create, details, cancel), 1-to-1 chat |
| Account | Profile edit (phone/email), change password, switch role, Android back → Home tab |

## Real-time behaviour

- Actions notify the people they affect immediately. For example, a teacher marking a student absent sends a live banner to that student's parent and an absence report to the admin.
- **Live updates** (Menu → Preferences) simulates other users every ~20 seconds: fee payments, assignment submissions, teachers going online or offline. These appear on the dashboards and the activity feed.
- Try it: as Teacher, open *Take Attendance → Mathematics 101* and mark Michael Scott **A**. Then use *Menu → Switch role → Parent* and see the alert.

## Structure

```
lib/
  main.dart            app + phone frame for web
  theme.dart           design tokens (colors) + ThemeData
  data/models.dart     models
  data/store.dart      AppStore (ChangeNotifier): seed data, actions, live simulator
  app/shell.dart       role-based bottom navigation, toast banners, deep links
  widgets/common.dart  shared UI components
  screens/             auth, admin, teacher, student, parent, common
```

To connect a real backend later, replace the methods in `AppStore` with API calls
(or Firebase/Supabase streams). The screens only read from and call `AppStore`.
