// Renders the app with real data from the EduConnect API for every role.
// Start the API first (see README); the tests are skipped when it is not running.
// Tests that change data only run when a test server is named, so they never touch the school's database:
//   flutter test --dart-define=EDU_SERVER=http://127.0.0.1:8002
import 'dart:io';

import 'package:educonnect/app/shell.dart';
import 'package:educonnect/data/models.dart';
import 'package:educonnect/data/remote.dart';
import 'package:educonnect/data/store.dart';
import 'package:educonnect/screens/admin.dart';
import 'package:educonnect/screens/common.dart';
import 'package:educonnect/screens/leave.dart';
import 'package:educonnect/screens/parent.dart';
import 'package:educonnect/screens/student.dart';
import 'package:educonnect/screens/teacher.dart';
import 'package:educonnect/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const server = String.fromEnvironment('EDU_SERVER', defaultValue: 'http://127.0.0.1:8000');
const mayWrite = bool.hasEnvironment('EDU_SERVER');
const logins = {
  Role.admin: ('admin@educonnect.edu', 'admin123'),
  Role.teacher: ('teacher@educonnect.edu', 'teacher123'),
  Role.student: ('STU-2024-0891', 'student123'),
  Role.parent: ('parent@educonnect.edu', 'parent123'),
};

Future<void> _loadFont(String family, List<String> paths) async {
  final loader = FontLoader(family);
  for (final p in paths) {
    final f = File(p);
    if (f.existsSync()) loader.addFont(Future.value(ByteData.view(f.readAsBytesSync().buffer)));
  }
  await loader.load();
}

