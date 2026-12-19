import 'package:flutter/material.dart';

import '../app/shell.dart';
import '../data/models.dart';
import '../data/store.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'common.dart';
import 'leave.dart';
import 'student.dart';

// --------------------------------------------------------------- Dashboard --
class AdminDashboard extends StatelessWidget {
  const AdminDashboard({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppStore.of(context);
    final ft = s.feeTotals();
    final today = s.attendanceToday();
    final shell = RoleShell.of(context);
    return Scaffold(
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 10, 16, 24), children: [
          Row(children: [
            const Av('Principal Smith', size: 44, online: true),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(greeting(), style: const TextStyle(fontSize: 12, color: C.muted)),
                const Text('Principal Smith', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              ]),
            ),
            CircleBtn(Icons.chat_bubble_outline_rounded, badge: s.unreadMsgs, onTap: () => push(context, const MessagesScreen())),
            const SizedBox(width: 8),
            CircleBtn(Icons.notifications_none_rounded, badge: s.unreadNotifs, onTap: () => push(context, const NotificationsScreen())),
          ]),
          const SizedBox(height: 18),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.35,
            children: [
              StatCard(icon: Icons.school_rounded, color: C.primary2, label: 'Students', value: '${s.students.length}', onTap: () => shell?.select('users')),
              StatCard(icon: Icons.person_rounded, color: C.amber, label: 'Teachers', value: '${s.teachers.length}', onTap: () => push(context, const UsersScreen(initialTab: 1))),
              StatCard(icon: Icons.class_rounded, color: C.purple, label: 'Classes', value: '${s.classes.length}', onTap: () => shell?.select('schedule')),
              StatCard(icon: Icons.fact_check_rounded, color: C.green, label: today == null ? 'Attendance (avg)' : 'Attendance today', value: '${today ?? s.attendanceAvg()}%', onTap: () => push(context, const ReportsScreen())),
            ],
          ),
          const SectionTitle('Quick Actions'),
          GridView.count(
            crossAxisCount: 4,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 12,
            childAspectRatio: 1.0,
            children: [
              QuickAction(Icons.person_add_alt_1_rounded, 'Add User', C.primary, filled: true, onTap: () => push(context, const StudentFormScreen())),
              QuickAction(Icons.campaign_rounded, 'Announce', C.purple, onTap: () => push(context, const ComposeAnnouncementScreen())),
              QuickAction(Icons.payments_rounded, 'Pay Fees', C.green, onTap: () => shell?.select('fees')),
              QuickAction(Icons.event_rounded, 'Events', C.red, onTap: () => push(context, const EventsScreen())),
              QuickAction(Icons.insights_rounded, 'Reports', C.teal, onTap: () => push(context, const ReportsScreen())),
              QuickAction(Icons.badge_rounded, 'Teachers', C.amber, onTap: () => push(context, const UsersScreen(initialTab: 1))),
              QuickAction(Icons.calendar_month_rounded, 'Timetable', C.primary2, onTap: () => shell?.select('schedule')),
              QuickAction(Icons.event_busy_rounded, 'Leaves${s.pendingLeaves.isEmpty ? '' : ' (${s.pendingLeaves.length})'}', C.purple, onTap: () => push(context, const LeaveRequestsScreen())),
            ],
          ),
          const SectionTitle('Fee Collection'),
          AppCard(
            onTap: () => shell?.select('fees'),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Collected this term', style: TextStyle(fontSize: 12, color: C.muted)),
                    Text(money(ft.paid), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                  ]),
                ),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  const Text('Outstanding', style: TextStyle(fontSize: 12, color: C.muted)),
                  Text(money(ft.out), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: C.amber)),
                ]),
              ]),
              const SizedBox(height: 12),
              Bar(ft.paid / (ft.paid + ft.out), color: C.green),
              const SizedBox(height: 8),
              Text('${(ft.paid / (ft.paid + ft.out) * 100).round()}% collected · ${ft.overdue} overdue', style: const TextStyle(fontSize: 12, color: C.muted)),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 22, bottom: 10),
            child: Row(children: [
              const Text('Recent Activity', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
              const SizedBox(width: 8),
              const LiveDot(),
              const SizedBox(width: 4),
              const Text('Live', style: TextStyle(fontSize: 11, color: C.green, fontWeight: FontWeight.w600)),
              const Spacer(),
              GestureDetector(onTap: () => push(context, const ActivityScreen()), child: const Text('View All', style: TextStyle(color: C.primary2, fontWeight: FontWeight.w600, fontSize: 13))),
            ]),
          ),
          for (final a in s.activity.take(5)) ActivityTile(a, key: ValueKey(a.at.microsecondsSinceEpoch)),
        ]),
      ),
    );
  }
}

class QuickAction extends StatelessWidget {
  const QuickAction(this.icon, this.label, this.color, {super.key, this.onTap, this.filled = false});
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback? onTap;
  final bool filled;
  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Column(children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(color: filled ? color : C.soft(color), borderRadius: BorderRadius.circular(16)),
            child: Icon(icon, color: filled ? Colors.white : color),
          ),
          const SizedBox(height: 6),
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: C.muted, fontWeight: FontWeight.w500)),
        ]),
      );
}

class ActivityScreen extends StatelessWidget {
  const ActivityScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final s = AppStore.of(context);
    return Scaffold(
      appBar: const Header('Activity Feed', actions: [Row(children: [LiveDot(), SizedBox(width: 6), Text('Live', style: TextStyle(color: C.green, fontSize: 12))])]),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [for (final a in s.activity) ActivityTile(a)]),
    );
  }
}

// ------------------------------------------------------------ Users/Directory --
class UsersScreen extends StatefulWidget {
  const UsersScreen({super.key, this.initialTab = 0});
  final int initialTab;
  @override
  State<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends State<UsersScreen> {
  late int _tab = widget.initialTab;
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: Header(_tab == 0 ? 'Student Directory' : 'Teachers'),
        body: Column(children: [
          Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 12), child: Segmented(options: const ['Students', 'Teachers'], index: _tab, onChanged: (i) => setState(() => _tab = i))),
          Expanded(child: _tab == 0 ? const StudentDirectory() : const TeacherDirectory()),
        ]),
        floatingActionButton: FloatingActionButton(heroTag: null, 
          backgroundColor: C.primary,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          onPressed: () => push(context, _tab == 0 ? const StudentFormScreen() : const TeacherFormScreen()),
          child: const Icon(Icons.person_add_alt_1_rounded),
        ),
      );
}

class SearchBox extends StatelessWidget {
  const SearchBox({super.key, required this.hint, required this.onChanged});
  final String hint;
  final ValueChanged<String> onChanged;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: TextField(
          onChanged: onChanged,
          style: const TextStyle(fontSize: 14),
          decoration: InputDecoration(hintText: hint, prefixIcon: const Icon(Icons.search_rounded, size: 20), contentPadding: const EdgeInsets.symmetric(vertical: 12)),
        ),
      );
}

/// Searchable student list. [sections] limits the list (e.g. a teacher's classes).
class StudentDirectory extends StatefulWidget {
  const StudentDirectory({super.key, this.sections, this.canEdit = true});
  final Set<String>? sections;
  final bool canEdit;
  @override
  State<StudentDirectory> createState() => _StudentDirectoryState();
}

