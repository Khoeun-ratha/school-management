import 'dart:async';

import 'package:flutter/material.dart';

import '../app/shell.dart';
import '../data/models.dart';
import '../data/store.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'admin.dart';
import 'common.dart';
import 'parent.dart';
import 'teacher.dart';

/// Rebuilds its child every [period] so time-based UI (countdowns, "now") stays live.
class Ticker extends StatefulWidget {
  const Ticker({super.key, required this.builder, this.period = const Duration(seconds: 30)});
  final WidgetBuilder builder;
  final Duration period;
  @override
  State<Ticker> createState() => _TickerState();
}

class _TickerState extends State<Ticker> {
  Timer? _t;
  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(widget.period, (_) => setState(() {}));
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context);
}

// -------------------------------------------------------------------- Home --
class StudentHome extends StatelessWidget {
  const StudentHome({super.key});
  @override
  Widget build(BuildContext context) {
    final s = AppStore.of(context);
    final me = s.student('s1')!;
    final today = s.classesOn(schoolDay, (c) => c.section == me.section);
    final tasks = s.assignmentsFor(me.id).where((a) => a.submissions[me.id] == null && a.due.isAfter(DateTime.now())).toList();
    final att = s.attendanceOf(me.id);
    final shell = RoleShell.of(context);
    return Scaffold(
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 10, 16, 24), children: [
          Row(children: [
            Av(me.name, size: 44, online: true),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(greeting(), style: const TextStyle(fontSize: 12, color: C.muted)),
                Text(me.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              ]),
            ),
            CircleBtn(Icons.chat_bubble_outline_rounded, badge: s.unreadMsgs, onTap: () => push(context, const MessagesScreen())),
            const SizedBox(width: 8),
            CircleBtn(Icons.notifications_none_rounded, badge: s.unreadNotifs, onTap: () => push(context, const NotificationsScreen())),
          ]),
          const SizedBox(height: 16),
          Ticker(builder: (_) {
            final next = isWeekend ? today.firstOrNull : today.where((c) => c.end > nowMin).firstOrNull;
            final live = next != null && !isWeekend && next.start <= nowMin;
            final mins = next == null || isWeekend ? null : next.start - nowMin;
            return AppCard(
              gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [C.primary, Color(0xFF1452D6)]),
              onTap: () => shell?.select('schedule'),
              child: next == null
                  ? const Row(children: [Icon(Icons.celebration_rounded, size: 32), SizedBox(width: 12), Expanded(child: Text('All classes are done for today. Great job!', style: TextStyle(fontWeight: FontWeight.w700)))])
                  : Row(children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(live ? 'HAPPENING NOW' : (isWeekend ? 'MONDAY FIRST CLASS' : 'NEXT CLASS'), style: const TextStyle(fontSize: 11, letterSpacing: .8, color: Colors.white70, fontWeight: FontWeight.w700)),
                          const SizedBox(height: 4),
                          Text(next.name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 2),
                          Text('${fmtMin(next.start)} · ${next.room} · ${s.teacher(next.teacherId)?.display}', style: const TextStyle(fontSize: 12, color: Colors.white70)),
                        ]),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(12)),
                        child: Column(children: [
                          Text(live ? 'LIVE' : (mins == null ? 'MON' : (mins >= 60 ? '${mins ~/ 60}h ${mins % 60}m' : '${mins}m')), style: const TextStyle(fontWeight: FontWeight.w800)),
                          Text(live ? 'now' : 'to go', style: const TextStyle(fontSize: 10, color: Colors.white70)),
                        ]),
                      ),
                    ]),
            );
          }),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: _mini(context, Icons.fact_check_rounded, C.green, '${att.pct}%', 'Attendance', () => push(context, AttendanceHistoryScreen(me.id)))),
            const SizedBox(width: 10),
            Expanded(child: _mini(context, Icons.workspace_premium_rounded, C.amber, s.gpa(me.id).toStringAsFixed(2), 'GPA', () => shell?.select('grades'))),
            const SizedBox(width: 10),
            Expanded(child: _mini(context, Icons.assignment_rounded, C.purple, '${tasks.length}', 'Pending', () => shell?.select('tasks'))),
          ]),
          SectionTitle(isWeekend ? "Monday's Timetable" : "Today's Timetable", action: 'Full week', onAction: () => shell?.select('schedule')),
          Ticker(
            builder: (_) => Column(children: [
              for (final c in today)
                ClassCard(
                  c,
                  showTeacher: true,
                  badge: !isWeekend && c.start <= nowMin && c.end > nowMin ? ('NOW', C.green) : (!isWeekend && c.end <= nowMin ? ('DONE', C.dim) : null),
                ),
            ]),
          ),
          SectionTitle('Upcoming Tasks', action: 'View all', onAction: () => shell?.select('tasks')),
          if (tasks.isEmpty) const EmptyState(Icons.task_alt_rounded, 'You are all caught up!'),
          for (final a in tasks.take(3)) TaskTile(a, onTap: () => push(context, TaskDetailScreen(a.id))),
          SectionTitle('Events', action: 'Calendar', onAction: () => push(context, const EventsScreen())),
          for (final e in s.events.take(2)) EventTile(e),
        ]),
      ),
    );
  }

  Widget _mini(BuildContext context, IconData i, Color c, String v, String l, VoidCallback onTap) => AppCard(
        onTap: onTap,
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
        child: Column(children: [
          Icon(i, color: c, size: 22),
          const SizedBox(height: 6),
          Text(v, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          Text(l, style: const TextStyle(fontSize: 11, color: C.muted)),
        ]),
      );
}

