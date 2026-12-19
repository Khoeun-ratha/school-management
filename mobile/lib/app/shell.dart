import 'dart:async';

import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/store.dart';
import '../screens/admin.dart';
import '../screens/common.dart';
import '../screens/leave.dart';
import '../screens/parent.dart';
import '../screens/student.dart';
import '../screens/teacher.dart';
import '../theme.dart';
import '../widgets/common.dart';

final navigatorKey = GlobalKey<NavigatorState>();

/// Root screen after login: bottom navigation that differs per role.
class RoleShell extends StatefulWidget {
  const RoleShell({super.key});
  @override
  State<RoleShell> createState() => RoleShellState();

  static RoleShellState? of(BuildContext context) =>
      context.findAncestorStateOfType<RoleShellState>();
}

class _TabDef {
  const _TabDef(this.icon, this.activeIcon, this.label, this.page, {this.key});
  final IconData icon, activeIcon;
  final String label;
  final Widget page;
  final String? key;
}

class RoleShellState extends State<RoleShell> {
  int index = 0;

  void select(String key) {
    final i = _tabs(AppStore.read(context).role!)
        .indexWhere((t) => t.key == key);
    if (i >= 0) setState(() => index = i);
  }

  List<_TabDef> _tabs(Role r) => switch (r) {
    Role.admin => const [
      _TabDef(
        Icons.dashboard_outlined,
        Icons.dashboard_rounded,
        'Dashboard',
        AdminDashboard(),
        key: 'home',
      ),
      _TabDef(
        Icons.group_outlined,
        Icons.group_rounded,
        'Users',
        UsersScreen(),
        key: 'users',
      ),
      _TabDef(
        Icons.calendar_month_outlined,
        Icons.calendar_month_rounded,
        'Schedule',
        AdminScheduleScreen(),
        key: 'schedule',
      ),
      _TabDef(
        Icons.payments_outlined,
        Icons.payments_rounded,
        'Fees',
        AdminFeesScreen(),
        key: 'fees',
      ),
      _TabDef(
        Icons.settings_outlined,
        Icons.settings_rounded,
        'Settings',
        MenuScreen(),
        key: 'menu',
      ),
    ],
    Role.teacher => const [
      _TabDef(
        Icons.home_outlined,
        Icons.home_rounded,
        'Home',
        TeacherHome(),
        key: 'home',
      ),
      _TabDef(
        Icons.group_outlined,
        Icons.group_rounded,
        'Students',
        TeacherStudentsScreen(),
        key: 'students',
      ),
      _TabDef(
        Icons.calendar_month_outlined,
        Icons.calendar_month_rounded,
        'Schedule',
        TimetableScreen(),
        key: 'schedule',
      ),
      _TabDef(
        Icons.chat_bubble_outline_rounded,
        Icons.chat_bubble_rounded,
        'Messages',
        MessagesScreen(),
        key: 'messages',
      ),
      _TabDef(
        Icons.menu_rounded,
        Icons.menu_rounded,
        'Menu',
        MenuScreen(),
        key: 'menu',
      ),
    ],
    Role.student => const [
      _TabDef(
        Icons.home_outlined,
        Icons.home_rounded,
        'Home',
        StudentHome(),
        key: 'home',
      ),
      _TabDef(
        Icons.calendar_month_outlined,
        Icons.calendar_month_rounded,
        'Timetable',
        TimetableScreen(),
        key: 'schedule',
      ),
      _TabDef(
        Icons.assignment_outlined,
        Icons.assignment_rounded,
        'Tasks',
        StudentTasksScreen(),
        key: 'tasks',
      ),
      _TabDef(
        Icons.insights_outlined,
        Icons.insights_rounded,
        'Grades',
        StudentGradesScreen(),
        key: 'grades',
      ),
      _TabDef(
        Icons.menu_rounded,
        Icons.menu_rounded,
        'Menu',
        MenuScreen(),
        key: 'menu',
      ),
    ],
    Role.parent => const [
      _TabDef(
        Icons.home_outlined,
        Icons.home_rounded,
        'Home',
        ParentHome(),
        key: 'home',
      ),
      _TabDef(
        Icons.event_available_outlined,
        Icons.event_available_rounded,
        'Attendance',
        ParentAttendanceTab(),
        key: 'attendance',
      ),
      _TabDef(
        Icons.account_balance_wallet_outlined,
        Icons.account_balance_wallet_rounded,
        'Fees',
        ParentFeesScreen(),
        key: 'fees',
      ),
      _TabDef(
        Icons.chat_bubble_outline_rounded,
        Icons.chat_bubble_rounded,
        'Messages',
        MessagesScreen(),
        key: 'messages',
      ),
      _TabDef(
        Icons.menu_rounded,
        Icons.menu_rounded,
        'Menu',
        MenuScreen(),
        key: 'menu',
      ),
    ],
  };