class _StudentDirectoryState extends State<StudentDirectory> {
  String _q = '', _filter = 'All Students';
  @override
  Widget build(BuildContext context) {
    final s = AppStore.of(context);
    final secs = (widget.sections ?? s.students.map((x) => x.section).toSet()).toList()..sort();
    final filters = ['All Students', ...secs.map((x) => 'Grade $x'), 'Active', 'Suspended', 'On leave'];
    final list = s.students.where((x) {
      if (widget.sections != null && !widget.sections!.contains(x.section)) return false;
      if (_q.isNotEmpty && !('${x.name} ${x.studentNo} ${x.section}'.toLowerCase().contains(_q.toLowerCase()))) return false;
      return switch (_filter) {
        'All Students' => true,
        'Active' => x.status == 'active',
        'Suspended' => x.status == 'suspended',
        'On leave' => x.status == 'leave',
        _ => 'Grade ${x.section}' == _filter,
      };
    }).toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    return Column(children: [
      SearchBox(hint: 'Search by name, ID or grade...', onChanged: (v) => setState(() => _q = v)),
      ChipsBar(options: filters, selected: _filter, onSelect: (v) => setState(() => _filter = v)),
      const SizedBox(height: 12),
      Expanded(
        child: list.isEmpty
            ? const EmptyState(Icons.person_search_rounded, 'No students match your search')
            : ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 90), children: [
                for (final x in list)
                  Tile(
                    leading: Av(x.name, size: 44),
                    title: x.name,
                    subtitle: 'Grade ${x.section} • ID: ${x.studentNo.split('-').last}',
                    trailing: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [statusPill(x.status), const SizedBox(height: 6), const Icon(Icons.chevron_right_rounded, color: C.dim, size: 20)]),
                    onTap: () => push(context, StudentProfileScreen(x.id, canEdit: widget.canEdit)),
                  ),
                Center(child: Text('Showing ${list.length} of ${s.students.length} students', style: const TextStyle(fontSize: 12, color: C.dim))),
              ]),
      ),
    ]);
  }
}

class TeacherDirectory extends StatefulWidget {
  const TeacherDirectory({super.key});
  @override
  State<TeacherDirectory> createState() => _TeacherDirectoryState();
}

class _TeacherDirectoryState extends State<TeacherDirectory> {
  String _q = '', _dept = 'All Departments';
  @override
  Widget build(BuildContext context) {
    final s = AppStore.of(context);
    final depts = ['All Departments', ...{for (final t in s.teachers) t.dept}];
    final list = s.teachers.where((t) => (_dept == 'All Departments' || t.dept == _dept) && (_q.isEmpty || '${t.name} ${t.subject} ${t.dept}'.toLowerCase().contains(_q.toLowerCase()))).toList();
    return Column(children: [
      SearchBox(hint: 'Search teachers by name or ID...', onChanged: (v) => setState(() => _q = v)),
      ChipsBar(options: depts, selected: _dept, onSelect: (v) => setState(() => _dept = v)),
      const SizedBox(height: 12),
      Expanded(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 90), children: [
          for (final t in list)
            AppCard(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(12),
              onTap: () => push(context, TeacherProfileScreen(t.id)),
              child: Row(children: [
                Av(t.name, size: 50, online: t.online, square: true),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(t.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text(t.position, style: TextStyle(fontSize: 12, color: [C.primary2, C.green, C.purple, C.amber][t.name.length % 4], fontWeight: FontWeight.w600)),
                    const SizedBox(height: 8),
                    Row(children: [
                      _miniIcon(Icons.mail_outline_rounded, onTap: () => snack(context, 'Opening email to ${t.email}', icon: Icons.mail_rounded, color: C.primary2)),
                      _miniIcon(Icons.call_outlined, onTap: () => snack(context, 'Calling ${t.phone}…', icon: Icons.call_rounded)),
                      _miniIcon(Icons.chat_bubble_outline_rounded, onTap: () {
                        final st = AppStore.read(context);
                        push(context, ChatScreen(st.openThread(st.myId!, t.id)));
                      }),
                    ]),
                  ]),
                ),
                if (t.status == 'leave') ...[const Pill('On leave', C.amber), const SizedBox(width: 4)],
                IconButton(icon: const Icon(Icons.more_vert_rounded, color: C.dim), onPressed: () => _menu(context, t)),
              ]),
            ),
          Center(child: Text('Showing ${list.length} of ${s.teachers.length} teachers', style: const TextStyle(fontSize: 12, color: C.dim))),
        ]),
      ),
    ]);
  }

  void _menu(BuildContext context, Teacher t) {
    final s = AppStore.read(context);
    showAppSheet(
      context,
      (c) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [Av(t.name, size: 44, online: t.online), const SizedBox(width: 12), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(t.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)), Text(t.position, style: const TextStyle(fontSize: 12, color: C.muted))]))]),
        const SizedBox(height: 14),
        for (final (icon, color, label, fn) in <(IconData, Color, String, VoidCallback)>[
          (Icons.person_rounded, C.primary2, 'View profile', () => push(context, TeacherProfileScreen(t.id))),
          (Icons.chat_rounded, C.purple, 'Send message', () => push(context, ChatScreen(s.openThread(s.myId!, t.id)))),
          if (s.role == Role.admin) (Icons.edit_rounded, C.teal, 'Edit details', () => push(context, TeacherFormScreen(tid: t.id))),
          if (s.role == Role.admin) (Icons.calendar_month_rounded, C.green, 'Assign a class', () => push(context, ClassFormScreen(teacherId: t.id))),
          if (s.role == Role.admin)
            (t.status == 'leave' ? Icons.check_circle_rounded : Icons.beach_access_rounded, C.amber, t.status == 'leave' ? 'Mark as active' : 'Mark as on leave', () {
              s.setTeacherStatus(t.id, t.status == 'leave' ? 'active' : 'leave');
              snack(context, '${t.display} is now ${t.status == 'leave' ? 'on leave' : 'active'}');
            }),
        ])
          Tile(
            leading: IconBox(icon, color),
            title: label,
            trailing: const Icon(Icons.chevron_right_rounded, color: C.dim),
            onTap: () {
              Navigator.pop(c);
              fn();
            },
          ),
      ]),
    );
  }

  Widget _miniIcon(IconData i, {VoidCallback? onTap}) => Padding(
        padding: const EdgeInsets.only(right: 14),
        child: InkWell(onTap: onTap, child: Icon(i, size: 17, color: C.muted)),
      );
}

// --------------------------------------------------------- Student profile --
class StudentProfileScreen extends StatefulWidget {
  const StudentProfileScreen(this.sid, {super.key, this.canEdit = true});
  final String sid;
  final bool canEdit;
  @override
  State<StudentProfileScreen> createState() => _StudentProfileScreenState();
}

