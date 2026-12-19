import 'package:educonnect/app/shell.dart';
import 'package:educonnect/data/models.dart';
import 'package:educonnect/data/store.dart';
import 'package:educonnect/main.dart';
import 'package:educonnect/screens/admin.dart';
import 'package:educonnect/screens/auth.dart';
import 'package:educonnect/screens/common.dart';
import 'package:educonnect/screens/leave.dart';
import 'package:educonnect/screens/parent.dart';
import 'package:educonnect/screens/student.dart';
import 'package:educonnect/screens/teacher.dart';
import 'package:educonnect/widgets/common.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

/// End-to-end process checks: each test taps through a real user journey.
void main() {
  setUpAll(setUpPhone);
  setUp(phoneViewport);

  testWidgets('Login: validation, sign in, choose role, log out', (t) async {
    final s = AppStore();
    await t.pumpWidget(EduConnectApp(store: s));
    await wait(t, 3200); // splash -> login
    expect(find.text('Sign in to continue to EduConnect.'), findsOneWidget);

    await tapText(t, 'Log In');
    expect(find.text('Enter your email or ID'), findsOneWidget);

    // Unknown account and wrong password are rejected.
    await enter(t, 'Email or Student ID', 'nobody@school.edu');
    await enter(t, 'Password', 'whatever');
    await tapText(t, 'Log In');
    await wait(t, 1200);
    expect(find.text('No account found for this email or ID'), findsOneWidget);
    await enter(t, 'Email or Student ID', 'teacher@educonnect.edu');
    await enter(t, 'Password', 'wrong');
    await tapText(t, 'Log In');
    await wait(t, 1200);
    expect(find.text('Incorrect password'), findsOneWidget);
    expect(s.role, isNull);

    // Correct credentials go straight to the teacher dashboard.
    await enter(t, 'Password', 'teacher123');
    await tapText(t, 'Log In');
    await wait(t, 1200);
    expect(s.role, Role.teacher);
    expect(find.text('Quick Actions'), findsOneWidget);

    // Android back on another tab returns to Home instead of exiting.
    await tapText(t, 'Menu');
    await t.binding.handlePopRoute();
    await wait(t);
    expect(find.text('Quick Actions'), findsOneWidget);

    await tapText(t, 'Menu');
    await tapText(t, 'Log Out');
    await tapText(t, 'Log Out', index: 1); // confirm in sheet
    expect(s.role, isNull);
    expect(find.text('Sign in to continue to EduConnect.'), findsOneWidget);
    s.dispose();
  });

  testWidgets('Sheets: buttons can be tapped while the keyboard is open on a small phone', (t) async {
    t.view.physicalSize = const Size(720, 1612);
    t.view.devicePixelRatio = 2;
    final s = AppStore();
    final nav = GlobalKey<NavigatorState>();
    await showPage(t, s, const Scaffold(), navKey: nav);
    showAppSheet(nav.currentContext!, (_) => const ServerSheet());
    await wait(t);
    t.view.viewInsets = const FakeViewPadding(bottom: 656);
    addTearDown(t.view.resetViewInsets);
    await wait(t);
    expect(find.text('Test connection').hitTestable(), findsOneWidget);
    expect(find.text('Use this server').hitTestable(), findsOneWidget);
    s.dispose();
  });

  test('Leave: weekends are not school days', () {
    expect(schoolDays(DateTime(2026, 12, 19), DateTime(2026, 12, 20)), 0); // Sat–Sun
    expect(schoolDays(DateTime(2026, 12, 18), DateTime(2026, 12, 21)), 2); // Fri–Mon
    expect(schoolDays(DateTime(2026, 12, 21), DateTime(2026, 12, 21)), 1);
  });

  testWidgets('Forgot password -> OTP -> reset -> back to login', (t) async {
    final s = AppStore();
    await t.pumpWidget(EduConnectApp(store: s));
    await wait(t, 3200);
    await tapText(t, 'Forgot Password?');
    await tapText(t, 'Send Instructions');
    expect(find.text('Enter a valid email'), findsOneWidget);
    await enter(t, 'admin@school.edu', 'unknown@school.edu');
    await tapText(t, 'Send Instructions');
    expect(find.text('No account is registered with this email'), findsOneWidget);
    await enter(t, 'admin@school.edu', 'parent@educonnect.edu');
    await tapText(t, 'Send Instructions');
    await wait(t, 1200);
    expect(find.text('Verification Code'), findsOneWidget);
    final boxes = find.byType(TextField);
    for (var i = 0; i < 4; i++) {
      await t.enterText(boxes.at(i), '${i + 1}');
      await t.pump();
    }
    await wait(t, 1500);
    expect(find.text('Create a new password'), findsOneWidget);
    await enterAt(t, 0, 'Str0ng!pass');
    await enterAt(t, 1, 'Str0ng!pass');
    await t.tap(find.widgetWithText(FilledButton, 'Reset Password'));
    await wait(t);
    expect(find.text('Password updated'), findsOneWidget);
    await tapText(t, 'Back to Log In');
    expect(find.text('Sign in to continue to EduConnect.'), findsOneWidget);
    expect(s.signIn('parent@educonnect.edu', 'parent123'), 'Incorrect password'); // old password no longer works
    expect(s.signIn('parent@educonnect.edu', 'Str0ng!pass'), isNull);
    expect(s.role, Role.parent);
    s.dispose();
  });

  testWidgets('Register -> OTP -> enters app with chosen role', (t) async {
    final s = AppStore();
    await t.pumpWidget(EduConnectApp(store: s));
    await wait(t, 3200);
    await tapText(t, 'Register Here');
    await tapText(t, 'Parent');
    await enter(t, 'e.g. John Doe', 'Jane Doe');
    await enter(t, 'john@example.com', 'jane@mail.com');
    await enter(t, 'Student ID', 'STU-1');
    await enter(t, 'Min. 8 characters', 'password1');
    await enter(t, 'Re-enter password', 'password1');
    await tapText(t, 'Create Account');
    expect(find.text('Verification Code'), findsOneWidget);
    final boxes = find.byType(TextField);
    for (var i = 0; i < 4; i++) {
      await t.enterText(boxes.at(i), '7');
      await t.pump();
    }
    await wait(t, 1500);
    expect(s.role, Role.parent);
    // The new account can sign in later; the email can't be registered twice.
    s.logout();
    expect(s.signIn('jane@mail.com', 'password1'), isNull);
    expect(s.register(name: 'X', email: 'jane@mail.com', password: 'password1', role: Role.parent), isNotNull);
    s.dispose();
  });

  testWidgets('Demo accounts: each role signs in; student can use student ID', (t) async {
    final s = AppStore();
    expect(s.signIn('admin@educonnect.edu', 'admin123'), isNull);
    expect(s.role, Role.admin);
    expect(s.signIn('teacher@educonnect.edu', 'teacher123'), isNull);
    expect(s.role, Role.teacher);
    expect(s.signIn('STU-2024-0891', 'student123'), isNull);
    expect(s.role, Role.student);
    expect(s.signIn('parent@educonnect.edu', 'parent123'), isNull);
    expect(s.role, Role.parent);
    expect(s.changePassword('wrong', 'newpass123'), isNotNull);
    expect(s.changePassword('parent123', 'newpass123'), isNull);
    expect(s.signIn('parent@educonnect.edu', 'newpass123'), isNull);

    // One tap on a demo account signs in as that role.
    s.dispose();
    final app = AppStore();
    await t.pumpWidget(EduConnectApp(store: app));
    await wait(t, 3200);
    await tapText(t, 'admin@educonnect.edu');
    await wait(t, 1500);
    expect(app.role, Role.admin);
    expect(find.text('Principal Smith'), findsWidgets);
    app.dispose();
  });

  testWidgets('Attendance: teacher marks absent -> parent + admin alerted live', (t) async {
    final s = AppStore()..login(Role.teacher);
    await showPage(t, s, const AttendanceScreen(cid: 'c1'));
    // Row order follows the class list; Michael Scott (s1) is first.
    await t.tap(find.text('A').first);
    await t.pump();
    await tapText(t, 'Submit Attendance');
    expect(s.attendance[s.todayKey]!['c1']!['s1'], Att.absent);
    expect(find.text('Update Attendance'), findsOneWidget);

    s.login(Role.parent);
    expect(s.myNotifs.first.title, 'Michael Scott marked absent');
    s.login(Role.admin);
    expect(s.myNotifs.first.title, startsWith('Absent report'));
    s.dispose();
  });

  testWidgets('Leave: parent requests -> teacher approves -> parent notified', (t) async {
    final s = AppStore()..login(Role.parent);
    await showPage(t, s, const LeaveFormScreen('s1'));
    await tapText(t, 'Submit Request');
    expect(find.text('Please give a short reason'), findsOneWidget);
    await enter(t, 'Tell the teacher why Michael will be absent...', 'Dentist appointment in the morning.');
    await tapText(t, 'Submit Request');
    final req = s.leavesOf('s1').first;
    expect(req.status, LeaveStatus.pending);

    s.login(Role.teacher);
    expect(s.myNotifs.first.title, 'Leave request');
    await showPage(t, s, const LeaveRequestsScreen());
    expect(find.text('Michael Scott'), findsOneWidget);
    // Approve Michael's request (find the Approve button inside his card).
    final card = find.ancestor(of: find.text('Michael Scott'), matching: find.byType(AppCard)).first;
    await t.tap(find.descendant(of: card, matching: find.text('Approve')));
    await wait(t);
    expect(req.status, LeaveStatus.approved);

    s.login(Role.parent);
    expect(s.myNotifs.first.title, 'Leave approved');
    s.dispose();
  });

  testWidgets('Fees: parent pays -> receipt -> admin sees payment', (t) async {
    final s = AppStore()..login(Role.parent);
    final fee = s.feesOf('s1').firstWhere((f) => f.status != FeeStatus.paid);
    await showPage(t, s, PaymentScreen(fee.id));
    await tapText(t, 'Saved card');
    await tapText(t, 'Pay ${'\$'}${fee.amount}');
    await wait(t, 2000);
    expect(fee.status, FeeStatus.paid);
    expect(fee.method, 'Saved card');
    expect(find.text('Payment Successful'), findsOneWidget);
    await tapText(t, 'Done');
    expect(find.text('launcher'), findsOneWidget); // returned to previous screen

    s.login(Role.admin);
    expect(s.myNotifs.first.title, 'Fee payment received');
    expect(s.activity.first.title, 'Fee Payment Received');
    s.dispose();
  });

  testWidgets('Homework: student turns in -> teacher grades -> student sees score', (t) async {
    final s = AppStore()..login(Role.student);
    await showPage(t, s, const TaskDetailScreen('as2'));
    await tapText(t, 'Turn In');
    expect(s.assignments.firstWhere((a) => a.id == 'as2').submissions['s1'], isNull); // empty -> blocked
    await enter(t, 'Write your answer or add a note for your teacher...', 'My survey of 30 classmates.');
    await tapText(t, 'Turn In');
    await wait(t, 1200);
    expect(find.text('Turned in'), findsOneWidget);

    s.login(Role.teacher);
    await showPage(t, s, const AssignmentDetailScreen('as2'));
    await tapText(t, 'Michael Scott');
    await tapText(t, 'Save Grade');
    final grade = s.assignments.firstWhere((a) => a.id == 'as2').submissions['s1']!.grade;
    expect(grade, isNotNull);

    s.login(Role.student);
    await showPage(t, s, const TaskDetailScreen('as2'));
    expect(find.text('Graded'), findsOneWidget);
    expect(find.text('$grade / 50 points'), findsOneWidget);
    s.dispose();
  });

  testWidgets('Admin enrolls a student -> profile + directory', (t) async {
    final s = AppStore()..login(Role.admin);
    final before = s.students.length;
    await showPage(t, s, const StudentFormScreen());
    await tapText(t, 'Enroll Student');
    expect(find.text('Enter the student name'), findsOneWidget);
    await enter(t, 'Student full name', 'Anna Lee');
    await enter(t, 'e.g. Jane Doe', 'Mark Lee');
    await tapText(t, 'Enroll Student');
    await wait(t, 1200);
    expect(s.students.length, before + 1);
    expect(find.text('Student Profile'), findsOneWidget);
    expect(find.text('Anna Lee'), findsWidgets);
    expect(s.feesOf(s.students.last.id), isNotEmpty); // admission fee issued
    s.dispose();
  });

  testWidgets('Admin class: clash is blocked, valid class is added', (t) async {
    final s = AppStore()..login(Role.admin);
    final before = s.classes.length;
    await showPage(t, s, const ClassFormScreen(teacherId: 't1', section: '10-A'));
    await enter(t, 'e.g. Mathematics 101', 'Extra Math');
    await enter(t, 'Room 204', 'Room 302');
    // Default Mon/Wed/Fri 9:00–10:00 clashes with Mathematics 101 (same teacher/room/grade).
    await tapText(t, 'Add to Timetable');
    expect(s.classes.length, before);
    expect(find.textContaining('Time clash'), findsOneWidget);

    // Switch teacher, grade and room so nothing overlaps.
    await t.ensureVisible(find.text('Mr. Anderson · Mathematics'));
    await t.tap(find.text('Mr. Anderson · Mathematics'));
    await wait(t);
    await t.tap(find.text('Mr. Chan · History').last);
    await wait(t);
    await t.tap(find.text('10-A'));
    await wait(t);
    await t.tap(find.text('12-A').last);
    await wait(t);
    await enter(t, 'Room 204', 'Room 999');
    await tapText(t, 'Add to Timetable');
    expect(s.classes.length, before + 1);
    s.dispose();
  });

  testWidgets('Chat: send message -> typing -> auto reply', (t) async {
    final s = AppStore()..login(Role.parent);
    final th = s.threads.firstWhere((x) => x.id == 'th1');
    final n = th.messages.length;
    await showPage(t, s, const ChatScreen('th1'));
    await enter(t, 'Type a message...', 'Is there homework today?');
    await t.tap(find.byIcon(Icons.send_rounded));
    await wait(t);
    expect(th.messages.length, n + 1);
    expect(find.text('Is there homework today?'), findsOneWidget);
    await wait(t, 4500);
    expect(th.messages.length, n + 2);
    expect(th.messages.last.from, 't1');
    s.dispose();
  });

  testWidgets('Notifications: tap opens target and marks read', (t) async {
    final s = AppStore()..login(Role.parent);
    await showPage(t, s, const NotificationsScreen(), navKey: navigatorKey);
    final unread = s.unreadNotifs;
    await tapText(t, 'Fee due soon');
    expect(s.unreadNotifs, unread - 1);
    expect(find.text('School Fees'), findsOneWidget);
    s.dispose();
  });

  testWidgets('Teacher posts announcement to students; admin deletes event', (t) async {
    final s = AppStore()..login(Role.teacher);
    await showPage(t, s, const ComposeAnnouncementScreen());
    expect(find.text('Everyone'), findsNothing); // teachers can't broadcast to everyone
    await enter(t, 'e.g. School closed on Friday', 'Quiz on Friday');
    await enter(t, 'Write your announcement...', 'Chapter 4 quiz, bring a calculator.');
    await tapText(t, 'Post Announcement');
    expect(s.announcements.first.title, 'Quiz on Friday');
    s.login(Role.student);
    expect(s.myNotifs.first.title, 'Quiz on Friday');

    s.login(Role.admin);
    final events = s.events.length;
    await showPage(t, s, const EventsScreen());
    await tapText(t, 'Annual Science Fair');
    await tapText(t, 'Cancel event');
    expect(s.events.length, events - 1);
    s.dispose();
  });
}