class TaskTile extends StatelessWidget {
  const TaskTile(this.a, {super.key, this.onTap, this.sid = 's1'});
  final Assignment a;
  final VoidCallback? onTap;
  final String sid;
  @override
  Widget build(BuildContext context) {
    final s = AppStore.of(context);
    final c = s.cls(a.classId);
    final sub = a.submissions[sid];
    final late = sub == null && a.due.isBefore(DateTime.now());
    return Tile(
      leading: IconBox(c.icon, c.color),
      title: a.title,
      subtitle: '${c.subject} · ${sub == null ? dueText(a.due) : (sub.grade == null ? 'Submitted ${agoText(sub.at)}' : 'Graded')}',
      subtitleColor: late ? C.red : null,
      trailing: sub == null
          ? (late ? const Pill('Missing', C.red) : Pill('${a.points} pts', C.primary2))
          : sub.grade == null
              ? const Pill('Turned in', C.teal)
              : Text('${sub.grade}/${a.points}', style: const TextStyle(fontWeight: FontWeight.w800, color: C.green)),
      onTap: onTap,
    );
  }
}

// --------------------------------------------------------------- Timetable --
class TimetableScreen extends StatefulWidget {
  const TimetableScreen({super.key});
  @override
  State<TimetableScreen> createState() => _TimetableScreenState();
}

class _TimetableScreenState extends State<TimetableScreen> {
  int _day = schoolDay;
  String _section = '10-A';