class _StudentProfileScreenState extends State<StudentProfileScreen> {
  int _tab = 0;
  @override
  Widget build(BuildContext context) {
    final s = AppStore.of(context);
    final st = s.student(widget.sid);
    if (st == null) return const Scaffold(body: EmptyState(Icons.person_off_rounded, 'Student not found'));
    final g = s.parent(st.guardianId);
    final att = s.attendanceOf(st.id);
    return Scaffold(
      body: Column(children: [
        Container(
          decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [C.primary, Color(0xFF1452D6)])),
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
              child: Column(children: [
                Row(children: [
                  CircleBtn(Icons.arrow_back_ios_new_rounded, bg: Colors.white24, color: Colors.white, onTap: () => Navigator.pop(context)),
                  const Expanded(child: Text('Student Profile', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16))),
                  if (widget.canEdit)
                    CircleBtn(Icons.edit_rounded, bg: Colors.white24, color: Colors.white, onTap: () => push(context, StudentFormScreen(sid: st.id)))
                  else
                    const SizedBox(width: 40),
                ]),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(26), color: Colors.white),
                  child: Av(st.name, size: 86, square: true, online: st.status == 'active'),
                ),
                const SizedBox(height: 10),
                Text(st.name, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
                Text('ID: #${st.studentNo}', style: const TextStyle(fontSize: 12, color: Colors.white70)),
                const SizedBox(height: 8),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [_pill('Grade ${st.section}'), _pill(st.stream), _pill(st.status == 'active' ? 'Active' : st.status)]),
              ]),
            ),
          ),
        ),
        Container(
          color: C.bg,
          child: Row(children: [
            for (final (i, t) in ['Personal Info', 'Academic', 'Attendance', if (s.role != Role.teacher) 'Fees'].indexed)
              Expanded(
                child: InkWell(
                  onTap: () => setState(() => _tab = i),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    decoration: BoxDecoration(border: Border(bottom: BorderSide(color: _tab == i ? C.primary2 : C.border, width: _tab == i ? 2 : 1))),
                    child: Text(t, textAlign: TextAlign.center, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _tab == i ? C.primary2 : C.muted)),
                  ),
                ),
              ),
          ]),
        ),
        Expanded(
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 14, 16, 24), children: switch (_tab) {
            0 => [
                Row(children: [
                  Expanded(child: _mini('Attendance', '${att.pct}%', 'Overall', C.green)),
                  const SizedBox(width: 10),
                  Expanded(child: _mini('GPA Score', s.gpa(st.id).toStringAsFixed(2), 'Rank ${s.rank(st.id)}', C.primary2)),
                ]),
                const SizedBox(height: 10),
                AppCard(
                  child: Column(children: [
                    KV(icon: Icons.person_rounded, color: C.primary2, label: 'Full Name', value: st.name),
                    KV(icon: Icons.cake_rounded, color: C.red, label: 'Date of Birth', value: '${fmtDob(st.dob)} (${st.age} yrs)'),
                    KV(icon: Icons.wc_rounded, color: C.teal, label: 'Gender', value: st.gender),
                    KV(icon: Icons.call_rounded, color: C.purple, label: 'Contact Number', value: st.phone.isEmpty ? '—' : st.phone),
                    KV(icon: Icons.home_rounded, color: C.green, label: 'Home Address', value: st.address),
                  ]),
                ),
                const SectionTitle('Guardian Information'),
                if (g != null)
                  AppCard(
                    child: Column(children: [
                      Row(children: [
                        Av(g.name, size: 42),
                        const SizedBox(width: 12),
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(g.name, style: const TextStyle(fontWeight: FontWeight.w700)), Text('${g.relation} • Primary Guardian', style: const TextStyle(fontSize: 12, color: C.muted))])),
                        CircleBtn(Icons.call_rounded, color: C.green, onTap: () => snack(context, 'Calling ${g.phone}…', icon: Icons.call_rounded)),
                        const SizedBox(width: 8),
                        CircleBtn(Icons.chat_rounded, color: C.primary2, onTap: () {
                          final store = AppStore.read(context);
                          push(context, ChatScreen(store.openThread(store.myId!, g.id)));
                        }),
                      ]),
                      const Divider(height: 24),
                      Row(children: [
                        Expanded(child: _lv('OCCUPATION', g.occupation)),
                        Expanded(child: _lv('OFFICE', g.office)),
                      ]),
                    ]),
                  ),
                const SectionTitle('Health & Medical'),
                AppCard(child: Row(children: [Expanded(child: _lv('Blood Group', st.blood, color: C.red, icon: Icons.water_drop_rounded)), Expanded(child: _lv('Allergies', st.allergies))])),
                if (widget.canEdit && s.role == Role.admin) ...[
                  const SizedBox(height: 18),
                  PrimaryButton(st.status == 'active' ? 'Suspend Student' : 'Reactivate Student', outlined: st.status != 'active', color: C.red, icon: st.status == 'active' ? Icons.block_rounded : Icons.check_circle_rounded, onPressed: () async {
                    final active = st.status == 'active';
                    if (await confirmSheet(context, active ? 'Suspend ${st.name}?' : 'Reactivate ${st.name}?', active ? 'The student will be marked as suspended. You can reactivate at any time.' : 'The student will be marked as active again.', active ? 'Suspend' : 'Reactivate', danger: active)) {
                      s.setStudentStatus(st.id, active ? 'suspended' : 'active');
                    }
                  }),
                ],
              ],
            1 => [AcademicSummary(st.id)],
            2 => [AttendanceSummary(st.id)],
            _ => [FeeList(st.id, adminActions: s.role == Role.admin)],
          }),
        ),
      ]),
    );
  }

  Widget _pill(String t) => Container(
        margin: const EdgeInsets.symmetric(horizontal: 3),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(20)),
        child: Text(t, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
      );

  Widget _mini(String l, String v, String sub, Color c) => AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(l, style: const TextStyle(fontSize: 11, color: C.muted)),
          const SizedBox(height: 4),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(v, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: c)),
            const SizedBox(width: 6),
            Padding(padding: const EdgeInsets.only(bottom: 3), child: Text(sub, style: const TextStyle(fontSize: 11, color: C.muted))),
          ]),
        ]),
      );

  Widget _lv(String l, String v, {Color? color, IconData? icon}) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(l, style: const TextStyle(fontSize: 11, color: C.muted)),
        const SizedBox(height: 3),
        Row(children: [
          if (icon != null) ...[Icon(icon, size: 15, color: color), const SizedBox(width: 4)],
          Flexible(child: Text(v, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: color))),
        ]),
      ]);
}

class AcademicSummary extends StatelessWidget {
  const AcademicSummary(this.sid, {super.key});
  final String sid;
  @override
  Widget build(BuildContext context) {
    final s = AppStore.of(context);
    final g = s.grades[sid] ?? {};
    return Column(children: [
      AppCard(
        child: Row(children: [
          Ring(s.gpa(sid) / 4, label: s.gpa(sid).toStringAsFixed(2)),
          const SizedBox(width: 16),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('Cumulative GPA', style: TextStyle(color: C.muted, fontSize: 12)), Text('Rank #${s.rank(sid)} in class', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16))])),
        ]),
      ),
      const SizedBox(height: 10),
      for (final e in g.entries)
        AppCard(
          margin: const EdgeInsets.only(bottom: 10),
          child: Column(children: [
            Row(children: [
              Expanded(child: Text(e.key, style: const TextStyle(fontWeight: FontWeight.w700))),
              Text(scoreText(AppStore.average(e.value), suffix: '%'), style: TextStyle(fontWeight: FontWeight.w800, color: gradeColor(AppStore.average(e.value)))),
              const SizedBox(width: 8),
              Pill(letter(AppStore.average(e.value)), gradeColor(AppStore.average(e.value))),
            ]),
            const SizedBox(height: 10),
            Bar((AppStore.average(e.value) ?? 0) / 100, color: gradeColor(AppStore.average(e.value))),
            const SizedBox(height: 8),
            Row(children: [
              Text('Term 1: ${scoreText(e.value[0], suffix: '%')}', style: const TextStyle(fontSize: 11, color: C.muted)),
              const SizedBox(width: 14),
              Text('Mid-term: ${scoreText(e.value[1], suffix: '%')}', style: const TextStyle(fontSize: 11, color: C.muted)),
              const SizedBox(width: 14),
              Text('Term 2: ${scoreText(e.value[2], suffix: '%')}', style: const TextStyle(fontSize: 11, color: C.muted)),
            ]),
          ]),
        ),
    ]);
  }
}