  @override
  Widget build(BuildContext context) {
    final store = AppStore.of(context);
    if (store.role == null) return const SizedBox();
    final tabs = _tabs(store.role!);
    final msgs = store.unreadMsgs;
    return PopScope(
      canPop: index == 0,
      onPopInvokedWithResult: (didPop, _) {
        // Android back button: return to the Home tab before leaving the app.
        if (!didPop) setState(() => index = 0);
      },
      child: Scaffold(
        body: IndexedStack(
          index: index.clamp(0, tabs.length - 1),
          children: [for (final t in tabs) t.page],
        ),
        bottomNavigationBar: Container(
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: C.border)),
          ),
          child: NavigationBar(
            selectedIndex: index.clamp(0, tabs.length - 1),
            onDestinationSelected: (i) => setState(() => index = i),
            labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
            destinations: [
              for (final t in tabs)
                NavigationDestination(
                  icon: Badge(
                    isLabelVisible: t.key == 'messages' && msgs > 0,
                    label: Text('$msgs'),
                    child: Icon(t.icon),
                  ),
                  selectedIcon: Badge(
                    isLabelVisible: t.key == 'messages' && msgs > 0,
                    label: Text('$msgs'),
                    child: Icon(t.activeIcon),
                  ),
                  label: t.label,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Opens the screen a notification points to.
void openLink(BuildContext context, String? link) {
  if (link == null) return;
  final store = AppStore.read(context);
  final role = store.role;
  final parts = link.split(':');
  Widget? page;
  switch (parts[0]) {
    case 'fees':
      page = role == Role.parent
          ? const ParentFeesScreen()
          : const AdminFeesScreen();
    case 'reports':
      page = const ReportsScreen();
    case 'assignment':
      page = AssignmentDetailScreen(parts[1]);
    case 'tasks':
      page = const StudentTasksScreen();
    case 'task':
      page = TaskDetailScreen(parts[1]);
    case 'attendance':
      page = AttendanceHistoryScreen(
        role == Role.parent ? store.myChild.id : 's1',
      );
    case 'report':
      page = ReportCardScreen(store.myChild.id);
    case 'grades':
      page = const StudentGradesScreen();
    case 'announcements':
      page = const AnnouncementsScreen();
    case 'events':
      page = const EventsScreen();
    case 'chat':
      page = ChatScreen(parts[1]);
    case 'leaves':
      page = const LeaveRequestsScreen();
  }
  if (page != null) push(context, page);
}

/// Shows live "push notification" banners at the top of the app.
class ToastHost extends StatefulWidget {
  const ToastHost({super.key, required this.store, required this.child});
  final AppStore store;
  final Widget child;
  @override
  State<ToastHost> createState() => _ToastHostState();
}

class _ToastHostState extends State<ToastHost> {
  final _items = <AppNotif>[];
  StreamSubscription<AppNotif>? _sub;

  @override
  void initState() {
    super.initState();
    _sub = widget.store.toasts.stream.listen((n) {
      // The server refused it: don't leave "sent" or "saved" on screen next to the error.
      if (mounted && n.title == "Couldn't save") ScaffoldMessenger.maybeOf(context)?.clearSnackBars();
      setState(() {
        _items.insert(0, n);
        if (_items.length > 3) _items.removeLast();
      });
      Future.delayed(const Duration(seconds: 4), () {
        if (mounted) setState(() => _items.remove(n));
      });
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      widget.child,
      Positioned(
        left: 12,
        right: 12,
        top: MediaQuery.of(context).padding.top + 8,
        child: Column(
          children: [
            for (final n in _items)
              TweenAnimationBuilder<double>(
                key: ValueKey(n.id),
                tween: Tween(begin: 0, end: 1),
                duration: const Duration(milliseconds: 350),
                curve: Curves.easeOutBack,
                builder: (_, v, child) => Opacity(
                  opacity: v.clamp(0, 1),
                  child: Transform.translate(
                    offset: Offset(0, -30 * (1 - v)),
                    child: child,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Material(
                    color: C.surface2.withValues(alpha: .97),
                    elevation: 10,
                    shadowColor: Colors.black,
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () {
                        setState(() => _items.remove(n));
                        widget.store.readNotif(n);
                        final ctx = navigatorKey.currentContext;
                        if (ctx != null) openLink(ctx, n.link);
                      },
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: C.border),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            IconBox(n.icon, n.color, size: 34, radius: 10),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          n.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                            color: C.text,
                                          ),
                                        ),
                                      ),
                                      const Text(
                                        'now',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: C.dim,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    n.body,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: C.muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    ],
  );
}
