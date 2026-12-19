import 'package:flutter/material.dart';

import '../app/shell.dart';
import '../data/models.dart';
import '../data/store.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'admin.dart';
import 'common.dart';
import 'leave.dart';
import 'student.dart';

// -------------------------------------------------------------------- Home --
class ParentHome extends StatelessWidget {
  const ParentHome({super.key});
  @override
  Widget build(BuildContext context) {
    final s = AppStore.of(context);
    final p = s.parent('p1')!;
    final kid = s.myChild;
    final att = s.attendanceOf(kid.id);
    final due = s.feesOf(kid.id).where((f) => f.status != FeeStatus.paid).toList();
    final dueAmt = due.fold<int>(0, (a, f) => a + f.amount);
    final todayRec = <(SchoolClass, Att)>[];
    s.attendance[s.todayKey]?.forEach((cid, r) {
      if (r[kid.id] != null) todayRec.add((s.cls(cid), r[kid.id]!));
    });
    todayRec.sort((a, b) => a.$1.start.compareTo(b.$1.start));
    final graded = <(Assignment, Submission)>[
      for (final a in s.assignmentsFor(kid.id))
        if (a.submissions[kid.id]?.grade != null) (a, a.submissions[kid.id]!),
    ]..sort((a, b) => b.$2.at.compareTo(a.$2.at));
    final teacherIds = {for (final c in s.sectionClasses(kid.section)) c.teacherId}.toList();
    final shell = RoleShell.of(context);
    final inSchool = !isWeekend && nowMin >= 8 * 60 && nowMin <= 15 * 60 && !todayRec.any((r) => r.$2 == Att.absent);

    return Scaffold(
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 10, 16, 24), children: [
          Row(children: [
            Av(p.name, size: 44),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(greeting(), style: const TextStyle(fontSize: 12, color: C.muted)),
                Text(p.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              ]),
            ),
            CircleBtn(Icons.notifications_none_rounded, badge: s.unreadNotifs, onTap: () => push(context, const NotificationsScreen())),
          ]),
          const SizedBox(height: 16),
          AppCard(
            gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [C.primary, Color(0xFF1452D6)]),
            onTap: () => push(context, StudentProfileScreen(kid.id, canEdit: false)),
            child: Column(children: [
              Row(children: [
                Container(padding: const EdgeInsets.all(2), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)), child: Av(kid.name, size: 52, square: true)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(kid.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                    Text('Grade ${kid.section} • ${kid.studentNo}', style: const TextStyle(fontSize: 12, color: Colors.white70)),
                  ]),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(20)),
                  child: Row(children: [
                    LiveDot(color: inSchool ? C.green : Colors.white54),
                    const SizedBox(width: 6),
                    Text(inSchool ? 'In school' : 'Off campus', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                  ]),
                ),
              ]),
              const SizedBox(height: 14),
              Row(children: [
                _heroStat('${att.pct}%', 'Attendance'),
                _heroStat(s.gpa(kid.id).toStringAsFixed(2), 'GPA'),
                _heroStat('#${s.rank(kid.id)}', 'Class rank'),
              ]),
            ]),
          ),
          if (dueAmt > 0) ...[
            const SizedBox(height: 12),
            AppCard(
              borderColor: C.amber.withValues(alpha: .5),
              onTap: () => shell?.select('fees'),
              child: Row(children: [
                const IconBox(Icons.receipt_long_rounded, C.amber),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('${money(dueAmt)} outstanding', style: const TextStyle(fontWeight: FontWeight.w800)), Text('${due.length} unpaid fee${due.length > 1 ? 's' : ''} · ${due.first.due.isBefore(DateUtils.dateOnly(DateTime.now())) ? 'oldest' : 'next'} ${dueText(due.first.due).toLowerCase()}', style: const TextStyle(fontSize: 12, color: C.muted))])),
                SizedBox(width: 80, child: PrimaryButton('Pay', height: 38, onPressed: () => push(context, PaymentScreen(due.first.id)))),
              ]),
            ),
          ],
          SectionTitle("Today's Attendance", action: 'History', onAction: () => shell?.select('attendance')),
          if (todayRec.isEmpty)
            AppCard(child: Row(children: [const IconBox(Icons.hourglass_top_rounded, C.muted), const SizedBox(width: 12), Expanded(child: Text(isWeekend ? 'No school today — enjoy the weekend!' : 'Not marked yet. You will be notified in real time when teachers take attendance.', style: const TextStyle(fontSize: 13, color: C.muted)))]))
          else
            AppCard(
              child: Column(children: [
                for (final (c, v) in todayRec)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(children: [
                      IconBox(c.icon, c.color, size: 32, radius: 9),
                      const SizedBox(width: 10),
                      Expanded(child: Text('${c.name} · ${fmtMin(c.start)}', style: const TextStyle(fontSize: 13))),
                      Pill(v.label, attColor(v)),
                    ]),
                  ),
              ]),
            ),
          const SectionTitle('Quick Access'),
          GridView.count(
            crossAxisCount: 4,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            childAspectRatio: 1.0,
            children: [
              QuickAction(Icons.description_rounded, 'Report', C.primary2, onTap: () => push(context, ReportCardScreen(kid.id))),
              QuickAction(Icons.calendar_month_rounded, 'Timetable', C.purple, onTap: () => push(context, const TimetableScreen())),
              QuickAction(Icons.assignment_rounded, 'Homework', C.teal, onTap: () => push(context, ChildTasksScreen(kid.id))),
              QuickAction(Icons.event_busy_rounded, 'Leave', C.amber, onTap: () => push(context, const LeaveRequestsScreen())),
            ],
          ),
          SectionTitle('Recent Grades', action: 'Report card', onAction: () => push(context, ReportCardScreen(kid.id))),
          if (graded.isEmpty) const EmptyState(Icons.grade_outlined, 'No graded work yet'),
          for (final (a, sub) in graded.take(3))
            Tile(
              leading: IconBox(s.cls(a.classId).icon, s.cls(a.classId).color),
              title: a.title,
              subtitle: '${s.cls(a.classId).subject} · ${agoText(sub.at)}',
              trailing: Text('${sub.grade}/${a.points}', style: const TextStyle(fontWeight: FontWeight.w800, color: C.green)),
            ),
          const SectionTitle("Michael's Teachers"),
          SizedBox(
            height: 108,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              for (final tid in teacherIds)
                () {
                  final t = s.teacher(tid)!;
                  return GestureDetector(
                    onTap: () => push(context, ChatScreen(s.openThread('p1', tid))),
                    child: Container(
                      width: 92,
                      margin: const EdgeInsets.only(right: 10),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(color: C.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: C.border)),
                      child: Column(children: [
                        Av(t.name, size: 40, online: t.online),
                        const SizedBox(height: 6),
                        Text(t.display, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                        Text(t.subject, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, color: C.muted)),
                      ]),
                    ),
                  );
                }(),
            ]),
          ),
          SectionTitle('Announcements', action: 'View all', onAction: () => push(context, const AnnouncementsScreen())),
          for (final a in s.announcementsFor(Role.parent).take(2))
            Tile(leading: const IconBox(Icons.campaign_rounded, C.purple), title: a.title, subtitle: a.body, trailing: Text(timeAgo(a.at), style: const TextStyle(fontSize: 11, color: C.dim))),
        ]),
      ),
    );
  }

  Widget _heroStat(String v, String l) => Expanded(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 3),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(color: Colors.white.withValues(alpha: .14), borderRadius: BorderRadius.circular(12)),
          child: Column(children: [Text(v, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)), Text(l, style: const TextStyle(fontSize: 10, color: Colors.white70))]),
        ),
      );
}