  @override
  Widget build(BuildContext context) {
    final s = AppStore.of(context);
    final role = s.role!;
    final monday = DateTime.now().subtract(Duration(days: DateTime.now().weekday - 1)).add(Duration(days: isWeekend ? 7 : 0));
    bool filter(SchoolClass c) => switch (role) {
          Role.teacher => c.teacherId == 't1',
          Role.student => c.section == s.student('s1')!.section,
          Role.parent => c.section == s.myChild.section,
          Role.admin => c.section == _section,
        };
    final list = s.classesOn(_day, filter);
    final isToday = !isWeekend && _day == DateTime.now().weekday;
    final weekCount = [for (var d = 1; d <= 5; d++) s.classesOn(d, filter).length];
    return Scaffold(
      appBar: Header(role == Role.teacher ? 'My Schedule' : (role == Role.admin ? 'School Timetable' : 'Timetable'), actions: [
        CircleBtn(Icons.event_rounded, onTap: () => push(context, const EventsScreen())),
      ]),
      floatingActionButton: role == Role.admin
          ? FloatingActionButton.extended(heroTag: null, 
              backgroundColor: C.primary,
              foregroundColor: Colors.white,
              onPressed: () => push(context, ClassFormScreen(section: _section)),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add Class', style: TextStyle(fontWeight: FontWeight.w700)),
            )
          : null,
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 90), children: [
        if (role == Role.admin) ...[
          SizedBox(
            height: 38,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              for (final sec in ({for (final c in s.classes) c.section}.toList()..sort()))
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text('Grade $sec'),
                    selected: sec == _section,
                    showCheckmark: false,
                    onSelected: (_) => setState(() => _section = sec),
                    selectedColor: C.primary,
                    backgroundColor: C.surface,
                    side: BorderSide(color: sec == _section ? C.primary : C.border),
                    labelStyle: TextStyle(color: sec == _section ? Colors.white : C.muted, fontWeight: FontWeight.w600, fontSize: 12),
                  ),
                ),
            ]),
          ),
          const SizedBox(height: 12),
        ],
        Row(children: [
          for (var d = 1; d <= 5; d++)
            Expanded(
              child: GestureDetector(
                onTap: () => setState(() => _day = d),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(color: d == _day ? C.primary : C.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: d == _day ? C.primary : C.border)),
                  child: Column(children: [
                    Text(weekdays[d - 1], style: TextStyle(fontSize: 11, color: d == _day ? Colors.white70 : C.muted)),
                    const SizedBox(height: 2),
                    Text('${monday.add(Duration(days: d - 1)).day}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    Text('${weekCount[d - 1]} cls', style: TextStyle(fontSize: 9, color: d == _day ? Colors.white70 : C.dim)),
                  ]),
                ),
              ),
            ),
        ]),
        const SizedBox(height: 16),
        if (list.isEmpty) const EmptyState(Icons.free_breakfast_rounded, 'No classes on this day'),
        Ticker(
          builder: (_) => Column(children: [
            for (final c in list)
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(
                  width: 54,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 14),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Text(fmtMin(c.start).split(' ').first, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                      Text(fmtMin(c.start).split(' ').last, style: const TextStyle(fontSize: 10, color: C.muted)),
                    ]),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ClassCard(
                    c,
                    showTeacher: role != Role.teacher,
                    badge: isToday && c.start <= nowMin && c.end > nowMin ? ('NOW', C.green) : (isToday && c.end <= nowMin ? ('DONE', C.dim) : null),
                    onTap: switch (role) {
                      Role.teacher => () => push(context, AttendanceScreen(cid: c.id)),
                      Role.admin => () => push(context, ClassFormScreen(cid: c.id)),
                      _ => () => push(context, TeacherProfileScreen(c.teacherId)),
                    },
                  ),
                ),
              ]),
          ]),
        ),
      ]),
    );
  }
}

// ------------------------------------------------------------------- Tasks --
class StudentTasksScreen extends StatefulWidget {
  const StudentTasksScreen({super.key});
  @override
  State<StudentTasksScreen> createState() => _StudentTasksScreenState();
}

class _StudentTasksScreenState extends State<StudentTasksScreen> {
  int _seg = 0;
  @override
  Widget build(BuildContext context) {
    final s = AppStore.of(context);
    final all = s.assignmentsFor('s1');
    final lists = [
      all.where((a) => a.submissions['s1'] == null).toList(),
      all.where((a) => a.submissions['s1'] != null && a.submissions['s1']!.grade == null).toList(),
      all.where((a) => a.submissions['s1']?.grade != null).toList(),
    ];
    return Scaffold(
      appBar: const Header('My Tasks'),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
        Segmented(options: ['To do (${lists[0].length})', 'Turned in (${lists[1].length})', 'Graded (${lists[2].length})'], index: _seg, onChanged: (i) => setState(() => _seg = i)),
        const SizedBox(height: 14),
        if (lists[_seg].isEmpty) const EmptyState(Icons.task_alt_rounded, 'Nothing here'),
        for (final a in lists[_seg]) TaskTile(a, onTap: () => push(context, TaskDetailScreen(a.id))),
      ]),
    );
  }
}

class TaskDetailScreen extends StatefulWidget {
  const TaskDetailScreen(this.aid, {super.key, this.sid = 's1'});
  final String aid, sid;
  @override
  State<TaskDetailScreen> createState() => _TaskDetailScreenState();
}

class _TaskDetailScreenState extends State<TaskDetailScreen> {
  final _text = TextEditingController();
  bool _attached = false, _sending = false;

