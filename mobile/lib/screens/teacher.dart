import 'package:flutter/material.dart';

import '../app/shell.dart';
import '../data/models.dart';
import '../data/store.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'admin.dart';
import 'common.dart';
import 'leave.dart';

// -------------------------------------------------------------------- Home --
class TeacherHome extends StatelessWidget {
  const TeacherHome({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppStore.of(context);
    final t = s.teacher('t1')!;
    final today = s.classesOn(schoolDay, (c) => c.teacherId == t.id);
    final toGrade = s.teacherAssignments(t.id).fold<int>(0, (n, a) => n + a.submissions.values.where((x) => x.grade == null).length);
    final now = DateTime.now();
    final nextIdx = isWeekend ? 0 : today.indexWhere((c) => c.end > nowMin);
    final marked = s.attendance[s.todayKey] ?? {};
    final mySecs = s.teacherClasses(t.id).map((c) => c.section).toSet();
    final leaves = s.pendingLeaves.where((l) => mySecs.contains(s.student(l.studentId)?.section)).length;
    return Scaffold(
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 10, 16, 24), children: [
          Row(children: [
            Av(t.name, size: 44, online: true),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(greeting(), style: const TextStyle(fontSize: 12, color: C.muted)),
                Text(t.display, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              ]),
            ),
            CircleBtn(Icons.notifications_none_rounded, badge: s.unreadNotifs, onTap: () => push(context, const NotificationsScreen())),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            const Icon(Icons.calendar_today_rounded, size: 14, color: C.muted),
            const SizedBox(width: 6),
            Text('${weekdays[now.weekday - 1]}, ${fmtDate(now, short: true)}', style: const TextStyle(fontSize: 12, color: C.muted)),
          ]),
          const SectionTitle('Quick Actions', top: 18),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.55,
            children: [
              _qa(context, Icons.fact_check_rounded, C.primary2, 'Attendance', 'Mark for today', () => push(context, const AttendanceScreen())),
              _qa(context, Icons.add_task_rounded, C.purple, 'Assignment', 'Create new', () => push(context, const AssignmentFormScreen())),
              _qa(context, Icons.menu_book_rounded, C.amber, 'Gradebook', 'Review scores', () => push(context, const GradebookScreen())),
              _qa(context, Icons.event_note_rounded, C.green, 'Schedule', 'View full week', () => RoleShell.of(context)?.select('schedule')),
            ],
          ),
          const SizedBox(height: 14),
          AppCard(
            gradient: const LinearGradient(colors: [C.primary, Color(0xFF1452D6)]),
            onTap: () => push(context, const AssignmentsScreen()),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('PENDING TASKS', style: TextStyle(fontSize: 11, letterSpacing: .8, color: Colors.white70, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  AnimatedSwitcher(duration: const Duration(milliseconds: 300), child: Text('$toGrade Submissions', key: ValueKey(toGrade), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800))),
                  const Text('Need grading across your classes', style: TextStyle(fontSize: 12, color: Colors.white70)),
                ]),
              ),
              Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(12)), child: const Icon(Icons.assignment_rounded)),
            ]),
          ),
          if (leaves > 0) ...[
            const SizedBox(height: 10),
            AppCard(
              borderColor: C.amber.withValues(alpha: .5),
              onTap: () => push(context, const LeaveRequestsScreen()),
              child: Row(children: [
                const IconBox(Icons.event_busy_rounded, C.amber),
                const SizedBox(width: 12),
                Expanded(child: Text('$leaves leave request${leaves > 1 ? 's' : ''} waiting for approval', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13))),
                const Icon(Icons.chevron_right_rounded, color: C.dim),
              ]),
            ),
          ],
          SectionTitle(isWeekend ? 'Monday\'s Classes' : 'My Classes Today', action: 'See All', onAction: () => RoleShell.of(context)?.select('schedule')),
          if (today.isEmpty) const EmptyState(Icons.free_breakfast_rounded, 'No classes today'),
          for (final (i, c) in today.indexed)
            ClassCard(
              c,
              badge: !isWeekend && c.start <= nowMin && c.end > nowMin
                  ? ('IN PROGRESS', C.green)
                  : i == nextIdx
                      ? ('NEXT CLASS', C.primary2)
                      : (c.end <= nowMin && !isWeekend ? ('DONE', C.dim) : null),
              trailing: marked[c.id] != null ? const Icon(Icons.task_alt_rounded, color: C.green, size: 20) : null,
              onTap: () => _classSheet(context, c),
            ),
          SectionTitle('Announcements', action: 'View All', onAction: () => push(context, const AnnouncementsScreen())),
          for (final a in s.announcementsFor(Role.teacher).take(2))
            Tile(leading: const IconBox(Icons.campaign_rounded, C.purple), title: a.title, subtitle: a.body, trailing: Text(timeAgo(a.at), style: const TextStyle(fontSize: 11, color: C.dim)), onTap: () => push(context, const AnnouncementsScreen())),
        ]),
      ),
    );
  }

  Widget _qa(BuildContext context, IconData i, Color c, String t, String sub, VoidCallback onTap) => AppCard(
        onTap: onTap,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          IconBox(i, c, size: 34, radius: 10),
          const Spacer(),
          Text(t, style: const TextStyle(fontWeight: FontWeight.w700)),
          Text(sub, style: const TextStyle(fontSize: 12, color: C.muted)),
        ]),
      );

  void _classSheet(BuildContext context, SchoolClass c) {
    final s = AppStore.read(context);
    showAppSheet(
      context,
      (sc) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          IconBox(c.icon, c.color, size: 48, radius: 14),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(c.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)), Text('Grade ${c.section} · ${c.room} · ${fmtMin(c.start)}–${fmtMin(c.end)}', style: const TextStyle(fontSize: 12, color: C.muted))])),
        ]),
        const SizedBox(height: 16),
        Tile(leading: const IconBox(Icons.fact_check_rounded, C.primary2), title: 'Take Attendance', subtitle: '${s.classStudents(c.id).length} students', trailing: const Icon(Icons.chevron_right_rounded, color: C.dim), onTap: () {
          Navigator.pop(sc);
          push(context, AttendanceScreen(cid: c.id));
        }),
        Tile(leading: const IconBox(Icons.add_task_rounded, C.purple), title: 'Create Assignment', trailing: const Icon(Icons.chevron_right_rounded, color: C.dim), onTap: () {
          Navigator.pop(sc);
          push(context, AssignmentFormScreen(cid: c.id));
        }),
        if (AppStore.subjects.contains(c.subject))
          Tile(leading: const IconBox(Icons.menu_book_rounded, C.amber), title: 'Open Gradebook', trailing: const Icon(Icons.chevron_right_rounded, color: C.dim), onTap: () {
            Navigator.pop(sc);
            push(context, GradebookScreen(cid: c.id));
          }),
        Tile(leading: const IconBox(Icons.group_rounded, C.green), title: 'Class Roster', trailing: const Icon(Icons.chevron_right_rounded, color: C.dim), onTap: () {
          Navigator.pop(sc);
          push(context, Scaffold(appBar: Header('Grade ${c.section} Roster'), body: StudentDirectory(sections: {c.section}, canEdit: false)));
        }),
      ]),
    );
  }
}