class ParentAttendanceTab extends StatelessWidget {
  const ParentAttendanceTab({super.key});
  @override
  Widget build(BuildContext context) {
    final s = AppStore.of(context);
    return Scaffold(
      appBar: Header('Attendance', subtitle: s.myChild.name),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [AttendanceSummary(s.myChild.id)]),
    );
  }
}

class ChildTasksScreen extends StatelessWidget {
  const ChildTasksScreen(this.sid, {super.key});
  final String sid;
  @override
  Widget build(BuildContext context) {
    final s = AppStore.of(context);
    final list = s.assignmentsFor(sid);
    return Scaffold(
      appBar: Header('Homework', subtitle: s.student(sid)?.name),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
        for (final a in list) TaskTile(a, sid: sid, onTap: () => push(context, TaskDetailScreen(a.id, sid: sid))),
      ]),
    );
  }
}

// -------------------------------------------------------------------- Fees --
class ParentFeesScreen extends StatelessWidget {
  const ParentFeesScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final s = AppStore.of(context);
    final kid = s.myChild;
    final fees = s.feesOf(kid.id);
    final unpaid = fees.where((f) => f.status != FeeStatus.paid).toList();
    final paid = fees.where((f) => f.status == FeeStatus.paid).toList()..sort((a, b) => b.paidAt!.compareTo(a.paidAt!));
    final total = unpaid.fold<int>(0, (a, f) => a + f.amount);
    return Scaffold(
      appBar: Header('School Fees', subtitle: kid.name),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
        AppCard(
          gradient: LinearGradient(colors: total == 0 ? [const Color(0xFF15803D), const Color(0xFF166534)] : [C.primary, const Color(0xFF1452D6)]),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(total == 0 ? 'All settled' : 'Total outstanding', style: const TextStyle(color: Colors.white70, fontSize: 12)),
            const SizedBox(height: 4),
            Text(money(total), style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(total == 0 ? 'Thank you! No payments pending.' : '${unpaid.length} invoice${unpaid.length > 1 ? 's' : ''} pending', style: const TextStyle(color: Colors.white70, fontSize: 12)),
            if (unpaid.length > 1) ...[
              const SizedBox(height: 14),
              SizedBox(
                height: 42,
                child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: C.primary, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                  onPressed: () => push(context, PaymentScreen.all(unpaid.map((f) => f.id).toList())),
                  child: Text('Pay all ${money(total)}', style: const TextStyle(fontWeight: FontWeight.w800)),
                ),
              ),
            ],
          ]),
        ),
        if (unpaid.isNotEmpty) const SectionTitle('Pending'),
        for (final f in unpaid)
          AppCard(
            margin: const EdgeInsets.only(bottom: 10),
            borderColor: f.status == FeeStatus.overdue ? C.red.withValues(alpha: .5) : null,
            child: Row(children: [
              IconBox(Icons.receipt_long_rounded, f.status == FeeStatus.overdue ? C.red : C.amber),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(f.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Row(children: [Text(money(f.amount), style: const TextStyle(fontWeight: FontWeight.w800)), const SizedBox(width: 8), feePill(f.status)]),
                  const SizedBox(height: 2),
                  Text(dueText(f.due), style: TextStyle(fontSize: 12, color: f.status == FeeStatus.overdue ? C.red : C.muted)),
                ]),
              ),
              SizedBox(width: 76, child: PrimaryButton('Pay', height: 38, onPressed: () => push(context, PaymentScreen(f.id)))),
            ]),
          ),
        const SectionTitle('Payment History'),
        if (paid.isEmpty) const EmptyState(Icons.history_rounded, 'No payments yet'),
        for (final f in paid)
          Tile(
            leading: const IconBox(Icons.check_circle_rounded, C.green),
            title: f.title,
            subtitle: 'Paid ${fmtDate(f.paidAt!)}${f.method != null ? ' · ${f.method}' : ''}',
            trailing: Text(money(f.amount), style: const TextStyle(fontWeight: FontWeight.w800)),
            onTap: () => _receipt(context, f),
          ),
      ]),
    );
  }

  void _receipt(BuildContext context, Fee f) {
    final s = AppStore.read(context);
    showAppSheet(context, (c) => ReceiptView(fees: [f], student: s.student(f.studentId)!, onDone: () => Navigator.pop(c)));
  }
}