Color gradeColor(num? v) => v == null ? C.dim : v >= 85 ? C.green : (v >= 70 ? C.primary2 : (v >= 55 ? C.amber : C.red));
/// Same scale as the server and the website. "–" when no score has been entered.
String letter(num? v) {
  if (v == null) return '–';
  for (final (cut, l) in const [(93, 'A'), (90, 'A-'), (87, 'B+'), (83, 'B'), (80, 'B-'), (77, 'C+'), (73, 'C'), (70, 'C-'), (65, 'D')]) {
    if (v >= cut) return l;
  }
  return 'F';
}

/// 72 → "72", 72.5 → "72.5", not entered → "–".
String scoreText(num? v, {String suffix = ''}) {
  if (v == null) return '–';
  final t = v.toStringAsFixed(1);
  return '${t.endsWith('.0') ? t.substring(0, t.length - 2) : t}$suffix';
}

class FeeList extends StatelessWidget {
  const FeeList(this.sid, {super.key, this.adminActions = false});
  final String sid;
  final bool adminActions;
  @override
  Widget build(BuildContext context) {
    final s = AppStore.of(context);
    final fees = s.feesOf(sid);
    if (fees.isEmpty) return const EmptyState(Icons.receipt_long_rounded, 'No fees');
    return Column(children: [
      for (final f in fees)
        Tile(
          leading: IconBox(f.status == FeeStatus.paid ? Icons.check_circle_rounded : Icons.receipt_long_rounded, f.status == FeeStatus.paid ? C.green : (f.status == FeeStatus.overdue ? C.red : C.amber)),
          title: f.title,
          subtitle: f.status == FeeStatus.paid ? 'Paid ${fmtDate(f.paidAt!, short: true)}${f.method != null ? ' · ${f.method}' : ''}' : 'Due ${fmtDate(f.due, short: true)}',
          trailing: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [Text(money(f.amount), style: const TextStyle(fontWeight: FontWeight.w800)), const SizedBox(height: 4), feePill(f.status)]),
          onTap: adminActions ? () => showFeeActions(context, f) : null,
        ),
    ]);
  }
}

void showFeeActions(BuildContext context, Fee f) {
  final s = AppStore.read(context);
  final st = s.student(f.studentId)!;
  showAppSheet(
    context,
    (c) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Av(st.name, size: 44),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(st.name, style: const TextStyle(fontWeight: FontWeight.w700)), Text('Grade ${st.section} · ${st.studentNo}', style: const TextStyle(fontSize: 12, color: C.muted))])),
        feePill(f.status),
      ]),
      const SizedBox(height: 16),
      AppCard(
        child: Column(children: [
          _row('Fee', f.title),
          _row('Amount', money(f.amount)),
          _row('Due date', fmtDate(f.due)),
          if (f.paidAt != null) _row('Paid on', '${fmtDate(f.paidAt!)} · ${f.method ?? 'Cash'}'),
          if (f.receipt != null) _row('Receipt', f.receipt!),
          if (f.remindedAt != null) _row('Last reminder', timeAgo(f.remindedAt!)),
        ]),
      ),
      const SizedBox(height: 16),
      if (f.status != FeeStatus.paid) ...[
        PrimaryButton('Mark as Paid (Cash)', color: C.green, textColor: const Color(0xFF05230F), icon: Icons.payments_rounded, onPressed: () {
          s.payFee(f.id, 'Cash');
          Navigator.pop(c);
          snack(context, 'Payment recorded for ${st.name}');
        }),
        const SizedBox(height: 10),
        PrimaryButton('Send Reminder to Parent', outlined: true, icon: Icons.notifications_active_rounded, onPressed: () {
          s.remindFee(f.id);
          Navigator.pop(c);
          snack(context, 'Reminder sent to ${s.parent(st.guardianId)?.name}', icon: Icons.send_rounded, color: C.primary2);
        }),
      ] else
        PrimaryButton('Close', outlined: true, onPressed: () => Navigator.pop(c)),
    ]),
  );
}

Widget _row(String k, String v) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(children: [Text(k, style: const TextStyle(color: C.muted, fontSize: 13)), const Spacer(), Text(v, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13))]),
    );

// ------------------------------------------------------------ Student form --
class StudentFormScreen extends StatefulWidget {
  const StudentFormScreen({super.key, this.sid});
  final String? sid;
  @override
  State<StudentFormScreen> createState() => _StudentFormScreenState();
}