class ClassCard extends StatelessWidget {
  const ClassCard(this.c, {super.key, this.badge, this.onTap, this.trailing, this.showTeacher = false});
  final SchoolClass c;
  final (String, Color)? badge;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool showTeacher;
  @override
  Widget build(BuildContext context) {
    final s = AppStore.of(context);
    final highlight = badge != null && badge!.$2 != C.dim;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.transparent,
        child: Ink(
          decoration: BoxDecoration(color: C.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: C.border)),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            child: Container(
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border(left: BorderSide(color: highlight ? badge!.$2 : C.border, width: 3))),
              padding: const EdgeInsets.all(12),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      if (badge != null) ...[Pill(badge!.$1, badge!.$2), const SizedBox(width: 8)],
                      Text('${fmtMin(c.start)} - ${fmtMin(c.end)}', style: const TextStyle(fontSize: 11, color: C.muted)),
                    ]),
                    const SizedBox(height: 6),
                    Text(c.name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 3),
                    Row(children: [
                      const Icon(Icons.location_on_outlined, size: 13, color: C.muted),
                      const SizedBox(width: 3),
                      Flexible(child: Text(showTeacher ? '${c.room} • ${s.teacher(c.teacherId)?.display}' : '${c.room} • Grade ${c.section}', overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: C.muted))),
                    ]),
                  ]),
                ),
                ?trailing,
                const SizedBox(width: 8),
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [c.color.withValues(alpha: .35), c.color.withValues(alpha: .12)])),
                  child: Icon(c.icon, color: c.color, size: 28),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