class ReceiptView extends StatelessWidget {
  const ReceiptView({super.key, required this.fees, required this.student, required this.onDone, this.doneLabel = 'Close'});
  final List<Fee> fees;
  final Student student;
  final VoidCallback onDone;
  final String doneLabel;
  @override
  Widget build(BuildContext context) {
    final f = fees.first;
    final total = fees.fold<int>(0, (a, x) => a + x.amount);
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Container(width: 76, height: 76, decoration: BoxDecoration(shape: BoxShape.circle, color: C.soft(C.green)), child: const Icon(Icons.check_rounded, size: 42, color: C.green)),
      const SizedBox(height: 12),
      const Text('Payment Successful', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
      const SizedBox(height: 4),
      Text(money(total), style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: C.green)),
      const SizedBox(height: 16),
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: C.border)),
        child: Column(children: [
          for (final x in fees) _r(x.title, money(x.amount)),
          const Divider(height: 18),
          _r('Student', '${student.name} (${student.section})'),
          _r(fees.length > 1 ? 'Receipt Nos.' : 'Receipt No.', [for (final x in fees) x.receipt ?? '—'].join('\n')),
          _r('Method', f.method ?? 'Cash'),
          _r('Date', f.paidAt == null ? '—' : '${fmtDate(f.paidAt!)} ${fmtClock(f.paidAt!)}'),
        ]),
      ),
      const SizedBox(height: 16),
      Row(children: [
        Expanded(child: PrimaryButton('Share', icon: Icons.ios_share_rounded, outlined: true, onPressed: () => snack(context, 'Sharing is UI only in this demo', icon: Icons.info_outline_rounded, color: C.primary2))),
        const SizedBox(width: 10),
        Expanded(child: PrimaryButton(doneLabel, onPressed: onDone)),
      ]),
    ]);
  }

  Widget _r(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(children: [Text(k, style: const TextStyle(color: C.muted, fontSize: 13)), const SizedBox(width: 12), Expanded(child: Text(v, textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)))]),
      );
}