class _StudentFormScreenState extends State<StudentFormScreen> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name, _phone, _notes, _address, _gName, _gPhone;
  late DateTime _dob;
  late String _gender, _section;
  bool _saving = false;
  Student? _existing;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_existingInit) return;
    _existingInit = true;
    final s = AppStore.read(context);
    _existing = widget.sid == null ? null : s.student(widget.sid!);
    final e = _existing;
    _name = TextEditingController(text: e?.name ?? '');
    _phone = TextEditingController(text: e == null ? '' : s.parent(e.guardianId)?.phone ?? e.phone);
    _notes = TextEditingController(text: e == null || e.allergies == 'None reported' ? '' : e.allergies);
    _address = TextEditingController(text: e?.address ?? '');
    _gName = TextEditingController();
    _gPhone = TextEditingController();
    _dob = e?.dob ?? DateTime(2010, 5, 15);
    _gender = e?.gender ?? 'Male';
    _section = e?.section ?? '10-A';
  }

  bool _existingInit = false;

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    await Future.delayed(const Duration(milliseconds: 500));
    if (!mounted) return;
    final s = AppStore.read(context);
    if (_existing != null) {
      final e = _existing!;
      e
        ..name = _name.text.trim()
        ..dob = _dob
        ..gender = _gender
        ..section = _section
        ..address = _address.text.trim().isEmpty ? e.address : _address.text.trim()
        ..allergies = _notes.text.trim().isEmpty ? 'None reported' : _notes.text.trim();
      s.parent(e.guardianId)?.phone = _phone.text.trim();
      s.saveStudent(e);
      Navigator.pop(context);
      snack(context, 'Student information saved');
    } else {
      final id = s.newStudentId();
      final st = Student(
        id: id,
        name: _name.text.trim(),
        section: _section,
        gender: _gender,
        dob: _dob,
        guardianId: s.newParentId(),
        studentNo: 'STU-2024-${(900 + s.students.length).toString().padLeft(4, '0')}',
        address: _address.text.trim().isEmpty ? '—' : _address.text.trim(),
        allergies: _notes.text.trim().isEmpty ? 'None reported' : _notes.text.trim(),
        blood: '—',
        stream: 'General',
      );
      s.saveStudent(st, guardianName: _gName.text.trim(), guardianPhone: _gPhone.text.trim());
      Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => StudentProfileScreen(id)));
      snack(context, '${st.name} enrolled in Grade $_section');
    }
  }

  @override
  Widget build(BuildContext context) {
    final isNew = _existing == null;
    return Scaffold(
      appBar: Header(isNew ? 'Add Student' : 'Edit Student', actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel', style: TextStyle(color: C.primary2)))]),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 24), children: [
          Center(
            child: Stack(children: [
              _name.text.isEmpty
                  ? Container(width: 96, height: 96, decoration: BoxDecoration(shape: BoxShape.circle, color: C.surface, border: Border.all(color: C.border)), child: const Icon(Icons.person_rounded, size: 48, color: C.dim))
                  : Av(_name.text, size: 96),
              Positioned(
                right: 0,
                bottom: 0,
                child: GestureDetector(
                  onTap: () => snack(context, 'Photo picker is UI only in this demo', icon: Icons.photo_camera_rounded, color: C.primary2),
                  child: Container(padding: const EdgeInsets.all(7), decoration: BoxDecoration(color: C.primary, shape: BoxShape.circle, border: Border.all(color: C.bg, width: 3)), child: const Icon(Icons.photo_camera_rounded, size: 16)),
                ),
              ),
            ]),
          ),
          const SizedBox(height: 8),
          const Center(child: Text('Change Profile Photo', style: TextStyle(fontSize: 12, color: C.primary2, fontWeight: FontWeight.w600))),
          const SizedBox(height: 18),
          AppField(label: 'Full Name', controller: _name, hint: 'Student full name', onChanged: (_) => setState(() {}), validator: (v) => (v ?? '').trim().length < 2 ? 'Enter the student name' : null),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: AppField(
                label: 'Date of Birth',
                readOnly: true,
                controller: TextEditingController(text: '${_dob.month.toString().padLeft(2, '0')}/${_dob.day.toString().padLeft(2, '0')}/${_dob.year}'),
                suffix: const Icon(Icons.calendar_today_rounded, size: 18),
                onTap: () async {
                  final d = await showDatePicker(context: context, initialDate: _dob, firstDate: DateTime(1995), lastDate: DateTime.now());
                  if (d != null) setState(() => _dob = d);
                },
              ),
            ),
            const SizedBox(width: 10),
            Expanded(child: AppDropdown<String>(label: 'Gender', value: _gender, items: const [('Male', 'Male'), ('Female', 'Female'), ('Other', 'Other')], onChanged: (v) => setState(() => _gender = v))),
          ]),
          AppDropdown<String>(label: 'Grade / Class', value: _section, items: [for (final x in AppStore.sections) (x, 'Grade ${x.split('-')[0]} - Section ${x.split('-')[1]}')], onChanged: (v) => setState(() => _section = v)),
          if (isNew) AppField(label: 'Parent / Guardian Name', controller: _gName, hint: 'e.g. Jane Doe', icon: Icons.family_restroom_rounded),
          AppField(label: 'Parent / Guardian Contact', controller: isNew ? _gPhone : _phone, hint: '+1 (555) 123-4567', icon: Icons.call_rounded, keyboard: TextInputType.phone),
          AppField(label: 'Home Address', controller: _address, hint: 'Street, city', icon: Icons.home_outlined),
          AppField(label: 'Medical Notes (Optional)', controller: _notes, hint: 'Any allergies or conditions...', maxLines: 3),
          const SizedBox(height: 6),
          PrimaryButton(isNew ? 'Enroll Student' : 'Save Information', icon: Icons.save_rounded, loading: _saving, onPressed: _save),
        ]),
      ),
    );
  }
}

// --------------------------------------------------------- Teacher profile --
class TeacherProfileScreen extends StatelessWidget {
  const TeacherProfileScreen(this.tid, {super.key});
  final String tid;
  @override
  Widget build(BuildContext context) {
    final s = AppStore.of(context);
    final t = s.teacher(tid)!;
    final cls = s.teacherClasses(tid);
    return Scaffold(
      appBar: Header('Teacher Profile', center: true, actions: [
        if (s.role == Role.admin) CircleBtn(Icons.edit_rounded, onTap: () => push(context, TeacherFormScreen(tid: t.id))) else const SizedBox(width: 40),
      ]),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
        Center(child: Av(t.name, size: 92, online: t.online, square: true)),
        const SizedBox(height: 12),
        Text(t.name, textAlign: TextAlign.center, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
        Text(t.position, textAlign: TextAlign.center, style: const TextStyle(color: C.primary2, fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [statusPill(t.status), const SizedBox(width: 6), Pill(t.online ? 'Online' : 'Offline', t.online ? C.green : C.muted)]),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(child: PrimaryButton('Message', icon: Icons.chat_rounded, height: 46, onPressed: () => push(context, ChatScreen(s.openThread(s.myId!, t.id))))),
          const SizedBox(width: 10),
          Expanded(child: PrimaryButton('Call', icon: Icons.call_rounded, outlined: true, height: 46, onPressed: () => snack(context, 'Calling ${t.phone}…', icon: Icons.call_rounded))),
        ]),
        const SizedBox(height: 16),
        AppCard(
          child: Column(children: [
            KV(icon: Icons.apartment_rounded, color: C.primary2, label: 'Department', value: t.dept),
            KV(icon: Icons.menu_book_rounded, color: C.purple, label: 'Subject', value: t.subject),
            KV(icon: Icons.mail_rounded, color: C.teal, label: 'Email', value: t.email),
            KV(icon: Icons.call_rounded, color: C.green, label: 'Phone', value: t.phone),
            KV(icon: Icons.event_rounded, color: C.amber, label: 'Joined', value: fmtDate(t.joined)),
          ]),
        ),
        if (s.role == Role.admin) ...[
          const SizedBox(height: 12),
          PrimaryButton(t.status == 'leave' ? 'Mark as Active' : 'Mark as On Leave', outlined: true, icon: t.status == 'leave' ? Icons.check_circle_rounded : Icons.beach_access_rounded, onPressed: () {
            s.setTeacherStatus(t.id, t.status == 'leave' ? 'active' : 'leave');
            snack(context, '${t.display} is now ${t.status == 'leave' ? 'on leave' : 'active'}');
          }),
        ],
        SectionTitle('Classes (${cls.length})', action: s.role == Role.admin ? 'Add class' : null, onAction: () => push(context, ClassFormScreen(teacherId: t.id))),
        if (cls.isEmpty) const EmptyState(Icons.class_outlined, 'No classes assigned'),
        for (final c in cls)
          Tile(
            leading: IconBox(c.icon, c.color),
            title: c.name,
            subtitle: 'Grade ${c.section} · ${c.room} · ${c.days.map((d) => weekdays[d - 1]).join(', ')}',
            trailing: Text(fmtMin(c.start), style: const TextStyle(fontSize: 12, color: C.muted)),
            onTap: s.role == Role.admin ? () => push(context, ClassFormScreen(cid: c.id)) : null,
          ),
      ]),
    );
  }
}

class TeacherFormScreen extends StatefulWidget {
  const TeacherFormScreen({super.key, this.tid});
  final String? tid;
  @override
  State<TeacherFormScreen> createState() => _TeacherFormScreenState();
}

