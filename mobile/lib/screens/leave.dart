import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/store.dart';
import '../theme.dart';
import '../widgets/common.dart';

Widget leavePill(LeaveStatus s) => switch (s) {
      LeaveStatus.pending => const Pill('Pending', C.amber),
      LeaveStatus.approved => const Pill('Approved', C.green),
      LeaveStatus.rejected => const Pill('Declined', C.red),
    };

String leaveRange(LeaveRequest l) => l.days == 1 ? fmtDate(l.from) : '${fmtDate(l.from, short: true)} – ${fmtDate(l.to, short: true)}';

/// Leave / absence requests.
/// Parent: submit + track + cancel. Teacher/Admin: approve or decline. Student: view.
class LeaveRequestsScreen extends StatefulWidget {
  const LeaveRequestsScreen({super.key});
  @override
  State<LeaveRequestsScreen> createState() => _LeaveRequestsScreenState();
}

class _LeaveRequestsScreenState extends State<LeaveRequestsScreen> {
  int _seg = 0;

  @override
  Widget build(BuildContext context) {
    final s = AppStore.of(context);
    final role = s.role!;
    if (role == Role.parent || role == Role.student) {
      final kid = role == Role.parent ? s.myChild : s.student('s1')!;
      final list = s.leavesOf(kid.id);
      return Scaffold(
        appBar: Header('Leave Requests', subtitle: kid.name),
        floatingActionButton: role == Role.parent
            ? FloatingActionButton.extended(heroTag: null, 
                backgroundColor: C.primary,
                foregroundColor: Colors.white,
                onPressed: () => push(context, LeaveFormScreen(kid.id)),
                icon: const Icon(Icons.add_rounded),
                label: const Text('New Request', style: TextStyle(fontWeight: FontWeight.w700)),
              )
            : null,
        body: list.isEmpty
            ? const EmptyState(Icons.event_available_outlined, 'No leave requests yet')
            : ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 90), children: [
                for (final l in list) _LeaveCard(l, onTap: role == Role.parent && l.status == LeaveStatus.pending ? () => _cancel(context, l) : null),
              ]),
      );
    }
    // Teacher sees students of their own sections; admin sees everyone.
    final secs = role == Role.teacher ? s.teacherClasses('t1').map((c) => c.section).toSet() : null;
    bool mine(LeaveRequest l) => secs == null || secs.contains(s.student(l.studentId)?.section);
    final pending = s.pendingLeaves.where(mine).toList();
    final history = s.leaves.where((l) => l.status != LeaveStatus.pending && mine(l)).toList()..sort((a, b) => b.decidedAt!.compareTo(a.decidedAt!));
    return Scaffold(
      appBar: const Header('Leave Requests'),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
        Segmented(options: ['Pending (${pending.length})', 'History (${history.length})'], index: _seg, onChanged: (i) => setState(() => _seg = i)),
        const SizedBox(height: 14),
        if ((_seg == 0 ? pending : history).isEmpty) EmptyState(Icons.inbox_rounded, _seg == 0 ? 'No pending requests' : 'No decisions yet'),
        for (final l in _seg == 0 ? pending : history)
          _LeaveCard(
            l,
            showStudent: true,
            actions: _seg == 0
                ? Row(children: [
                    Expanded(child: PrimaryButton('Decline', height: 42, outlined: true, icon: Icons.close_rounded, onPressed: () => _decline(context, l))),
                    const SizedBox(width: 10),
                    Expanded(
                      child: PrimaryButton('Approve', height: 42, color: C.green, textColor: const Color(0xFF05230F), icon: Icons.check_rounded, onPressed: () {
                        s.decideLeave(l.id, true);
                        snack(context, 'Approved · ${s.parent(s.student(l.studentId)!.guardianId)?.name} notified');
                      }),
                    ),
                  ])
                : null,
          ),
      ]),
    );
  }

  Future<void> _decline(BuildContext context, LeaveRequest l) async {
    final s = AppStore.read(context);
    final note = TextEditingController();
    final ok = await showAppSheet<bool>(
      context,
      (c) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Decline request', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        Text('${s.student(l.studentId)!.name} · ${leaveRange(l)}', style: const TextStyle(color: C.muted)),
        const SizedBox(height: 14),
        AppField(label: 'Reason for parent', controller: note, hint: 'e.g. Exam scheduled on this day', maxLines: 3),
        PrimaryButton('Decline & Notify', color: C.red, onPressed: () => Navigator.pop(c, true)),
      ]),
    );
    if (ok == true) {
      s.decideLeave(l.id, false, note.text.trim());
      if (context.mounted) snack(context, 'Request declined', icon: Icons.event_busy_rounded, color: C.red);
    }
  }

  Future<void> _cancel(BuildContext context, LeaveRequest l) async {
    if (await confirmSheet(context, 'Cancel this request?', '${l.type} leave · ${leaveRange(l)}', 'Cancel Request', danger: true)) {
      if (!context.mounted) return;
      AppStore.read(context).cancelLeave(l.id);
      snack(context, 'Request cancelled');
    }
  }
}