// ----------------------------------------------------------------- Payment --
class PaymentScreen extends StatefulWidget {
  PaymentScreen(String fid, {super.key}) : fids = [fid];
  const PaymentScreen.all(this.fids, {super.key});
  final List<String> fids;
  @override
  State<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends State<PaymentScreen> {
  int _method = 0;
  bool _paying = false;
  static const _methods = [
    (Icons.qr_code_2_rounded, 'ABA Pay / KHQR', 'Scan with any banking app', C.primary2),
    (Icons.credit_card_rounded, 'Saved card', 'Visa •••• 4242', C.purple),
    (Icons.account_balance_rounded, 'Bank transfer', '1–2 business days', C.teal),
    (Icons.account_balance_wallet_rounded, 'School wallet', 'Balance \$2,450', C.green),
  ];

  @override
  Widget build(BuildContext context) {
    final s = AppStore.of(context);
    final fees = s.fees.where((f) => widget.fids.contains(f.id)).toList();
    final total = fees.fold<int>(0, (a, f) => a + f.amount);
    final st = s.student(fees.first.studentId)!;
    return Scaffold(
      appBar: const Header('Payment'),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
        AppCard(
          child: Column(children: [
            Row(children: [Av(st.name, size: 40), const SizedBox(width: 10), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(st.name, style: const TextStyle(fontWeight: FontWeight.w700)), Text('Grade ${st.section} · ${st.studentNo}', style: const TextStyle(fontSize: 12, color: C.muted))]))]),
            const Divider(height: 24),
            for (final f in fees)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(children: [Expanded(child: Text(f.title, style: const TextStyle(color: C.muted))), Text(money(f.amount), style: const TextStyle(fontWeight: FontWeight.w700))]),
              ),
            const Padding(padding: EdgeInsets.symmetric(vertical: 4), child: Row(children: [Expanded(child: Text('Processing fee', style: TextStyle(color: C.muted))), Text('\$0', style: TextStyle(fontWeight: FontWeight.w700))])),
            const Divider(height: 20),
            Row(children: [const Expanded(child: Text('Total', style: TextStyle(fontWeight: FontWeight.w700))), Text(money(total), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800))]),
          ]),
        ),
        const SectionTitle('Payment Method'),
        for (final (i, m) in _methods.indexed)
          AppCard(
            margin: const EdgeInsets.only(bottom: 10),
            borderColor: _method == i ? C.primary : null,
            onTap: () => setState(() => _method = i),
            child: Row(children: [
              IconBox(m.$1, m.$4),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(m.$2, style: const TextStyle(fontWeight: FontWeight.w700)), Text(m.$3, style: const TextStyle(fontSize: 12, color: C.muted))])),
              Icon(_method == i ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded, color: _method == i ? C.primary2 : C.dim),
            ]),
          ),
        const SizedBox(height: 6),
        const Row(children: [Icon(Icons.lock_rounded, size: 14, color: C.dim), SizedBox(width: 6), Expanded(child: Text('Demo checkout — no real payment is made.', style: TextStyle(fontSize: 12, color: C.dim)))]),
        const SizedBox(height: 16),
        PrimaryButton('Pay ${money(total)}', icon: Icons.lock_rounded, loading: _paying, onPressed: () async {
          setState(() => _paying = true);
          var paid = fees;
          if (s.online) {
            // Real server: wait for its confirmation and show its receipt numbers.
            final err = await s.payFeesRemote([for (final f in fees) f.id], _methods[_method].$2);
            if (!context.mounted) return;
            setState(() => _paying = false);
            if (err != null) return snack(context, err, icon: Icons.error_outline_rounded, color: C.red);
            paid = [for (final f in fees) s.fees.firstWhere((x) => x.id == f.id, orElse: () => f)];
          } else {
            await Future.delayed(const Duration(milliseconds: 1500));
            if (!context.mounted) return;
            for (final f in fees) {
              s.payFee(f.id, _methods[_method].$2);
            }
            setState(() => _paying = false);
          }
          await showAppSheet(context, (c) => ReceiptView(fees: paid, student: st, doneLabel: 'Done', onDone: () => Navigator.pop(c)));
          if (context.mounted) Navigator.pop(context);
        }),
      ]),
    );
  }
}