// -------------------------------------------------------------- Attendance --
class AttendanceScreen extends StatefulWidget {
  const AttendanceScreen({super.key, this.cid});
  final String? cid;
  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen> {
  String? _cid;
  Map<String, Att> _rec = {};
  bool _saving = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_cid != null) return;
    final s = AppStore.read(context);
    final mine = s.teacherClasses('t1');
    final today = s.classesOn(schoolDay, (c) => c.teacherId == 't1');
    _cid = widget.cid ?? (today.where((c) => c.end > nowMin).firstOrNull ?? today.firstOrNull ?? mine.first).id;
    _load();
  }

  void _load() {
    final s = AppStore.read(context);
    final existing = s.attendance[s.todayKey]?[_cid];
    _rec = {for (final st in s.classStudents(_cid!)) st.id: existing?[st.id] ?? (s.onApprovedLeave(st.id, DateTime.now()) ? Att.absent : Att.present)};
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStore.of(context);
    final c = s.cls(_cid!);
    final studs = s.classStudents(c.id);
    final saved = s.attendance[s.todayKey]?[c.id] != null;
    final p = _rec.values.where((v) => v == Att.present).length, a = _rec.values.where((v) => v == Att.absent).length, l = _rec.values.where((v) => v == Att.late).length;
    return Scaffold(
      appBar: Header('Mark Attendance', subtitle: '${weekdays[DateTime.now().weekday - 1]}, ${fmtDate(DateTime.now())}'),
      body: Column(children: [
        ChipsBar(
          options: [for (final x in s.teacherClasses('t1')) x.name],
          selected: c.name,
          onSelect: (n) => setState(() {
            _cid = s.teacherClasses('t1').firstWhere((x) => x.name == n).id;
            _load();
          }),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: AppCard(
            child: Row(children: [
              _count('Present', p, C.green),
              _count('Absent', a, C.red),
              _count('Late', l, C.amber),
              Expanded(
                child: Column(children: [
                  Ring(studs.isEmpty ? 0 : (p + l) / studs.length, size: 48, color: C.green),
                ]),
              ),
            ]),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Row(children: [
            Text('Grade ${c.section} · ${studs.length} students', style: const TextStyle(fontSize: 12, color: C.muted)),
            const Spacer(),
            if (saved) const Pill('Saved', C.green),
            TextButton.icon(onPressed: () => setState(() => _rec.updateAll((_, _) => Att.present)), icon: const Icon(Icons.done_all_rounded, size: 18), label: const Text('All present', style: TextStyle(fontSize: 12))),
          ]),
        ),
        Expanded(
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), children: [
            for (final st in studs)
              AppCard(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                borderColor: _rec[st.id] == Att.absent ? C.red.withValues(alpha: .5) : null,
                child: Row(children: [
                  Av(st.name, size: 38),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(st.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                      s.onApprovedLeave(st.id, DateTime.now())
                          ? const Text('Approved leave today', style: TextStyle(fontSize: 11, color: C.amber, fontWeight: FontWeight.w600))
                          : Text('${s.attendanceOf(st.id).pct}% overall', style: const TextStyle(fontSize: 11, color: C.muted)),
                    ]),
                  ),
                  for (final v in Att.values)
                    Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: GestureDetector(
                        onTap: () => setState(() => _rec[st.id] = v),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 150),
                          width: 36,
                          height: 36,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: _rec[st.id] == v ? attColor(v) : C.surface2,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: _rec[st.id] == v ? attColor(v) : C.border),
                          ),
                          child: Text(v.short, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: _rec[st.id] == v ? (v == Att.absent ? Colors.white : Colors.black87) : C.dim)),
                        ),
                      ),
                    ),
                ]),
              ),
          ]),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          decoration: const BoxDecoration(border: Border(top: BorderSide(color: C.border))),
          child: PrimaryButton(saved ? 'Update Attendance' : 'Submit Attendance', icon: Icons.cloud_upload_rounded, loading: _saving, onPressed: () async {
            setState(() => _saving = true);
            await Future.delayed(const Duration(milliseconds: 600));
            if (!context.mounted) return;
            s.saveAttendance(c.id, _rec);
            setState(() => _saving = false);
            snack(context, a > 0 ? 'Saved · $a parent${a > 1 ? 's' : ''} notified instantly' : 'Attendance saved for ${c.name}');
          }),
        ),
      ]),
    );
  }

  Widget _count(String l, int n, Color c) => Expanded(
        child: Column(children: [
          Text('$n', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: c)),
          Text(l, style: const TextStyle(fontSize: 11, color: C.muted)),
        ]),
      );
}