class _LeaveCard extends StatelessWidget {
  const _LeaveCard(this.l, {this.showStudent = false, this.actions, this.onTap});
  final LeaveRequest l;
  final bool showStudent;
  final Widget? actions;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final s = AppStore.of(context);
    final st = s.student(l.studentId);
    final icon = switch (l.type) { 'Sick' => Icons.sick_rounded, 'Family' => Icons.family_restroom_rounded, 'Travel' => Icons.flight_rounded, _ => Icons.event_note_rounded };
    return AppCard(
      margin: const EdgeInsets.only(bottom: 10),
      onTap: onTap,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          if (showStudent && st != null) ...[Av(st.name, size: 40), const SizedBox(width: 10)] else ...[IconBox(icon, C.amber), const SizedBox(width: 10)],
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(showStudent ? (st?.name ?? 'Unknown') : '${l.type} leave', style: const TextStyle(fontWeight: FontWeight.w700)),
              Text(showStudent ? 'Grade ${st?.section} · ${l.type}' : 'Sent ${agoText(l.at)}', style: const TextStyle(fontSize: 12, color: C.muted)),
            ]),
          ),
          leavePill(l.status),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          const Icon(Icons.date_range_rounded, size: 16, color: C.primary2),
          const SizedBox(width: 6),
          Text(leaveRange(l), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
          const SizedBox(width: 8),
          Text('· ${l.days} day${l.days > 1 ? 's' : ''}', style: const TextStyle(fontSize: 12, color: C.muted)),
        ]),
        const SizedBox(height: 8),
        Text(l.reason, style: const TextStyle(color: C.muted, height: 1.4)),
        if (l.decidedBy != null) ...[
          const SizedBox(height: 8),
          Text('${l.status == LeaveStatus.approved ? 'Approved' : 'Declined'} by ${l.decidedBy}${l.note != null ? ' — "${l.note}"' : ''}', style: TextStyle(fontSize: 12, color: l.status == LeaveStatus.approved ? C.green : C.red)),
        ],
        if (onTap != null) const Padding(padding: EdgeInsets.only(top: 8), child: Text('Tap to cancel', style: TextStyle(fontSize: 11, color: C.dim))),
        if (actions != null) ...[const SizedBox(height: 12), actions!],
      ]),
    );
  }
}

/// School days (Monday to Friday) from [a] to [b], both included.
int schoolDays(DateTime a, DateTime b) {
  var n = 0;
  for (var d = DateTime(a.year, a.month, a.day); !d.isAfter(b); d = DateTime(d.year, d.month, d.day + 1)) {
    if (d.weekday <= DateTime.friday) n++;
  }
  return n;
}