// ------------------------------------------------------------- Report card --
class ReportCardScreen extends StatelessWidget {
  const ReportCardScreen(this.sid, {super.key});
  final String sid;
  @override
  Widget build(BuildContext context) {
    final s = AppStore.of(context);
    final st = s.student(sid)!;
    final g = s.grades[sid]!;
    final att = s.attendanceOf(sid);
    final avg = s.overall(sid);
    return Scaffold(
      appBar: Header('Report Card', actions: [CircleBtn(Icons.download_rounded, onTap: () => snack(context, 'PDF export is UI only in this demo', icon: Icons.picture_as_pdf_rounded, color: C.primary2))]),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
        AppCard(
          child: Column(children: [
            Row(children: [
              const Icon(Icons.school_rounded, color: C.primary2),
              const SizedBox(width: 8),
              const Expanded(child: Text('EduConnect Academy', style: TextStyle(fontWeight: FontWeight.w800))),
              const Text('Published results', style: TextStyle(fontSize: 12, color: C.muted)),
            ]),
            const Divider(height: 22),
            Row(children: [
              Av(st.name, size: 48, square: true),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(st.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)), Text('Grade ${st.section} · ${st.studentNo}', style: const TextStyle(fontSize: 12, color: C.muted))])),
            ]),
          ]),
        ),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: _box('GPA', s.gpa(sid).toStringAsFixed(2), C.primary2)),
          const SizedBox(width: 8),
          Expanded(child: _box('Average', scoreText(avg, suffix: '%'), gradeColor(avg))),
          const SizedBox(width: 8),
          Expanded(child: _box('Rank', '#${s.rank(sid)}', C.amber)),
          const SizedBox(width: 8),
          Expanded(child: _box('Attend.', '${att.pct.round()}%', C.green)),
        ]),
        const SectionTitle('Subjects'),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Column(children: [
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Row(children: [
                Expanded(flex: 3, child: Text('SUBJECT', style: TextStyle(fontSize: 10, color: C.muted, fontWeight: FontWeight.w700))),
                Expanded(child: Text('T1', textAlign: TextAlign.center, style: TextStyle(fontSize: 10, color: C.muted, fontWeight: FontWeight.w700))),
                Expanded(child: Text('MID', textAlign: TextAlign.center, style: TextStyle(fontSize: 10, color: C.muted, fontWeight: FontWeight.w700))),
                Expanded(child: Text('T2', textAlign: TextAlign.center, style: TextStyle(fontSize: 10, color: C.muted, fontWeight: FontWeight.w700))),
                Expanded(child: Text('GRADE', textAlign: TextAlign.right, style: TextStyle(fontSize: 10, color: C.muted, fontWeight: FontWeight.w700))),
              ]),
            ),
            for (final e in g.entries)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 11),
                decoration: const BoxDecoration(border: Border(top: BorderSide(color: C.border))),
                child: Row(children: [
                  Expanded(flex: 3, child: Text(e.key, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13))),
                  Expanded(child: Text(scoreText(e.value[0]), textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, color: C.muted))),
                  Expanded(child: Text(scoreText(e.value[1]), textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, color: C.muted))),
                  Expanded(child: Text(scoreText(e.value[2]), textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700))),
                  Expanded(child: Align(alignment: Alignment.centerRight, child: Pill(letter(AppStore.average(e.value)), gradeColor(AppStore.average(e.value))))),
                ]),
              ),
          ]),
        ),
        // Sample text for the offline demo only: the school server has no remarks.
        if (!s.online) const SectionTitle("Teacher's Remarks"),
        if (!s.online) AppCard(
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Av('James Anderson', size: 36),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Mr. Anderson · Homeroom', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                const SizedBox(height: 4),
                Text(
                  (avg ?? 0) >= 85
                      ? '${st.name.split(' ').first} is an outstanding student who participates actively. Keep up the excellent work!'
                      : '${st.name.split(' ').first} is making steady progress. More practice on problem-solving will help reach the next level.',
                  style: const TextStyle(color: C.muted, height: 1.4, fontSize: 13),
                ),
              ]),
            ),
          ]),
        ),
      ]),
    );
  }

  Widget _box(String l, String v, Color c) => AppCard(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
        child: Column(children: [
          FittedBox(child: Text(v, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: c))),
          const SizedBox(height: 2),
          Text(l, style: const TextStyle(fontSize: 10, color: C.muted)),
        ]),
      );
}