  @override
  Widget build(BuildContext context) {
    final s = AppStore.of(context);
    final a = s.assignments.where((x) => x.id == widget.aid).firstOrNull;
    if (a == null) return const Scaffold(body: EmptyState(Icons.assignment_late_rounded, 'Task not found'));
    final c = s.cls(a.classId);
    final t = s.teacher(c.teacherId)!;
    final sub = a.submissions[widget.sid];
    final canSubmit = s.role == Role.student && sub == null;
    return Scaffold(
      appBar: Header(c.subject),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
        Row(children: [IconBox(c.icon, c.color, size: 48, radius: 14), const SizedBox(width: 12), Expanded(child: Text(a.title, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)))]),
        const SizedBox(height: 14),
        Wrap(spacing: 8, runSpacing: 6, children: [
          Pill(dueText(a.due), a.due.isBefore(DateTime.now()) && sub == null ? C.red : C.primary2),
          Pill('${a.points} points', C.purple),
          Pill(fmtDate(a.due), C.muted),
        ]),
        const SizedBox(height: 14),
        Tile(leading: Av(t.name, size: 40, online: t.online), title: t.display, subtitle: '${c.name} · posted ${agoText(a.created)}', trailing: CircleBtn(Icons.chat_bubble_outline_rounded, onTap: () => push(context, ChatScreen(s.openThread(s.myId!, t.id))))),
        const SectionTitle('Instructions', top: 6),
        AppCard(child: Text(a.desc, style: const TextStyle(height: 1.5))),
        const SectionTitle('Your Work'),
        if (sub != null)
          AppCard(
            borderColor: sub.grade != null ? C.green.withValues(alpha: .5) : null,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(sub.grade != null ? Icons.verified_rounded : Icons.check_circle_rounded, color: sub.grade != null ? C.green : C.teal),
                const SizedBox(width: 8),
                Text(sub.grade != null ? 'Graded' : 'Turned in', style: const TextStyle(fontWeight: FontWeight.w700)),
                const Spacer(),
                Text(timeAgo(sub.at), style: const TextStyle(fontSize: 12, color: C.dim)),
              ]),
              const SizedBox(height: 10),
              Text('"${sub.text}"', style: const TextStyle(color: C.muted, fontStyle: FontStyle.italic)),
              if (sub.grade != null) ...[
                const Divider(height: 24),
                Row(children: [
                  Ring(sub.grade! / a.points, color: C.green, size: 56, label: '${sub.grade}'),
                  const SizedBox(width: 14),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('${sub.grade} / ${a.points} points', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)), if (sub.feedback != null) Text('"${sub.feedback}"', style: const TextStyle(color: C.muted, fontSize: 13))])),
                ]),
              ] else ...[
                const SizedBox(height: 8),
                const Text('Waiting for your teacher to grade. You will get a notification.', style: TextStyle(fontSize: 12, color: C.dim)),
              ],
            ]),
          )
        else if (canSubmit) ...[
          AppField(controller: _text, hint: 'Write your answer or add a note for your teacher...', maxLines: 5),
          AppCard(
            onTap: () => setState(() => _attached = !_attached),
            borderColor: _attached ? C.primary : null,
            child: Row(children: [
              Icon(_attached ? Icons.description_rounded : Icons.upload_file_rounded, color: C.primary2),
              const SizedBox(width: 10),
              Expanded(child: Text(_attached ? 'homework_${a.id}.pdf · 1.2 MB' : 'Attach file (PDF, photo)', style: TextStyle(color: _attached ? C.text : C.muted))),
              Icon(_attached ? Icons.close_rounded : Icons.add_rounded, color: C.muted),
            ]),
          ),
          const SizedBox(height: 16),
          PrimaryButton('Turn In', icon: Icons.send_rounded, loading: _sending, onPressed: () async {
            if (_text.text.trim().isEmpty && !_attached) {
              snack(context, 'Add an answer or attach a file first', icon: Icons.error_outline_rounded, color: C.red);
              return;
            }
            setState(() => _sending = true);
            await Future.delayed(const Duration(milliseconds: 700));
            if (!context.mounted) return;
            s.submitAssignment(a.id, widget.sid, [if (_text.text.trim().isNotEmpty) _text.text.trim(), if (_attached) '📎 homework_${a.id}.pdf'].join(' · '));
            setState(() => _sending = false);
            snack(context, 'Turned in! ${t.display} has been notified');
          }),
        ] else
          const EmptyState(Icons.hourglass_empty_rounded, 'Not submitted yet'),
      ]),
    );
  }
}