class LeaveFormScreen extends StatefulWidget {
  const LeaveFormScreen(this.sid, {super.key});
  final String sid;
  @override
  State<LeaveFormScreen> createState() => _LeaveFormScreenState();
}

class _LeaveFormScreenState extends State<LeaveFormScreen> {
  final _form = GlobalKey<FormState>();
  final _reason = TextEditingController();
  String _type = 'Sick';
  late DateTime _from = DateUtils.dateOnly(DateTime.now()), _to = _from;

  Future<DateTime?> _pick(DateTime init, DateTime first) => showDatePicker(context: context, initialDate: init.isBefore(first) ? first : init, firstDate: first, lastDate: DateTime.now().add(const Duration(days: 120)));

  @override
  Widget build(BuildContext context) {
    final s = AppStore.of(context);
    final st = s.student(widget.sid)!;
    final days = schoolDays(_from, _to);
    return Scaffold(
      appBar: const Header('New Leave Request'),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 24), children: [
          Tile(leading: Av(st.name, size: 40), title: st.name, subtitle: 'Grade ${st.section} · ${st.studentNo}'),
          const SizedBox(height: 4),
          const FieldLabel('Type'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (t, i) in [('Sick', Icons.sick_rounded), ('Family', Icons.family_restroom_rounded), ('Travel', Icons.flight_rounded), ('Other', Icons.event_note_rounded)])
              ChoiceChip(
                selected: _type == t,
                onSelected: (_) => setState(() => _type = t),
                avatar: Icon(i, size: 16, color: _type == t ? Colors.white : C.muted),
                label: Text(t),
                showCheckmark: false,
                selectedColor: C.primary,
                backgroundColor: C.surface,
                side: BorderSide(color: _type == t ? C.primary : C.border),
                labelStyle: TextStyle(color: _type == t ? Colors.white : C.muted, fontWeight: FontWeight.w600, fontSize: 12),
              ),
          ]),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(
              child: AppField(
                label: 'From',
                readOnly: true,
                controller: TextEditingController(text: fmtDate(_from)),
                suffix: const Icon(Icons.calendar_today_rounded, size: 18),
                onTap: () async {
                  final d = await _pick(_from, DateUtils.dateOnly(DateTime.now()));
                  if (d == null) return;
                  setState(() {
                    _from = d;
                    if (_to.isBefore(d)) _to = d;
                  });
                },
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: AppField(
                label: 'To',
                readOnly: true,
                controller: TextEditingController(text: fmtDate(_to)),
                suffix: const Icon(Icons.calendar_today_rounded, size: 18),
                onTap: () async {
                  final d = await _pick(_to, _from);
                  if (d != null) setState(() => _to = d);
                },
              ),
            ),
          ]),
          Text(days == 0 ? 'No school on ${_from == _to ? 'this day' : 'these days'} (weekend)' : '$days day${days > 1 ? 's' : ''} of school', style: const TextStyle(fontSize: 12, color: C.primary2, fontWeight: FontWeight.w600)),
          const SizedBox(height: 14),
          AppField(label: 'Reason', controller: _reason, hint: 'Tell the teacher why ${st.name.split(' ').first} will be absent...', maxLines: 4, validator: (v) => (v ?? '').trim().length < 5 ? 'Please give a short reason' : null),
          AppCard(
            child: const Row(children: [
              Icon(Icons.info_outline_rounded, color: C.primary2),
              SizedBox(width: 10),
              Expanded(child: Text('The class teacher and school office are notified instantly. You will get a notification when it is approved.', style: TextStyle(fontSize: 12, color: C.muted))),
            ]),
          ),
          const SizedBox(height: 18),
          PrimaryButton('Submit Request', icon: Icons.send_rounded, onPressed: () {
            if (!_form.currentState!.validate()) return;
            s.requestLeave(st.id, _from, _to, _type, _reason.text.trim());
            Navigator.pop(context);
            snack(context, 'Request sent to the class teacher');
          }),
        ]),
      ),
    );
  }
}