// ---------------------------------------------------------------- Students --
class TeacherStudentsScreen extends StatelessWidget {
  const TeacherStudentsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final s = AppStore.of(context);
    final secs = s.teacherClasses('t1').map((c) => c.section).toSet();
    return Scaffold(
      appBar: Header('My Students', actions: [CircleBtn(Icons.fact_check_rounded, color: C.primary2, onTap: () => push(context, const AttendanceScreen()))]),
      body: StudentDirectory(sections: secs, canEdit: false),
    );
  }
}

// ------------------------------------------------------------- Assignments --
class AssignmentsScreen extends StatefulWidget {
  const AssignmentsScreen({super.key});
  @override
  State<AssignmentsScreen> createState() => _AssignmentsScreenState();
}

class _AssignmentsScreenState extends State<AssignmentsScreen> {
  int _seg = 0;
  @override
  Widget build(BuildContext context) {
    final s = AppStore.of(context);
    var list = s.teacherAssignments('t1');
    if (_seg == 1) list = list.where((a) => a.submissions.values.any((x) => x.grade == null)).toList();
    if (_seg == 2) list = list.where((a) => a.due.isBefore(DateTime.now())).toList();
    return Scaffold(
      appBar: const Header('Assignments'),
      floatingActionButton: FloatingActionButton.extended(heroTag: null, 
        backgroundColor: C.primary,
        foregroundColor: Colors.white,
        onPressed: () => push(context, const AssignmentFormScreen()),
        icon: const Icon(Icons.add_rounded),
        label: const Text('New', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 90), children: [
        Segmented(options: const ['All', 'To grade', 'Past due'], index: _seg, onChanged: (i) => setState(() => _seg = i)),
        const SizedBox(height: 14),
        if (list.isEmpty) const EmptyState(Icons.assignment_outlined, 'No assignments'),
        for (final a in list) AssignmentCard(a, onTap: () => push(context, AssignmentDetailScreen(a.id))),
      ]),
    );
  }
}

class AssignmentCard extends StatelessWidget {
  const AssignmentCard(this.a, {super.key, this.onTap});
  final Assignment a;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final s = AppStore.of(context);
    final c = s.cls(a.classId);
    final total = s.classStudents(c.id).length;
    final sub = a.submissions.length;
    final ungraded = a.submissions.values.where((x) => x.grade == null).length;
    final overdue = a.due.isBefore(DateTime.now());
    return AppCard(
      margin: const EdgeInsets.only(bottom: 10),
      onTap: onTap,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          IconBox(c.icon, c.color, size: 34, radius: 10),
          const SizedBox(width: 10),
          Expanded(child: Text('${c.name} · ${c.section}', style: const TextStyle(fontSize: 12, color: C.muted))),
          if (ungraded > 0) Pill('$ungraded to grade', C.amber) else if (overdue) const Pill('Closed', C.dim),
        ]),
        const SizedBox(height: 10),
        Text(a.title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
        const SizedBox(height: 4),
        Text(dueText(a.due), style: TextStyle(fontSize: 12, color: overdue ? C.red : C.muted)),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: Bar(total == 0 ? 0 : sub / total, color: C.green, height: 6)),
          const SizedBox(width: 10),
          Text('$sub/$total submitted', style: const TextStyle(fontSize: 11, color: C.muted)),
        ]),
      ]),
    );
  }
}

class AssignmentFormScreen extends StatefulWidget {
  const AssignmentFormScreen({super.key, this.cid});
  final String? cid;
  @override
  State<AssignmentFormScreen> createState() => _AssignmentFormScreenState();
}