class _TeacherFormScreenState extends State<TeacherFormScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController(), _email = TextEditingController(), _phone = TextEditingController(), _subject = TextEditingController();
  String _title = 'Mr.', _dept = 'Science';
  Teacher? _t;
  bool _init = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_init) return;
    _init = true;
    _t = widget.tid == null ? null : AppStore.read(context).teacher(widget.tid!);
    final t = _t;
    if (t != null) {
      _name.text = t.name;
      _email.text = t.email;
      _phone.text = t.phone;
      _subject.text = t.subject;
      _title = t.title;
      _dept = t.dept;
    }
  }

  static const _depts = ['Science', 'Mathematics', 'Languages', 'Humanities', 'Technology', 'Arts & Sports'];

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: Header(_t == null ? 'Add Teacher' : 'Edit Teacher'),
        body: Form(
          key: _form,
          child: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 24), children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(width: 100, child: AppDropdown<String>(label: 'Title', value: _title, items: const [('Mr.', 'Mr.'), ('Ms.', 'Ms.'), ('Mrs.', 'Mrs.'), ('Dr.', 'Dr.')], onChanged: (v) => setState(() => _title = v))),
              const SizedBox(width: 10),
              Expanded(child: AppField(label: 'Full Name', controller: _name, hint: 'e.g. Anna Lee', validator: (v) => (v ?? '').trim().length < 2 ? 'Required' : null)),
            ]),
            AppDropdown<String>(label: 'Department', value: _depts.contains(_dept) ? _dept : _depts.first, icon: Icons.apartment_rounded, items: [for (final d in _depts) (d, d)], onChanged: (v) => setState(() => _dept = v)),
            AppField(label: 'Subject', controller: _subject, hint: 'e.g. Physics', icon: Icons.menu_book_rounded, validator: (v) => (v ?? '').trim().isEmpty ? 'Required' : null),
            AppField(label: 'Email', controller: _email, hint: 'name@educonnect.edu', icon: Icons.mail_outline_rounded, keyboard: TextInputType.emailAddress, validator: (v) => RegExp(r'^\S+@\S+\.\S+$').hasMatch(v ?? '') ? null : 'Enter a valid email'),
            AppField(label: 'Phone', controller: _phone, hint: '+1 (555) 000-0000', icon: Icons.call_outlined, keyboard: TextInputType.phone, validator: (v) => (v ?? '').replaceAll(RegExp(r'\D'), '').length < 7 ? 'Enter a valid phone number' : null),
            const SizedBox(height: 6),
            PrimaryButton(_t == null ? 'Add Teacher' : 'Save Changes', icon: _t == null ? Icons.person_add_rounded : Icons.save_rounded, onPressed: () {
              if (!_form.currentState!.validate()) return;
              final s = AppStore.read(context);
              final existing = _t;
              if (existing != null) {
                final subjectChanged = existing.subject != _subject.text.trim();
                existing
                  ..title = _title
                  ..name = _name.text.trim()
                  ..dept = _dept
                  ..subject = _subject.text.trim()
                  ..position = subjectChanged ? _subject.text.trim() : existing.position
                  ..email = _email.text.trim()
                  ..phone = _phone.text.trim();
                s.saveTeacher(existing);
                Navigator.pop(context);
                snack(context, 'Teacher details saved');
                return;
              }
              final t = Teacher(id: 't${DateTime.now().millisecondsSinceEpoch}', name: _name.text.trim(), title: _title, subject: _subject.text.trim(), dept: _dept, position: _subject.text.trim(), phone: _phone.text.trim(), email: _email.text.trim(), joined: DateTime.now());
              s.saveTeacher(t);
              Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => TeacherProfileScreen(t.id)));
              snack(context, '${t.display} added to $_dept');
            }),
          ]),
        ),
      );
}

// ---------------------------------------------------------------- Schedule --
class AdminScheduleScreen extends StatelessWidget {
  const AdminScheduleScreen({super.key});
  @override
  Widget build(BuildContext context) => const TimetableScreen();
}

// -------------------------------------------------------------------- Fees --
class AdminFeesScreen extends StatefulWidget {
  const AdminFeesScreen({super.key});
  @override
  State<AdminFeesScreen> createState() => _AdminFeesScreenState();
}

class _AdminFeesScreenState extends State<AdminFeesScreen> {
  int _seg = 1;
  String _q = '';
  @override
  Widget build(BuildContext context) {
    final s = AppStore.of(context);
    final t = s.feeTotals();
    final want = [null, FeeStatus.due, FeeStatus.overdue, FeeStatus.paid][_seg];
    final list = s.fees.where((f) {
      if (want != null && f.status != want) return false;
      if (_q.isNotEmpty) {
        final st = s.student(f.studentId);
        if (st == null || !'${st.name} ${f.title}'.toLowerCase().contains(_q.toLowerCase())) return false;
      }
      return true;
    }).toList()
      ..sort((a, b) => want == FeeStatus.paid ? b.paidAt!.compareTo(a.paidAt!) : a.due.compareTo(b.due));
    return Scaffold(
      appBar: Header('Fee Management', actions: [CircleBtn(Icons.add_rounded, color: C.primary2, onTap: () => _issue(context))]),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
        AppCard(
          gradient: const LinearGradient(colors: [C.primary, Color(0xFF1452D6)]),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Text('Total collected', style: TextStyle(color: Colors.white70, fontSize: 12)),
              const Spacer(),
              const LiveDot(color: Colors.white),
              const SizedBox(width: 6),
              const Text('Live', style: TextStyle(fontSize: 11, color: Colors.white70)),
            ]),
            const SizedBox(height: 4),
            Text(money(t.paid), style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            Bar(t.paid / (t.paid + t.out), color: Colors.white, height: 6),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: _hs('Outstanding', money(t.out))),
              Expanded(child: _hs('Overdue', '${t.overdue} invoices')),
              Expanded(child: _hs('Rate', '${(t.paid / (t.paid + t.out) * 100).round()}%')),
            ]),
          ]),
        ),
        const SizedBox(height: 14),
        Segmented(options: const ['All', 'Due', 'Overdue', 'Paid'], index: _seg, onChanged: (i) => setState(() => _seg = i)),
        const SizedBox(height: 12),
        TextField(onChanged: (v) => setState(() => _q = v), style: const TextStyle(fontSize: 14), decoration: const InputDecoration(hintText: 'Search student or fee...', prefixIcon: Icon(Icons.search_rounded, size: 20), contentPadding: EdgeInsets.symmetric(vertical: 12))),
        const SizedBox(height: 12),
        if (list.isEmpty) const EmptyState(Icons.task_alt_rounded, 'Nothing here'),
        for (final f in list)
          Tile(
            key: ValueKey(f.id),
            leading: Av(s.student(f.studentId)?.name ?? '?', size: 40),
            title: s.student(f.studentId)?.name ?? 'Unknown',
            subtitle: '${f.title} · ${f.status == FeeStatus.paid ? 'Paid ${agoText(f.paidAt!)}' : dueText(f.due)}',
            subtitleColor: f.status == FeeStatus.overdue ? C.red : null,
            trailing: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [Text(money(f.amount), style: const TextStyle(fontWeight: FontWeight.w800)), const SizedBox(height: 4), feePill(f.status)]),
            onTap: () => showFeeActions(context, f),
          ),
      ]),
    );
  }

  Widget _hs(String l, String v) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(l, style: const TextStyle(color: Colors.white70, fontSize: 11)), Text(v, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13))]);

  void _issue(BuildContext context) {
    final s = AppStore.read(context);
    final title = TextEditingController(), amount = TextEditingController();
    var section = '10-A';
    showAppSheet(
      context,
      (c) => StatefulBuilder(
        builder: (c, set) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Issue New Fee', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 14),
          AppField(label: 'Fee Title', controller: title, hint: 'e.g. Field Trip — Museum'),
          AppField(label: 'Amount (USD)', controller: amount, hint: '50', keyboard: TextInputType.number, icon: Icons.attach_money_rounded),
          AppDropdown<String>(label: 'Class', value: section, items: [('all', 'All students'), for (final x in {for (final st in s.students) st.section}) (x, 'Grade $x')], onChanged: (v) => set(() => section = v)),
          PrimaryButton('Issue & Notify Parents', icon: Icons.send_rounded, onPressed: () {
            final amt = int.tryParse(amount.text.trim());
            if (title.text.trim().isEmpty || amt == null || amt <= 0) {
              snack(c, 'Enter a title and a valid amount', icon: Icons.error_outline_rounded, color: C.red);
              return;
            }
            final ids = s.students.where((x) => section == 'all' || x.section == section).map((x) => x.id).toList();
            s.issueFee(ids, title.text.trim(), amt, DateTime.now().add(const Duration(days: 14)));
            Navigator.pop(c);
            snack(context, 'Fee issued to ${ids.length} students');
          }),
        ]),
      ),
    );
  }
}