void main() {
  final snaps = <Role, (Remote, Map<String, dynamic>)>{};
  var up = false;

  setUpAll(() async {
    await _loadFont('Roboto', ['C:/Windows/Fonts/arial.ttf', 'C:/Windows/Fonts/arialbd.ttf']);
    HttpOverrides.global = null; // allow real HTTP in this file
    try {
      for (final e in logins.entries) {
        final r = Remote(server);
        await r.login(e.value.$1, e.value.$2);
        snaps[e.key] = (r, await r.get('sync') as Map<String, dynamic>);
      }
      up = true;
    } on ApiError catch (e) {
      // ignore: avoid_print
      print('API not reachable at $server (${e.message}); skipping server tests');
    }
  });

  setUp(() {
    final binding = TestWidgetsFlutterBinding.ensureInitialized();
    binding.platformDispatcher.views.first.physicalSize = const Size(390 * 3, 844 * 3);
    binding.platformDispatcher.views.first.devicePixelRatio = 3;
  });

  AppStore storeFor(Role r) {
    final s = AppStore(server: server)..applySnapshot(snaps[r]!.$1, snaps[r]!.$2);
    // Already read here, so that showing a chat doesn't tell the server it was read.
    for (final t in s.threads) {
      s.reads.putIfAbsent(s.myId!, () => {})[t.id] = DateTime.now();
    }
    return s;
  }

  Future<void> show(WidgetTester t, AppStore s, Widget page) async {
    await t.pumpWidget(StoreScope(store: s, child: MaterialApp(theme: buildTheme(), home: page)));
    await t.pump(const Duration(milliseconds: 900));
  }

  Map<String, Widget Function()> screens(AppStore s) => switch (s.role!) {
        Role.admin => {
            'users': () => const UsersScreen(),
            'teachers': () => const UsersScreen(initialTab: 1),
            'studentProfile': () => StudentProfileScreen(s.students.first.id),
            'studentForm': () => StudentFormScreen(sid: s.students.first.id),
            'schedule': () => const AdminScheduleScreen(),
            'fees': () => const AdminFeesScreen(),
            'reports': () => const ReportsScreen(),
            'activity': () => const ActivityScreen(),
            'events': () => const EventsScreen(),
            'messages': () => const MessagesScreen(),
            'notifs': () => const NotificationsScreen(),
            'leaves': () => const LeaveRequestsScreen(),
            'classEdit': () => ClassFormScreen(cid: s.classes.first.id),
            'teacherProfile': () => TeacherProfileScreen(s.teachers.first.id),
          },
        Role.teacher => {
            'home': () => const TeacherHome(),
            'attendance': () => const AttendanceScreen(cid: 'c1'),
            'students': () => const TeacherStudentsScreen(),
            'assignments': () => const AssignmentsScreen(),
            'assignmentDetail': () => AssignmentDetailScreen(s.assignments.first.id),
            'gradebook': () => const GradebookScreen(),
            'timetable': () => const TimetableScreen(),
            if (s.threads.isNotEmpty) 'chat': () => ChatScreen(s.threads.first.id),
            'leaves': () => const LeaveRequestsScreen(),
          },
        Role.student => {
            'home': () => const StudentHome(),
            'tasks': () => const StudentTasksScreen(),
            'task': () => TaskDetailScreen(s.assignmentsFor('s1').first.id),
            'grades': () => const StudentGradesScreen(),
            'attendance': () => const AttendanceHistoryScreen('s1'),
            'timetable': () => const TimetableScreen(),
          },
        Role.parent => {
            'home': () => const ParentHome(),
            'attendance': () => const ParentAttendanceTab(),
            'fees': () => const ParentFeesScreen(),
            'pay': () => PaymentScreen(s.feesOf('s1').first.id),
            'report': () => const ReportCardScreen('s1'),
            'childTasks': () => const ChildTasksScreen('s1'),
            'leaves': () => const LeaveRequestsScreen(),
            'leaveForm': () => const LeaveFormScreen('s1'),
            'messages': () => const MessagesScreen(),
          },
      };

  for (final role in Role.values) {
    testWidgets('server data: ${role.name} screens render', (t) async {
      if (!up) return markTestSkipped('API not running');
      final s = storeFor(role);
      expect(s.online, isTrue);
      expect(s.me.name, isNotEmpty);
      await show(t, s, const RoleShell());
      final labels = t.widgetList<NavigationDestination>(find.byType(NavigationDestination)).map((d) => d.label).toList();
      for (final l in labels) {
        await t.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text(l)));
        await t.pump(const Duration(milliseconds: 900));
      }
      for (final e in screens(s).entries) {
        await show(t, s, e.value());
      }
      await show(t, s, const MenuScreen());
      await t.pumpWidget(const SizedBox());
      s.dispose();
    });
  }

  test('server data: parent sees only their child', () {
    if (!up) return markTestSkipped('API not running');
    final s = storeFor(Role.parent);
    expect(s.myChild.name, 'Michael Scott');
    expect(s.students.map((x) => x.id), ['s1']);
    expect(s.feesOf('s1'), isNotEmpty);
    expect(s.gpa('s1'), greaterThan(0));
    s.dispose();
  });

  test('server round trip: parent leave -> admin approves -> parent gets live notification', () async {
    if (!mayWrite) return markTestSkipped('Changes data: name a test server with --dart-define=EDU_SERVER');
    if (!up) return markTestSkipped('API not running');
    final parent = AppStore(server: server);
    final admin = AppStore(server: server);
    expect(await parent.signInRemote('parent@educonnect.edu', 'parent123'), isNull);
    expect(await admin.signInRemote('admin@educonnect.edu', 'admin123'), isNull);
    final toasts = <AppNotif>[];
    parent.toasts.stream.listen(toasts.add);
    await Future.delayed(const Duration(milliseconds: 500)); // live feed connects

    final from = DateTime.now().add(Duration(days: 40 + DateTime.now().millisecondsSinceEpoch % 900)); // fresh date each run
    parent.requestLeave('s1', from, from, 'Family', 'Round-trip test ${DateTime.now().millisecondsSinceEpoch}');
    Future<void> until(String what, bool Function() ok) async {
      for (var i = 0; i < 150 && !ok(); i++) {
        await Future.delayed(const Duration(milliseconds: 100));
      }
      expect(ok(), isTrue, reason: '$what · ${toasts.map((n) => '${n.title}: ${n.body}').join(' | ')}');
    }

    await until('admin sees request', () => admin.pendingLeaves.any((l) => l.reason.startsWith('Round-trip')));
    final leave = admin.pendingLeaves.firstWhere((l) => l.reason.startsWith('Round-trip'));
    admin.decideLeave(leave.id, true);
    await until('parent sees approval', () => parent.leaves.any((l) => l.reason == leave.reason && l.status == LeaveStatus.approved));
    await until('parent gets live toast', () => toasts.any((n) => n.title.toLowerCase().contains('approved')));
    parent.logout();
    admin.logout();
    expect(parent.online, isFalse);
    expect(parent.students.length, 12, reason: 'logout restores the offline demo data');
    parent.dispose();
    admin.dispose();
  });

  test('gradebook: missing scores are not 0, typed scores survive a sync, 0 and half marks are published', () async {
    if (!mayWrite) return markTestSkipped('Changes data: name a test server with --dart-define=EDU_SERVER');
    if (!up) return markTestSkipped('API not running');
    final t = AppStore(server: server);
    expect(await t.signInRemote('teacher@educonnect.edu', 'teacher123'), isNull);
    final c = t.teacherClasses('t1').firstWhere((c) => c.section == '10-A');
    final kids = t.classStudents(c.id);
    final (a, b, other) = (kids[0], kids[1], kids[2]);
    expect(t.grades[other.id]!['Mathematics']![2], isNull);
    expect(scoreText(t.grades[other.id]!['Mathematics']![2]), '–');
    expect(t.overall(other.id), greaterThan(0));

    t.updateGrade(a.id, 'Mathematics', 2, 0);
    t.updateGrade(b.id, 'Mathematics', 2, 72.5);
    await t.sync();
    expect(t.grades[b.id]!['Mathematics']![2], 72.5, reason: 'a sync must not wipe scores being entered');
    t.publishGrades(c.id);

    final r = Remote(server);
    await r.login('teacher@educonnect.edu', 'teacher123');
    late Map<String, dynamic> rows;
    for (var i = 0; i < 50; i++) {
      final book = await r.get('gradebook?section=10-A') as Map<String, dynamic>;
      rows = {for (final x in (book['rows'] as List).cast<Map<String, dynamic>>()) x['name'] as String: x};
      if (rows[b.name]!['published'] == true && rows[b.name]!['term2'] != null) break;
      await Future.delayed(const Duration(milliseconds: 100));
    }
    expect(rows[a.name]!['term2'], 0);
    expect(rows[b.name]!['term2'], 72.5);
    expect(rows[other.name]!['term2'], isNull);
    await r.logout();
    t.logout();
    t.dispose();
  });

  test('server auth: one-time password must be replaced; a session ended elsewhere signs out', () async {
    if (!mayWrite) return markTestSkipped('Changes data: name a test server with --dart-define=EDU_SERVER');
    if (!up) return markTestSkipped('API not running');
    final admin = Remote(server);
    await admin.login('admin@educonnect.edu', 'admin123');
    final teacher = (await admin.get('users') as List).cast<Map<String, dynamic>>().firstWhere((u) => u['role'] == 'teacher' && u['email'] != 'teacher@educonnect.edu');
    final email = teacher['email'] as String;
    final oneTime = (await admin.post('users/${teacher['id']}/reset-password') as Map)['password'] as String;

    final s = AppStore(server: server);
    expect(await s.signInRemote(email, oneTime), isNull);
    expect(s.mustChangePassword, isTrue);
    expect(await s.completePasswordChange(oneTime, 'short'), contains('8 characters'));
    expect(await s.completePasswordChange(oneTime, 'Mobile2025x'), isNull);
    expect(s.mustChangePassword, isFalse);
    expect(s.role, Role.teacher);
    expect(s.students, isNotEmpty);

    // Changing the password on another device ends this session: the app goes back to the login screen.
    var ended = false;
    s.onSessionEnded = () => ended = true;
    final other = Remote(server);
    await other.login(email, 'Mobile2025x');
    await other.post('me/password', {'current': 'Mobile2025x', 'new': 'teacher123'}); // back to the demo password
    await s.sync();
    expect(ended, isTrue);
    expect(s.online, isFalse);
    expect(s.role, isNull);
    await other.logout();
    await admin.logout();
    s.dispose();
  });
}