class _AssignmentFormScreenState extends State<AssignmentFormScreen> {
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController(), _desc = TextEditingController(), _pts = TextEditingController(text: '20');
  late String _cid = widget.cid ?? 'c1';
  DateTime _due = DateTime.now().add(const Duration(days: 3));

  @override
  Widget build(BuildContext context) {
    final s = AppStore.of(context);
    return Scaffold(
      appBar: const Header('New Assignment'),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 24), children: [
          AppDropdown<String>(label: 'Class', value: _cid, icon: Icons.class_rounded, items: [for (final c in s.teacherClasses('t1')) (c.id, '${c.name} · Grade ${c.section}')], onChanged: (v) => setState(() => _cid = v)),
          AppField(label: 'Title', controller: _title, hint: 'e.g. Chapter 5 Exercises', validator: (v) => (v ?? '').trim().isEmpty ? 'Required' : null),
          AppField(label: 'Instructions', controller: _desc, hint: 'Describe the task...', maxLines: 5, validator: (v) => (v ?? '').trim().isEmpty ? 'Required' : null),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: AppField(
                label: 'Due Date',
                readOnly: true,
                controller: TextEditingController(text: fmtDate(_due)),
                suffix: const Icon(Icons.calendar_today_rounded, size: 18),
                onTap: () async {
                  final d = await showDatePicker(context: context, initialDate: _due, firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 180)));
                  if (d != null) setState(() => _due = DateTime(d.year, d.month, d.day, 23, 59));
                },
              ),
            ),
            const SizedBox(width: 10),
            SizedBox(width: 110, child: AppField(label: 'Points', controller: _pts, keyboard: TextInputType.number, validator: (v) => (int.tryParse(v ?? '') ?? 0) <= 0 ? 'Invalid' : null)),
          ]),
          AppCard(
            onTap: () => snack(context, 'File attachments are UI only in this demo', icon: Icons.attach_file_rounded, color: C.primary2),
            child: const Row(children: [
              Icon(Icons.attach_file_rounded, color: C.primary2),
              SizedBox(width: 10),
              Expanded(child: Text('Attach files (PDF, images)', style: TextStyle(color: C.muted))),
              Icon(Icons.add_rounded, color: C.muted),
            ]),
          ),
          const SizedBox(height: 18),
          PrimaryButton('Post to Class', icon: Icons.send_rounded, onPressed: () {
            if (!_form.currentState!.validate()) return;
            s.createAssignment(Assignment(id: s.newAssignmentId(), classId: _cid, title: _title.text.trim(), desc: _desc.text.trim(), due: _due, points: int.parse(_pts.text), created: DateTime.now()));
            Navigator.pop(context);
            snack(context, 'Assignment posted · students notified');
          }),
        ]),
      ),
    );
  }
}