// ------------------------------------------------------------ Announcement --
class ComposeAnnouncementScreen extends StatefulWidget {
  const ComposeAnnouncementScreen({super.key});
  @override
  State<ComposeAnnouncementScreen> createState() => _ComposeAnnouncementScreenState();
}

class _ComposeAnnouncementScreenState extends State<ComposeAnnouncementScreen> {
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController(), _body = TextEditingController();
  late String _aud = AppStore.read(context).role == Role.admin ? 'all' : 'student';
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const Header('New Announcement'),
        body: Form(
          key: _form,
          child: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 24), children: [
            const FieldLabel('Audience'),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final (k, l, i) in [
                if (AppStore.read(context).role == Role.admin) ('all', 'Everyone', Icons.public_rounded),
                if (AppStore.read(context).role == Role.admin) ('teacher', 'Teachers', Icons.co_present_rounded),
                ('student', 'Students', Icons.school_rounded),
                ('parent', 'Parents', Icons.family_restroom_rounded),
              ])
                ChoiceChip(
                  selected: _aud == k,
                  onSelected: (_) => setState(() => _aud = k),
                  avatar: Icon(i, size: 16, color: _aud == k ? Colors.white : C.muted),
                  label: Text(l),
                  showCheckmark: false,
                  selectedColor: C.primary,
                  backgroundColor: C.surface,
                  side: BorderSide(color: _aud == k ? C.primary : C.border),
                  labelStyle: TextStyle(color: _aud == k ? Colors.white : C.muted, fontWeight: FontWeight.w600, fontSize: 12),
                ),
            ]),
            const SizedBox(height: 18),
            AppField(label: 'Title', controller: _title, hint: 'e.g. School closed on Friday', validator: (v) => (v ?? '').trim().isEmpty ? 'Required' : null),
            AppField(label: 'Message', controller: _body, hint: 'Write your announcement...', maxLines: 6, validator: (v) => (v ?? '').trim().length < 5 ? 'Write a short message' : null),
            AppCard(
              child: const Row(children: [
                Icon(Icons.bolt_rounded, color: C.amber),
                SizedBox(width: 10),
                Expanded(child: Text('Recipients get a real-time push notification as soon as you post.', style: TextStyle(fontSize: 12, color: C.muted))),
              ]),
            ),
            const SizedBox(height: 18),
            PrimaryButton('Post Announcement', icon: Icons.campaign_rounded, onPressed: () {
              if (!_form.currentState!.validate()) return;
              AppStore.read(context).postAnnouncement(_title.text.trim(), _body.text.trim(), _aud);
              Navigator.pop(context);
              snack(context, 'Announcement sent');
            }),
          ]),
        ),
      );
}

// ----------------------------------------------------------------- Reports --
class ReportsScreen extends StatelessWidget {
  const ReportsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final s = AppStore.of(context);
    final trend = s.attendanceTrend(7);
    final secs = {for (final x in s.students) x.section}.toList()..sort();
    final low = s.students.map((x) => (x, s.attendanceOf(x.id).pct)).toList()..sort((a, b) => a.$2.compareTo(b.$2));
    final top = [...s.students]..sort((a, b) => s.gpa(b.id).compareTo(s.gpa(a.id)));
    final ft = s.feeTotals();
    return Scaffold(
      appBar: const Header('Reports & Analytics'),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Expanded(child: Text('Attendance — last 7 days', style: TextStyle(fontWeight: FontWeight.w700))),
              Text('${s.attendanceAvg()}% avg', style: const TextStyle(fontSize: 12, color: C.green, fontWeight: FontWeight.w700)),
            ]),
            const SizedBox(height: 12),
            MiniBarChart(values: [for (final t in trend) t.$2], labels: [for (final t in trend) weekdays[t.$1.weekday - 1]], height: 140),
          ]),
        ),
        const SectionTitle('Attendance by class'),
        AppCard(
          child: Column(children: [
            for (final sec in secs)
              () {
                final st = s.students.where((x) => x.section == sec).toList();
                final pct = st.isEmpty ? 0.0 : st.map((x) => s.attendanceOf(x.id).pct).reduce((a, b) => a + b) / st.length;
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(children: [
                    SizedBox(width: 70, child: Text('Grade $sec', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600))),
                    Expanded(child: Bar(pct / 100, color: pct > 90 ? C.green : C.amber)),
                    const SizedBox(width: 10),
                    Text('${pct.toStringAsFixed(1)}%', style: const TextStyle(fontSize: 12, color: C.muted)),
                  ]),
                );
              }(),
          ]),
        ),
        const SectionTitle('Fees'),
        Row(children: [
          Expanded(child: StatCard(icon: Icons.savings_rounded, color: C.green, label: 'Collected', value: money(ft.paid))),
          const SizedBox(width: 10),
          Expanded(child: StatCard(icon: Icons.hourglass_bottom_rounded, color: C.amber, label: 'Outstanding', value: money(ft.out))),
        ]),
        const SectionTitle('Top performers'),
        for (final (i, x) in top.take(3).indexed)
          Tile(
            leading: Stack(clipBehavior: Clip.none, children: [Av(x.name, size: 40), Positioned(right: -4, bottom: -4, child: CircleAvatar(radius: 10, backgroundColor: [const Color(0xFFFFC53D), const Color(0xFFC0C8D6), const Color(0xFFCD7F32)][i], child: Text('${i + 1}', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Colors.black))))]),
            title: x.name,
            subtitle: 'Grade ${x.section}',
            trailing: Text('GPA ${s.gpa(x.id).toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.w800, color: C.green)),
            onTap: () => push(context, StudentProfileScreen(x.id)),
          ),
        const SectionTitle('Needs attention (low attendance)'),
        for (final (x, pct) in low.take(3))
          Tile(
            leading: Av(x.name, size: 40),
            title: x.name,
            subtitle: 'Grade ${x.section} · ${s.attendanceOf(x.id).a} absences',
            trailing: Text('$pct%', style: TextStyle(fontWeight: FontWeight.w800, color: pct < 85 ? C.red : C.amber)),
            onTap: () => push(context, StudentProfileScreen(x.id)),
          ),
      ]),
    );
  }
}


