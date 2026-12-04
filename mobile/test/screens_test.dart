import 'dart:io';

import 'package:educonnect/app/shell.dart';
import 'package:educonnect/data/models.dart';
import 'package:educonnect/data/store.dart';
import 'package:educonnect/screens/admin.dart';
import 'package:educonnect/screens/auth.dart';
import 'package:educonnect/screens/common.dart';
import 'package:educonnect/screens/leave.dart';
import 'package:educonnect/screens/parent.dart';
import 'package:educonnect/screens/student.dart';
import 'package:educonnect/screens/teacher.dart';
import 'package:educonnect/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Renders every screen on a phone-sized viewport for each role and fails on
/// any exception or layout overflow.
Future<void> _loadFont(String family, List<String> paths) async {
  final loader = FontLoader(family);
  for (final p in paths) {
    final f = File(p);
    if (f.existsSync()) loader.addFont(Future.value(ByteData.view(f.readAsBytesSync().buffer)));
  }
  await loader.load();
}

void main() {
  setUpAll(() async {
    // Use a real font so text widths (and overflow checks) match a device.
    const fonts = ['C:/Windows/Fonts/arial.ttf', 'C:/Windows/Fonts/arialbd.ttf'];
    await _loadFont('Roboto', fonts);
  });

  Future<void> show(WidgetTester tester, AppStore store, Widget page) async {
    await tester.pumpWidget(StoreScope(
      store: store,
      child: MaterialApp(theme: buildTheme(), navigatorKey: GlobalKey<NavigatorState>(), home: page),
    ));
    await tester.pump(const Duration(milliseconds: 900));
  }

  setUp(() {
    final binding = TestWidgetsFlutterBinding.ensureInitialized();
    binding.platformDispatcher.views.first.physicalSize = const Size(390 * 3, 844 * 3);
    binding.platformDispatcher.views.first.devicePixelRatio = 3;
  });

  final auth = <String, Widget>{
    'login': const LoginScreen(),
    'register': const RegisterScreen(),
    'role': const RoleSelectionScreen(),
    'forgot': const ForgotPasswordScreen(),
    'otp': OtpScreen(onVerified: (_) {}),
    'reset': const ResetPasswordScreen(),
  };
  for (final e in auth.entries) {
    testWidgets('auth: ${e.key}', (t) async {
      final s = AppStore();
      await show(t, s, e.value);
      s.dispose();
    });
  }

  final byRole = <Role, Map<String, Widget Function()>>{
    Role.admin: {
      'shell': () => const RoleShell(),
      'users': () => const UsersScreen(),
      'teachers': () => const UsersScreen(initialTab: 1),
      'studentProfile': () => const StudentProfileScreen('s1'),
      'studentForm': () => const StudentFormScreen(sid: 's1'),
      'studentNew': () => const StudentFormScreen(),
      'teacherProfile': () => const TeacherProfileScreen('t1'),
      'teacherForm': () => const TeacherFormScreen(),
      'schedule': () => const AdminScheduleScreen(),
      'fees': () => const AdminFeesScreen(),
      'announce': () => const ComposeAnnouncementScreen(),
      'reports': () => const ReportsScreen(),
      'activity': () => const ActivityScreen(),
      'events': () => const EventsScreen(),
      'addEvent': () => const AddEventScreen(),
      'menu': () => const MenuScreen(),
      'notifs': () => const NotificationsScreen(),
      'messages': () => const MessagesScreen(),
      'chat': () => const ChatScreen('th2'),
      'announcements': () => const AnnouncementsScreen(),
      'leaves': () => const LeaveRequestsScreen(),
      'classNew': () => const ClassFormScreen(),
      'classEdit': () => const ClassFormScreen(cid: 'c1'),
      'teacherEdit': () => const TeacherFormScreen(tid: 't2'),
      'profile': () => const ProfileScreen(),
    },
    Role.teacher: {
      'shell': () => const RoleShell(),
      'home': () => const TeacherHome(),
      'attendance': () => const AttendanceScreen(cid: 'c1'),
      'students': () => const TeacherStudentsScreen(),
      'assignments': () => const AssignmentsScreen(),
      'assignmentForm': () => const AssignmentFormScreen(),
      'assignmentDetail': () => const AssignmentDetailScreen('as1'),
      'gradebook': () => const GradebookScreen(),
      'timetable': () => const TimetableScreen(),
      'chat': () => const ChatScreen('th1'),
      'menu': () => const MenuScreen(),
      'leaves': () => const LeaveRequestsScreen(),
      'composeAnnouncement': () => const ComposeAnnouncementScreen(),
    },
    Role.student: {
      'shell': () => const RoleShell(),
      'home': () => const StudentHome(),
      'timetable': () => const TimetableScreen(),
      'tasks': () => const StudentTasksScreen(),
      'taskTodo': () => const TaskDetailScreen('as2'),
      'taskGraded': () => const TaskDetailScreen('as4'),
      'grades': () => const StudentGradesScreen(),
      'attendance': () => const AttendanceHistoryScreen('s1'),
      'leaves': () => const LeaveRequestsScreen(),
      'menu': () => const MenuScreen(),
    },
    Role.parent: {
      'shell': () => const RoleShell(),
      'home': () => const ParentHome(),
      'attendance': () => const ParentAttendanceTab(),
      'fees': () => const ParentFeesScreen(),
      'pay': () => PaymentScreen('fs1a'),
      'payAll': () => const PaymentScreen.all(['fs1a', 'fs1b', 'fs1c']),
      'report': () => const ReportCardScreen('s1'),
      'childTasks': () => const ChildTasksScreen('s1'),
      'childProfile': () => const StudentProfileScreen('s1', canEdit: false),
      'messages': () => const MessagesScreen(),
      'menu': () => const MenuScreen(),
      'leaves': () => const LeaveRequestsScreen(),
      'leaveForm': () => const LeaveFormScreen('s1'),
      'profile': () => const ProfileScreen(),
    },
  };

  for (final r in byRole.entries) {
    for (final e in r.value.entries) {
      testWidgets('${r.key.name}: ${e.key}', (t) async {
        final s = AppStore()..login(r.key);
        await show(t, s, e.value());
        s.dispose();
      });
    }
  }

  testWidgets('profile tabs + shell tabs render', (t) async {
    final s = AppStore()..login(Role.admin);
    await show(t, s, const StudentProfileScreen('s1'));
    for (final tab in ['Academic', 'Attendance', 'Fees']) {
      await t.tap(find.text(tab).first);
      await t.pump(const Duration(milliseconds: 900));
    }
    for (final role in Role.values) {
      s.login(role);
      await show(t, s, const RoleShell());
      final labels = t.widgetList<NavigationDestination>(find.byType(NavigationDestination)).map((d) => d.label).toList();
      for (final l in labels) {
        await t.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text(l)));
        await t.pump(const Duration(milliseconds: 900));
      }
    }
    s.dispose();
  });

  testWidgets('real-time: teacher marks absent -> parent notified', (t) async {
    final s = AppStore()..login(Role.teacher);
    await show(t, s, const AttendanceScreen(cid: 'c1'));
    final before = s.notifications.where((n) => n.to == 'p1' && !n.read).length;
    s.saveAttendance('c1', {for (final st in s.classStudents('c1')) st.id: st.id == 's1' ? Att.absent : Att.present});
    await t.pump();
    s.login(Role.parent);
    expect(s.myNotifs.where((n) => !n.read).length, greaterThan(before));
    await show(t, s, const ParentHome());
    expect(find.text('ABSENT'), findsWidgets);
    s.dispose();
  });
}