// ------------------------------------------------------------------ Grades --
class StudentGradesScreen extends StatelessWidget {
  const StudentGradesScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final s = AppStore.of(context);
    final g = s.grades['s1']!;
    return Scaffold(
      appBar: Header('My Grades', actions: [CircleBtn(Icons.description_rounded, onTap: () => push(context, const ReportCardScreen('s1')))]),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Average by subject', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            MiniBarChart(values: [for (final e in g.values) (AppStore.average(e) ?? 0).round()], labels: [for (final k in g.keys) k.substring(0, 4)], color: C.primary2, height: 140),
          ]),
        ),
        const SizedBox(height: 10),
        const AcademicSummary('s1'),
      ]),
    );
  }
}

// -------------------------------------------------------------- Attendance --
class AttendanceSummary extends StatelessWidget {
  const AttendanceSummary(this.sid, {super.key});
  final String sid;
  @override
  Widget build(BuildContext context) {
    final s = AppStore.of(context);
    final a = s.attendanceOf(sid);
    final days = s.attendanceDays(sid);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      AppCard(
        child: Row(children: [
          Ring(a.pct / 100, color: a.pct >= 90 ? C.green : C.amber, size: 76, label: '${a.pct}%'),
          const SizedBox(width: 16),
          Expanded(
            child: Column(children: [
              _line('Present', a.p, C.green),
              _line('Late', a.l, C.amber),
              _line('Absent', a.a, C.red),
            ]),
          ),
        ]),
      ),
      const SectionTitle('Last 14 school days'),
      AppCard(
        child: Wrap(spacing: 8, runSpacing: 10, children: [
          for (final d in days.take(14).toList().reversed)
            Column(children: [
              Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: C.soft(attColor(d.status)), borderRadius: BorderRadius.circular(10), border: Border.all(color: attColor(d.status).withValues(alpha: .6))),
                child: Text('${d.date.day}', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: attColor(d.status))),
              ),
              const SizedBox(height: 3),
              Text(weekdays[d.date.weekday - 1].substring(0, 2), style: const TextStyle(fontSize: 9, color: C.dim)),
            ]),
        ]),
      ),
      const SectionTitle('History'),
      for (final d in days.take(10))
        Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: AppCard(
            margin: const EdgeInsets.only(bottom: 8),
            padding: EdgeInsets.zero,
            child: ExpansionTile(
              leading: IconBox(d.status == Att.present ? Icons.check_rounded : (d.status == Att.late ? Icons.schedule_rounded : Icons.close_rounded), attColor(d.status), size: 34),
              title: Text('${weekdays[d.date.weekday - 1]}, ${fmtDate(d.date, short: true)}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
              subtitle: Text(d.date.isAfter(DateTime.now().subtract(const Duration(days: 1))) ? 'Today · ${d.status.label}' : d.status.label, style: TextStyle(fontSize: 12, color: attColor(d.status))),
              iconColor: C.muted,
              collapsedIconColor: C.muted,
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              children: [
                for (final (c, v) in d.recs)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(children: [
                      Icon(c.icon, size: 16, color: c.color),
                      const SizedBox(width: 8),
                      Expanded(child: Text('${c.name} · ${fmtMin(c.start)}', style: const TextStyle(fontSize: 12, color: C.muted))),
                      Text(v.label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: attColor(v))),
                    ]),
                  ),
              ],
            ),
          ),
        ),
    ]);
  }

  Widget _line(String l, int n, Color c) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Container(width: 10, height: 10, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
          const SizedBox(width: 8),
          Expanded(child: Text(l, style: const TextStyle(fontSize: 13, color: C.muted))),
          Text('$n classes', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
        ]),
      );
}

class AttendanceHistoryScreen extends StatelessWidget {
  const AttendanceHistoryScreen(this.sid, {super.key});
  final String sid;
  @override
  Widget build(BuildContext context) {
    final s = AppStore.of(context);
    return Scaffold(
      appBar: Header('Attendance', subtitle: s.student(sid)?.name),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [AttendanceSummary(sid)]),
    );
  }
}