// --------------------------------------------------------------- Class form --
class ClassFormScreen extends StatefulWidget {
  const ClassFormScreen({super.key, this.cid, this.teacherId, this.section});
  final String? cid, teacherId, section;
  @override
  State<ClassFormScreen> createState() => _ClassFormScreenState();
}

class _ClassFormScreenState extends State<ClassFormScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController(), _room = TextEditingController();
  late String _subject, _teacher, _section;
  int _start = 9 * 60, _end = 10 * 60;
  final _days = <int>{1, 3, 5};
  SchoolClass? _c;
  bool _init = false;

  static const _subjects = ['Mathematics', 'Biology', 'English', 'History', 'Chemistry', 'Physics', 'Computer Science', 'Homeroom', 'Arts', 'Physical Education'];
  static const _palette = {
    'Mathematics': (Icons.calculate_rounded, C.primary2),
    'Biology': (Icons.biotech_rounded, C.green),
    'English': (Icons.menu_book_rounded, C.purple),
    'History': (Icons.public_rounded, C.amber),
    'Chemistry': (Icons.science_rounded, C.red),
    'Physics': (Icons.bolt_rounded, C.teal),
    'Computer Science': (Icons.terminal_rounded, C.primary2),
    'Homeroom': (Icons.groups_rounded, C.amber),
    'Arts': (Icons.palette_rounded, C.purple),
    'Physical Education': (Icons.sports_soccer_rounded, C.green),
  };

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_init) return;
    _init = true;
    final s = AppStore.read(context);
    _c = widget.cid == null ? null : s.cls(widget.cid!);
    final c = _c;
    if (c != null) {
      _name.text = c.name;
      _room.text = c.room;
      _subject = _subjects.contains(c.subject) ? c.subject : _subjects.first;
      _teacher = c.teacherId;
      _section = c.section;
      _start = c.start;
      _end = c.end;
      _days
        ..clear()
        ..addAll(c.days);
    } else {
      _teacher = widget.teacherId ?? s.teachers.first.id;
      final t = s.teacher(_teacher)!;
      _subject = _subjects.contains(t.subject) ? t.subject : _subjects.first;
      _section = widget.section ?? '10-A';
    }
  }

  Future<void> _pickTime(bool start) async {
    final cur = start ? _start : _end;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: cur ~/ 60, minute: cur % 60));
    if (t == null) return;
    setState(() {
      final m = t.hour * 60 + t.minute;
      if (start) {
        final len = _end - _start;
        _start = m;
        _end = m + (len > 0 ? len : 60);
      } else {
        _end = m;
      }
    });
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    if (_days.isEmpty) return snack(context, 'Pick at least one day', icon: Icons.error_outline_rounded, color: C.red);
    if (_end <= _start) return snack(context, 'End time must be after start time', icon: Icons.error_outline_rounded, color: C.red);
    final s = AppStore.read(context);
    final look = _palette[_subject]!;
    final draft = SchoolClass(
      id: _c?.id ?? s.newClassId(),
      name: _name.text.trim(),
      subject: _subject,
      teacherId: _teacher,
      section: _section,
      room: _room.text.trim(),
      start: _start,
      end: _end,
      days: (_days.toList()..sort()),
      icon: look.$1,
      color: look.$2,
    );
    final clash = s.clash(draft);
    if (clash != null) {
      final why = clash.room == draft.room ? 'room ${draft.room}' : (clash.teacherId == draft.teacherId ? s.teacher(draft.teacherId)!.display : 'Grade ${draft.section}');
      snack(context, 'Time clash with ${clash.name} (${fmtMin(clash.start)}) — $why is busy', icon: Icons.warning_amber_rounded, color: C.amber);
      return;
    }
    final c = _c;
    if (c != null) {
      c
        ..name = draft.name
        ..subject = draft.subject
        ..teacherId = draft.teacherId
        ..section = draft.section
        ..room = draft.room
        ..start = draft.start
        ..end = draft.end
        ..days = draft.days
        ..icon = draft.icon
        ..color = draft.color;
      s.saveClass(c);
    } else {
      s.saveClass(draft);
    }
    Navigator.pop(context);
    snack(context, c == null ? 'Class added · teacher & students notified' : 'Timetable updated');
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStore.of(context);
    return Scaffold(
      appBar: Header(_c == null ? 'Add Class' : 'Edit Class', actions: [
        if (_c != null)
          CircleBtn(Icons.delete_outline_rounded, color: C.red, onTap: () async {
            if (await confirmSheet(context, 'Delete ${_c!.name}?', 'This removes the class from the timetable along with its assignments and attendance records.', 'Delete', danger: true)) {
              s.deleteClass(_c!.id);
              if (context.mounted) {
                Navigator.pop(context);
                snack(context, 'Class deleted', icon: Icons.delete_rounded, color: C.red);
              }
            }
          }),
      ]),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 24), children: [
          AppDropdown<String>(
            label: 'Subject',
            value: _subject,
            icon: _palette[_subject]!.$1,
            items: [for (final x in _subjects) (x, x)],
            onChanged: (v) => setState(() {
              _subject = v;
              if (_name.text.isEmpty) _name.text = v;
            }),
          ),
          AppField(label: 'Class Name', controller: _name, hint: 'e.g. Mathematics 101', validator: (v) => (v ?? '').trim().isEmpty ? 'Required' : null),
          AppDropdown<String>(label: 'Teacher', value: _teacher, icon: Icons.person_rounded, items: [for (final t in s.teachers) (t.id, '${t.display} · ${t.subject}')], onChanged: (v) => setState(() => _teacher = v)),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: AppDropdown<String>(label: 'Grade', value: _section, items: [for (final x in AppStore.sections) (x, x)], onChanged: (v) => setState(() => _section = v))),
            const SizedBox(width: 10),
            Expanded(child: AppField(label: 'Room', controller: _room, hint: 'Room 204', validator: (v) => (v ?? '').trim().isEmpty ? 'Required' : null)),
          ]),
          const FieldLabel('Days'),
          Row(children: [
            for (var d = 1; d <= 5; d++)
              Expanded(
                child: GestureDetector(
                  onTap: () => setState(() => _days.contains(d) ? _days.remove(d) : _days.add(d)),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: _days.contains(d) ? C.primary : C.surface, borderRadius: BorderRadius.circular(12), border: Border.all(color: _days.contains(d) ? C.primary : C.border)),
                    child: Text(weekdays[d - 1], style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: _days.contains(d) ? Colors.white : C.muted)),
                  ),
                ),
              ),
          ]),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(child: AppField(label: 'Start', readOnly: true, controller: TextEditingController(text: fmtMin(_start)), suffix: const Icon(Icons.schedule_rounded, size: 18), onTap: () => _pickTime(true))),
            const SizedBox(width: 10),
            Expanded(child: AppField(label: 'End', readOnly: true, controller: TextEditingController(text: fmtMin(_end)), suffix: const Icon(Icons.schedule_rounded, size: 18), onTap: () => _pickTime(false))),
          ]),
          AppCard(
            child: const Row(children: [
              Icon(Icons.verified_user_rounded, color: C.green),
              SizedBox(width: 10),
              Expanded(child: Text('Clashes with the same room, teacher or grade are checked before saving.', style: TextStyle(fontSize: 12, color: C.muted))),
            ]),
          ),
          const SizedBox(height: 18),
          PrimaryButton(_c == null ? 'Add to Timetable' : 'Save Changes', icon: Icons.save_rounded, onPressed: _save),
        ]),
      ),
    );
  }
}