class AssignmentDetailScreen extends StatelessWidget {
  const AssignmentDetailScreen(this.aid, {super.key});
  final String aid;
  @override
  Widget build(BuildContext context) {
    final s = AppStore.of(context);
    final a = s.assignments.where((x) => x.id == aid).firstOrNull;
    if (a == null) return const Scaffold(body: EmptyState(Icons.assignment_late_rounded, 'Assignment not found'));
    final c = s.cls(a.classId);
    final studs = s.classStudents(c.id)
      ..sort((x, y) {
        int rank(Student st) => a.submissions[st.id] == null ? 2 : (a.submissions[st.id]!.grade == null ? 0 : 1);
        return rank(x).compareTo(rank(y));
      });
    final graded = a.submissions.values.where((x) => x.grade != null).toList();
    final avg = graded.isEmpty ? null : graded.map((x) => x.grade!).reduce((p, q) => p + q) / graded.length;
    return Scaffold(
      appBar: Header(a.title, subtitle: '${c.name} · Grade ${c.section}'),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(a.desc, style: const TextStyle(color: C.muted, height: 1.4)),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 6, children: [
              Pill(dueText(a.due), a.due.isBefore(DateTime.now()) ? C.red : C.primary2),
              Pill('${a.points} pts', C.purple),
              Pill('Posted ${agoText(a.created)}', C.muted),
            ]),
          ]),
        ),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: StatCard(icon: Icons.inbox_rounded, color: C.primary2, label: 'Submitted', value: '${a.submissions.length}/${studs.length}')),
          const SizedBox(width: 10),
          Expanded(child: StatCard(icon: Icons.grading_rounded, color: C.green, label: 'Average', value: avg == null ? '—' : '${avg.toStringAsFixed(1)}/${a.points}')),
        ]),
        const SectionTitle('Students'),
        for (final st in studs)
          () {
            final sub = a.submissions[st.id];
            return Tile(
              leading: Av(st.name, size: 40),
              title: st.name,
              subtitle: sub == null ? 'Not submitted' : 'Submitted ${agoText(sub.at)} · "${sub.text}"',
              subtitleColor: sub == null ? C.dim : null,
              highlight: sub != null && sub.grade == null,
              trailing: sub == null
                  ? const Pill('Missing', C.red)
                  : sub.grade == null
                      ? const Pill('Grade', C.amber)
                      : Text('${sub.grade}/${a.points}', style: const TextStyle(fontWeight: FontWeight.w800, color: C.green)),
              onTap: sub == null ? () => _missing(context, a, st) : () => _grade(context, a, st),
            );
          }(),
      ]),
    );
  }

  void _missing(BuildContext context, Assignment a, Student st) {
    final s = AppStore.read(context);
    showAppSheet(
      context,
      (c) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [Av(st.name, size: 40), const SizedBox(width: 10), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(st.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)), Text('Has not submitted · ${dueText(a.due)}', style: const TextStyle(fontSize: 12, color: C.red))]))]),
        const SizedBox(height: 14),
        Tile(leading: const IconBox(Icons.chat_rounded, C.primary2), title: 'Message parent', subtitle: s.parent(st.guardianId)?.name, trailing: const Icon(Icons.chevron_right_rounded, color: C.dim), onTap: () {
          Navigator.pop(c);
          push(context, ChatScreen(s.openThread(s.myId!, st.guardianId)));
        }),
        if (st.id == 's1')
          Tile(leading: const IconBox(Icons.forum_rounded, C.purple), title: 'Message student', trailing: const Icon(Icons.chevron_right_rounded, color: C.dim), onTap: () {
            Navigator.pop(c);
            push(context, ChatScreen(s.openThread(s.myId!, st.id)));
          }),
        Tile(leading: const IconBox(Icons.person_rounded, C.teal), title: 'View student profile', trailing: const Icon(Icons.chevron_right_rounded, color: C.dim), onTap: () {
          Navigator.pop(c);
          push(context, StudentProfileScreen(st.id, canEdit: false));
        }),
      ]),
    );
  }

  void _grade(BuildContext context, Assignment a, Student st) {
    final s = AppStore.read(context);
    final sub = a.submissions[st.id]!;
    var g = (sub.grade ?? (a.points * .85).round()).toDouble();
    final fb = TextEditingController(text: sub.feedback ?? '');
    showAppSheet(
      context,
      (c) => StatefulBuilder(
        builder: (c, set) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [Av(st.name, size: 40), const SizedBox(width: 10), Expanded(child: Text(st.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)))]),
          const SizedBox(height: 12),
          AppCard(child: Text('"${sub.text}"', style: const TextStyle(color: C.muted, fontStyle: FontStyle.italic))),
          const SizedBox(height: 16),
          Row(children: [
            const Text('Score', style: TextStyle(fontWeight: FontWeight.w700)),
            const Spacer(),
            Text('${g.round()} / ${a.points}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: C.primary2)),
          ]),
          Slider(value: g, min: 0, max: a.points.toDouble(), divisions: a.points, onChanged: (v) => set(() => g = v)),
          AppField(label: 'Feedback (optional)', controller: fb, hint: 'Great work!'),
          PrimaryButton('Save Grade', icon: Icons.check_rounded, onPressed: () {
            s.gradeSubmission(a.id, st.id, g.round(), fb.text.trim());
            Navigator.pop(c);
            snack(context, 'Graded ${st.name} · ${g.round()}/${a.points}');
          }),
        ]),
      ),
    );
  }
}

// --------------------------------------------------------------- Gradebook --
class GradebookScreen extends StatefulWidget {
  const GradebookScreen({super.key, this.cid});
  final String? cid;
  @override
  State<GradebookScreen> createState() => _GradebookScreenState();
}

class _GradebookScreenState extends State<GradebookScreen> {
  String? _cid;
  int _term = 2;

  @override
  Widget build(BuildContext context) {
    final s = AppStore.of(context);
    final classes = s.teacherClasses('t1').where((c) => AppStore.subjects.contains(c.subject)).toList();
    _cid ??= widget.cid ?? classes.first.id;
    final c = s.cls(_cid!);
    final studs = s.classStudents(c.id);
    final scores = [for (final st in studs) s.grades[st.id]![c.subject]![_term]];
    final avg = AppStore.average(scores);
    return Scaffold(
      appBar: Header('Gradebook', subtitle: '${c.subject} · Grade ${c.section}'),
      body: Column(children: [
        ChipsBar(options: [for (final x in classes) '${x.name} · ${x.section}'], selected: '${c.name} · ${c.section}', onSelect: (v) => setState(() => _cid = classes.firstWhere((x) => '${x.name} · ${x.section}' == v).id)),
        Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 0), child: Segmented(options: const ['Term 1', 'Mid-term', 'Term 2'], index: _term, onChanged: (i) => setState(() => _term = i))),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: AppCard(
            child: Row(children: [
              Ring((avg ?? 0) / 100, color: gradeColor(avg), size: 56, label: avg == null ? '–' : null),
              const SizedBox(width: 14),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('Class average', style: TextStyle(fontSize: 12, color: C.muted)), Text(avg == null ? 'No scores yet' : '${scoreText(avg, suffix: '%')} · ${letter(avg)}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800))])),
              const Text('Tap a score\nto edit', textAlign: TextAlign.right, style: TextStyle(fontSize: 11, color: C.dim)),
            ]),
          ),
        ),
        Expanded(
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 16), children: [
            for (final st in studs)
              () {
                final v = s.grades[st.id]![c.subject]![_term];
                return Tile(
                  leading: Av(st.name, size: 38),
                  title: st.name,
                  titleWidget: Row(children: [Expanded(child: Text(st.name, style: const TextStyle(fontWeight: FontWeight.w700))), Text(letter(v), style: TextStyle(fontWeight: FontWeight.w800, color: gradeColor(v)))]),
                  subtitle: null,
                  trailing: Container(
                    width: 58,
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: C.soft(gradeColor(v)), borderRadius: BorderRadius.circular(10)),
                    child: Text(scoreText(v), style: TextStyle(fontWeight: FontWeight.w800, color: gradeColor(v))),
                  ),
                  onTap: () => _edit(context, st, c.subject, v),
                );
              }(),
          ]),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          decoration: const BoxDecoration(border: Border(top: BorderSide(color: C.border))),
          child: PrimaryButton('Publish Results', icon: Icons.publish_rounded, onPressed: () async {
            if (await confirmSheet(context, 'Publish ${c.subject} results?', 'Students and parents of Grade ${c.section} will be notified instantly.', 'Publish')) {
              s.publishGrades(c.id);
              if (context.mounted) snack(context, 'Results published to ${studs.length} families');
            }
          }),
        ),
      ]),
    );
  }

  void _edit(BuildContext context, Student st, String subject, num? v) {
    final s = AppStore.read(context);
    var val = (v ?? 0).toDouble();
    showAppSheet(
      context,
      (c) => StatefulBuilder(
        builder: (c, set) => Column(mainAxisSize: MainAxisSize.min, children: [
          Text(st.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          Text('$subject · ${['Term 1', 'Mid-term', 'Term 2'][_term]}', style: const TextStyle(color: C.muted)),
          const SizedBox(height: 14),
          Text(scoreText(val, suffix: '%'), style: TextStyle(fontSize: 40, fontWeight: FontWeight.w800, color: gradeColor(val))),
          Slider(value: val, min: 0, max: 100, divisions: 200, onChanged: (x) => set(() => val = x)),
          const SizedBox(height: 8),
          PrimaryButton('Save', onPressed: () {
            s.updateGrade(st.id, subject, _term, val);
            Navigator.pop(c);
          }),
        ]),
      ),
    );
  }
}
