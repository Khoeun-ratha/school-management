import 'package:flutter/material.dart';

import '../app/shell.dart';
import '../data/models.dart';
import '../data/store.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'admin.dart';
import 'auth.dart';
import 'leave.dart';
import 'parent.dart';
import 'student.dart';
import 'teacher.dart';

// ----------------------------------------------------------- Notifications --
class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final s = AppStore.of(context);
    final list = s.myNotifs;
    final today = list.where((n) => DateTime.now().difference(n.at).inHours < 24).toList();
    final earlier = list.where((n) => DateTime.now().difference(n.at).inHours >= 24).toList();
    Widget item(AppNotif n) => Tile(
          key: ValueKey(n.id),
          leading: IconBox(n.icon, n.color),
          title: n.title,
          subtitle: n.body,
          highlight: !n.read,
          trailing: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(timeAgo(n.at), style: const TextStyle(fontSize: 11, color: C.dim)),
            if (!n.read) ...[const SizedBox(height: 6), Container(width: 8, height: 8, decoration: const BoxDecoration(color: C.primary2, shape: BoxShape.circle))],
          ]),
          onTap: () {
            s.readNotif(n);
            openLink(context, n.link);
          },
        );
    return Scaffold(
      appBar: Header('Notifications', actions: [if (s.unreadNotifs > 0) TextButton(onPressed: s.markAllRead, child: const Text('Mark all read', style: TextStyle(color: C.primary2, fontSize: 13)))]),
      body: list.isEmpty
          ? const EmptyState(Icons.notifications_off_outlined, 'No notifications yet')
          : ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
              if (today.isNotEmpty) ...[const SectionTitle('Today', top: 4), ...today.map(item)],
              if (earlier.isNotEmpty) ...[const SectionTitle('Earlier'), ...earlier.map(item)],
            ]),
    );
  }
}

// ---------------------------------------------------------------- Messages --
class MessagesScreen extends StatefulWidget {
  const MessagesScreen({super.key});
  @override
  State<MessagesScreen> createState() => _MessagesScreenState();
}

class _MessagesScreenState extends State<MessagesScreen> {
  String _q = '';
  @override
  Widget build(BuildContext context) {
    final s = AppStore.of(context);
    final me = s.myId!;
    final threads = s.threadsOf(me).where((t) {
      final other = s.person(t.members.firstWhere((m) => m != me));
      return _q.isEmpty || (other?.name.toLowerCase().contains(_q.toLowerCase()) ?? false);
    }).toList();
    return Scaffold(
      appBar: Header('Messages', actions: [CircleBtn(Icons.edit_square, color: C.primary2, onTap: () => _newChat(context))]),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: TextField(onChanged: (v) => setState(() => _q = v), style: const TextStyle(fontSize: 14), decoration: const InputDecoration(hintText: 'Search conversations...', prefixIcon: Icon(Icons.search_rounded, size: 20), contentPadding: EdgeInsets.symmetric(vertical: 12))),
        ),
        Expanded(
          child: threads.isEmpty
              ? const EmptyState(Icons.forum_outlined, 'No conversations yet.\nTap the pencil to start one.')
              : ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
                  for (final t in threads)
                    () {
                      final other = s.person(t.members.firstWhere((m) => m != me))!;
                      final unread = s.unreadIn(t, me);
                      final last = t.messages.isEmpty ? null : t.messages.last;
                      final typing = s.typing.contains(t.id);
                      return Tile(
                        key: ValueKey(t.id),
                        leading: Av(other.name, size: 46, online: other.online),
                        title: other.display,
                        titleWidget: Row(children: [
                          Expanded(child: Text(other.display, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700))),
                          if (last != null) Text(timeAgo(last.at), style: TextStyle(fontSize: 11, color: unread > 0 ? C.primary2 : C.dim)),
                        ]),
                        subtitle: typing ? 'typing…' : (last == null ? other.subtitle : '${last.from == me ? 'You: ' : ''}${last.text}'),
                        subtitleColor: typing ? C.green : (unread > 0 ? C.text : null),
                        highlight: unread > 0,
                        trailing: unread > 0 ? CircleAvatar(radius: 10, backgroundColor: C.primary, child: Text('$unread', style: const TextStyle(fontSize: 10, color: Colors.white, fontWeight: FontWeight.w700))) : null,
                        onTap: () => push(context, ChatScreen(t.id)),
                      );
                    }(),
                ]),
        ),
      ]),
    );
  }

  void _newChat(BuildContext context) {
    final s = AppStore.read(context);
    final me = s.myId!;
    final ids = <String>[
      if (s.role != Role.admin) 'a1',
      ...switch (s.role!) {
        Role.parent || Role.student => {for (final c in s.sectionClasses(s.myChild.section)) c.teacherId}.toList(),
        Role.teacher => [for (final st in s.classStudents('c1')) st.guardianId, ...s.teachers.map((t) => t.id).where((t) => t != me)],
        Role.admin => [...s.teachers.map((t) => t.id), ...s.parents.take(6).map((p) => p.id)],
      },
    ];
    showAppSheet(
      context,
      (c) => ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(c).size.height * .7),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('New Message', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          Flexible(
            child: ListView(shrinkWrap: true, children: [
              for (final id in ids)
                () {
                  final p = s.person(id)!;
                  return Tile(
                    leading: Av(p.name, size: 40, online: p.online),
                    title: p.display,
                    subtitle: '${p.kind} · ${p.subtitle}',
                    onTap: () {
                      Navigator.pop(c);
                      push(context, ChatScreen(s.openThread(me, id)));
                    },
                  );
                }(),
            ]),
          ),
        ]),
      ),
    );
  }
}

class ChatScreen extends StatefulWidget {
  const ChatScreen(this.tid, {super.key});
  final String tid;
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _c = TextEditingController();
  int _seen = -1;

  void _send(AppStore s, [String? text]) {
    final t = (text ?? _c.text).trim();
    if (t.isEmpty) return;
    s.send(widget.tid, t);
    _c.clear();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStore.of(context);
    final me = s.myId!;
    final t = s.threads.firstWhere((x) => x.id == widget.tid);
    final other = s.person(t.members.firstWhere((m) => m != me))!;
    final typing = s.typing.contains(t.id);
    if (_seen != t.messages.length) {
      _seen = t.messages.length;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && s.unreadIn(t, me) > 0) s.markThreadRead(me, t.id);
      });
    }
    final msgs = t.messages.reversed.toList();
    return Scaffold(
      appBar: Header(
        other.display,
        subtitle: typing ? 'typing…' : (other.online ? 'Online' : other.kind),
        actions: [
          CircleBtn(Icons.call_outlined, onTap: () => snack(context, 'Calling ${other.display}…', icon: Icons.call_rounded)),
        ],
      ),
      body: Column(children: [
        Expanded(
          child: ListView.builder(
            reverse: true,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            itemCount: msgs.length + (typing ? 1 : 0) + 1,
            itemBuilder: (_, i) {
              if (typing && i == 0) return const _Typing();
              final idx = i - (typing ? 1 : 0);
              if (idx == msgs.length) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: Column(children: [
                    Av(other.name, size: 64, online: other.online),
                    const SizedBox(height: 8),
                    Text(other.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text('${other.kind} · ${other.subtitle}', style: const TextStyle(fontSize: 12, color: C.muted)),
                  ]),
                );
              }
              final m = msgs[idx];
              final mine = m.from == me;
              return Align(
                alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                child: TweenAnimationBuilder<double>(
                  key: ValueKey(m.at.microsecondsSinceEpoch),
                  tween: Tween(begin: 0, end: 1),
                  duration: const Duration(milliseconds: 250),
                  builder: (_, v, child) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 10 * (1 - v)), child: child)),
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    padding: const EdgeInsets.fromLTRB(13, 10, 13, 8),
                    constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * .74),
                    decoration: BoxDecoration(
                      color: mine ? C.primary : C.surface,
                      border: mine ? null : Border.all(color: C.border),
                      borderRadius: BorderRadius.only(topLeft: const Radius.circular(16), topRight: const Radius.circular(16), bottomLeft: Radius.circular(mine ? 16 : 4), bottomRight: Radius.circular(mine ? 4 : 16)),
                    ),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Text(m.text, style: const TextStyle(fontSize: 14, height: 1.35)),
                      const SizedBox(height: 3),
                      Text(fmtClock(m.at), style: TextStyle(fontSize: 10, color: mine ? Colors.white70 : C.dim)),
                    ]),
                  ),
                ),
              );
            },
          ),
        ),
        SizedBox(
          height: 40,
          child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), children: [
            for (final q in ['Thank you!', 'Noted 👍', 'Can we schedule a call?', 'See you at the meeting'])
              Padding(
                padding: const EdgeInsets.only(right: 8, bottom: 6),
                child: ActionChip(label: Text(q, style: const TextStyle(fontSize: 12)), backgroundColor: C.surface, side: const BorderSide(color: C.border), onPressed: () => _send(s, q)),
              ),
          ]),
        ),
        Container(
          padding: EdgeInsets.fromLTRB(12, 8, 12, 12 + MediaQuery.of(context).padding.bottom),
          decoration: const BoxDecoration(color: C.bg2, border: Border(top: BorderSide(color: C.border))),
          child: Row(children: [
            CircleBtn(Icons.add_rounded, onTap: () => snack(context, 'Attachments are UI only in this demo', icon: Icons.attach_file_rounded, color: C.primary2)),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _c,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _send(s),
                style: const TextStyle(fontSize: 14),
                decoration: InputDecoration(
                  hintText: 'Type a message...',
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: const BorderSide(color: C.border)),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: const BorderSide(color: C.border)),
                  focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: const BorderSide(color: C.primary)),
                ),
              ),
            ),
            const SizedBox(width: 8),
            CircleBtn(Icons.send_rounded, bg: C.primary, color: Colors.white, onTap: () => _send(s)),
          ]),
        ),
      ]),
    );
  }
}

class _Typing extends StatefulWidget {
  const _Typing();
  @override
  State<_Typing> createState() => _TypingState();
}

class _TypingState extends State<_Typing> with SingleTickerProviderStateMixin {
  late final _a = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..repeat();
  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerLeft,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(color: C.surface, border: Border.all(color: C.border), borderRadius: BorderRadius.circular(16)),
          child: AnimatedBuilder(
            animation: _a,
            builder: (_, _) => Row(mainAxisSize: MainAxisSize.min, children: [
              for (var i = 0; i < 3; i++)
                Container(
                  width: 7,
                  height: 7,
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  decoration: BoxDecoration(shape: BoxShape.circle, color: C.muted.withValues(alpha: .3 + .7 * (((_a.value * 3 - i) % 3) < 1 ? 1 - ((_a.value * 3 - i) % 1) : 0))),
                ),
            ]),
          ),
        ),
      );
}

// -------------------------------------------------------------------- Menu --
class MenuScreen extends StatelessWidget {
  const MenuScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final s = AppStore.of(context);
    final me = s.me;
    final role = s.role!;
    Widget row(IconData i, Color c, String t, VoidCallback onTap, {String? sub, Widget? trailing}) => Tile(
          leading: IconBox(i, c),
          title: t,
          subtitle: sub,
          trailing: trailing ?? const Icon(Icons.chevron_right_rounded, color: C.dim),
          onTap: onTap,
        );
    Widget toggle(IconData i, Color c, String t, String sub, bool v, ValueChanged<bool> onChanged) => Tile(
          leading: IconBox(i, c),
          title: t,
          subtitle: sub,
          trailing: Switch(value: v, onChanged: onChanged),
          onTap: () => onChanged(!v),
        );
    return Scaffold(
      appBar: Header(role == Role.admin ? 'Settings' : 'Menu'),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
        AppCard(
          onTap: () => push(context, const ProfileScreen()),
          child: Row(children: [
            Av(me.name, size: 56, online: true),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(me.display, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                Text(s.account?.email ?? me.subtitle, style: const TextStyle(fontSize: 12, color: C.muted)),
                const SizedBox(height: 6),
                Pill(role.label, C.primary2),
              ]),
            ),
            CircleBtn(Icons.qr_code_2_rounded, onTap: () => _idCard(context)),
          ]),
        ),
        const SectionTitle('Shortcuts'),
        ...switch (role) {
          Role.admin => [
              row(Icons.insights_rounded, C.teal, 'Reports & Analytics', () => push(context, const ReportsScreen())),
              row(Icons.campaign_rounded, C.purple, 'Announcements', () => push(context, const AnnouncementsScreen())),
              row(Icons.event_rounded, C.red, 'Events & Calendar', () => push(context, const EventsScreen())),
              row(Icons.forum_rounded, C.primary2, 'Messages', () => push(context, const MessagesScreen()), trailing: s.unreadMsgs > 0 ? Pill('${s.unreadMsgs} new', C.red) : null),
              row(Icons.timeline_rounded, C.green, 'Activity Feed', () => push(context, const ActivityScreen())),
              row(Icons.event_busy_rounded, C.amber, 'Leave Requests', () => push(context, const LeaveRequestsScreen()), trailing: s.pendingLeaves.isNotEmpty ? Pill('${s.pendingLeaves.length} pending', C.amber) : null),
            ],
          Role.teacher => [
              row(Icons.assignment_rounded, C.purple, 'Assignments', () => push(context, const AssignmentsScreen())),
              row(Icons.menu_book_rounded, C.amber, 'Gradebook', () => push(context, const GradebookScreen())),
              row(Icons.fact_check_rounded, C.primary2, 'Take Attendance', () => push(context, const AttendanceScreen())),
              row(Icons.event_busy_rounded, C.amber, 'Leave Requests', () => push(context, const LeaveRequestsScreen())),
              row(Icons.campaign_rounded, C.purple, 'Announcements', () => push(context, const AnnouncementsScreen())),
              row(Icons.event_rounded, C.red, 'Events & Calendar', () => push(context, const EventsScreen())),
            ],
          Role.student => [
              row(Icons.forum_rounded, C.primary2, 'Messages', () => push(context, const MessagesScreen()), trailing: s.unreadMsgs > 0 ? Pill('${s.unreadMsgs} new', C.red) : null),
              row(Icons.fact_check_rounded, C.green, 'My Attendance', () => push(context, const AttendanceHistoryScreen('s1'))),
              row(Icons.description_rounded, C.primary2, 'Report Card', () => push(context, const ReportCardScreen('s1'))),
              row(Icons.event_busy_rounded, C.amber, 'My Leave Requests', () => push(context, const LeaveRequestsScreen())),
              row(Icons.campaign_rounded, C.purple, 'Announcements', () => push(context, const AnnouncementsScreen())),
              row(Icons.event_rounded, C.red, 'Events & Calendar', () => push(context, const EventsScreen())),
            ],
          Role.parent => [
              row(Icons.person_rounded, C.primary2, "Child's Profile", () => push(context, StudentProfileScreen(s.myChild.id, canEdit: false))),
              row(Icons.description_rounded, C.green, 'Report Card', () => push(context, ReportCardScreen(s.myChild.id))),
              row(Icons.event_busy_rounded, C.amber, 'Leave Requests', () => push(context, const LeaveRequestsScreen())),
              row(Icons.calendar_month_rounded, C.purple, 'Timetable', () => push(context, const TimetableScreen())),
              row(Icons.campaign_rounded, C.purple, 'Announcements', () => push(context, const AnnouncementsScreen())),
              row(Icons.event_rounded, C.red, 'Events & Calendar', () => push(context, const EventsScreen())),
            ],
        },
        const SectionTitle('Account'),
        row(Icons.person_rounded, C.primary2, 'My Profile', () => push(context, const ProfileScreen()), sub: 'Contact details'),
        row(Icons.lock_rounded, C.teal, 'Change Password', () => showChangePassword(context)),
        const SectionTitle('Preferences'),
        if (s.online)
          row(Icons.cloud_done_rounded, s.syncError == null ? C.green : C.red, 'School server', () => s.sync(), sub: s.syncError ?? 'Live · ${s.server} · tap to refresh')
        else
          toggle(Icons.bolt_rounded, C.amber, 'Live updates', 'Simulate other users acting in real time', s.liveSim, (v) => s.setSetting(live: v)),
        toggle(Icons.notifications_active_rounded, C.primary2, 'Push notifications', 'In-app banners for new events', s.push, (v) => s.setSetting(pushOn: v)),
        toggle(Icons.mail_rounded, C.teal, 'Email digest', 'Daily summary by email', s.emailDigest, (v) => s.setSetting(email: v)),
        row(Icons.language_rounded, C.purple, 'Language', () => _language(context), sub: 'English'),
        const SectionTitle('Demo'),
        if (!s.online) row(Icons.swap_horiz_rounded, C.green, 'Switch role', () => _switchRole(context), sub: 'See the same live data as another user'),
        row(Icons.help_outline_rounded, C.muted, 'Help & Support', () => snack(context, 'Support: support@educonnect.edu', icon: Icons.support_agent_rounded, color: C.primary2)),
        const SizedBox(height: 8),
        PrimaryButton('Log Out', icon: Icons.logout_rounded, color: C.red, outlined: true, onPressed: () async {
          if (await confirmSheet(context, 'Log out?', 'You will need to sign in again to access your dashboard.', 'Log Out', danger: true)) {
            if (!context.mounted) return;
            Navigator.of(context).pushAndRemoveUntil(fadeRoute(const LoginScreen()), (_) => false);
            s.logout();
          }
        }),
        const SizedBox(height: 16),
        const Center(child: Text('EduConnect v1.0.0 · UI prototype', style: TextStyle(fontSize: 11, color: C.dim))),
      ]),
    );
  }

  void _switchRole(BuildContext context) {
    final s = AppStore.read(context);
    showAppSheet(
      context,
      (c) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Switch role', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        const Text('Try: as Teacher mark Michael absent, then switch to Parent to see the live alert.', style: TextStyle(fontSize: 12, color: C.muted)),
        const SizedBox(height: 14),
        for (final r in Role.values)
          Tile(
            leading: IconBox(r.icon, C.primary2),
            title: r.label,
            subtitle: s.person(AppStore.roleUser[r]!)!.name,
            highlight: r == s.role,
            trailing: r == s.role ? const Pill('Current', C.primary2) : const Icon(Icons.chevron_right_rounded, color: C.dim),
            onTap: () {
              Navigator.pop(c);
              if (r != s.role) enterApp(context, r);
            },
          ),
      ]),
    );
  }

  void _language(BuildContext context) => showAppSheet(
        context,
        (c) => Column(mainAxisSize: MainAxisSize.min, children: [
          for (final l in ['English', 'ភាសាខ្មែរ (Khmer)', 'Français', '中文'])
            Tile(
              title: l,
              trailing: l == 'English' ? const Icon(Icons.check_rounded, color: C.primary2) : null,
              onTap: () {
                Navigator.pop(c);
                if (l != 'English') snack(context, 'Translations are coming soon', icon: Icons.translate_rounded, color: C.primary2);
              },
            ),
        ]),
      );

  void _idCard(BuildContext context) {
    final s = AppStore.read(context);
    final me = s.me;
    showAppSheet(
      context,
      (c) => Column(mainAxisSize: MainAxisSize.min, children: [
        AppCard(
          gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [C.primary, Color(0xFF1452D6)]),
          child: Column(children: [
            const Row(children: [Icon(Icons.school_rounded), SizedBox(width: 8), Text('EduConnect Academy', style: TextStyle(fontWeight: FontWeight.w800)), Spacer(), Text('ID CARD', style: TextStyle(fontSize: 11, color: Colors.white70, letterSpacing: 1))]),
            const SizedBox(height: 16),
            Row(children: [
              Av(me.name, size: 64, square: true),
              const SizedBox(width: 14),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(me.name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)), Text(me.kind, style: const TextStyle(color: Colors.white70)), Text(me.id.toUpperCase(), style: const TextStyle(fontSize: 12, color: Colors.white70))])),
              Container(padding: const EdgeInsets.all(6), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)), child: const Icon(Icons.qr_code_2_rounded, size: 56, color: Colors.black)),
            ]),
          ]),
        ),
        const SizedBox(height: 14),
        const Text('Show this at the school gate to check in.', style: TextStyle(color: C.muted, fontSize: 12)),
      ]),
    );
  }
}

// ----------------------------------------------------------- Announcements --
class AnnouncementsScreen extends StatelessWidget {
  const AnnouncementsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final s = AppStore.of(context);
    final list = s.announcementsFor(s.role!);
    const audLabel = {'all': ('Everyone', C.primary2), 'teacher': ('Teachers', C.amber), 'student': ('Students', C.green), 'parent': ('Parents', C.purple)};
    return Scaffold(
      appBar: const Header('Announcements'),
      floatingActionButton: s.role == Role.admin || s.role == Role.teacher
          ? FloatingActionButton.extended(heroTag: null, backgroundColor: C.primary, foregroundColor: Colors.white, onPressed: () => push(context, const ComposeAnnouncementScreen()), icon: const Icon(Icons.campaign_rounded), label: const Text('New', style: TextStyle(fontWeight: FontWeight.w700)))
          : null,
      body: list.isEmpty
          ? const EmptyState(Icons.campaign_outlined, 'No announcements')
          : ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 90), children: [
              for (final a in list)
                AppCard(
                  key: ValueKey(a.id),
                  margin: const EdgeInsets.only(bottom: 10),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      const IconBox(Icons.campaign_rounded, C.purple, size: 34, radius: 10),
                      const SizedBox(width: 10),
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(a.author, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)), Text(agoText(a.at), style: const TextStyle(fontSize: 11, color: C.dim))])),
                      Pill(audLabel[a.audience]!.$1, audLabel[a.audience]!.$2),
                      if (s.role == Role.admin || a.author == s.me.display)
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.delete_outline_rounded, size: 20, color: C.dim),
                          onPressed: () async {
                            if (await confirmSheet(context, 'Delete announcement?', '"${a.title}" will be removed for everyone.', 'Delete', danger: true)) {
                              s.deleteAnnouncement(a.id);
                              if (context.mounted) snack(context, 'Announcement deleted', icon: Icons.delete_rounded, color: C.red);
                            }
                          },
                        ),
                    ]),
                    const SizedBox(height: 12),
                    Text(a.title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                    const SizedBox(height: 4),
                    Text(a.body, style: const TextStyle(color: C.muted, height: 1.45)),
                  ]),
                ),
            ]),
    );
  }
}

// ------------------------------------------------------------------ Events --
class EventsScreen extends StatelessWidget {
  const EventsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final s = AppStore.of(context);
    return Scaffold(
      appBar: const Header('Events & Calendar'),
      floatingActionButton: s.role == Role.admin
          ? FloatingActionButton.extended(heroTag: null, backgroundColor: C.primary, foregroundColor: Colors.white, onPressed: () => push(context, const AddEventScreen()), icon: const Icon(Icons.add_rounded), label: const Text('Add Event', style: TextStyle(fontWeight: FontWeight.w700)))
          : null,
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 90), children: [
        _MonthStrip(events: s.events),
        const SectionTitle('Upcoming'),
        for (final e in s.events) EventTile(e),
      ]),
    );
  }
}

class _MonthStrip extends StatelessWidget {
  const _MonthStrip({required this.events});
  final List<SchoolEvent> events;
  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final first = DateTime(now.year, now.month, 1);
    final days = DateTime(now.year, now.month + 1, 0).day;
    final lead = first.weekday - 1;
    final marked = {for (final e in events) if (e.date.month == now.month && e.date.year == now.year) e.date.day};
    return AppCard(
      child: Column(children: [
        Row(children: [
          Text(const ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'][now.month - 1], style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          const SizedBox(width: 6),
          Text('${now.year}', style: const TextStyle(color: C.muted)),
        ]),
        const SizedBox(height: 12),
        Row(children: [for (final w in weekdays) Expanded(child: Text(w.substring(0, 2), textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, color: C.dim)))]),
        const SizedBox(height: 6),
        GridView.count(
          crossAxisCount: 7,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            for (var i = 0; i < lead; i++) const SizedBox(),
            for (var d = 1; d <= days; d++)
              Container(
                margin: const EdgeInsets.all(3),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: d == now.day ? C.primary : (marked.contains(d) ? C.soft(C.purple) : null),
                  shape: BoxShape.circle,
                ),
                child: Text('$d', style: TextStyle(fontSize: 12, fontWeight: d == now.day || marked.contains(d) ? FontWeight.w800 : FontWeight.w400, color: d == now.day ? Colors.white : (marked.contains(d) ? C.purple : C.text))),
              ),
          ],
        ),
      ]),
    );
  }
}

class EventTile extends StatelessWidget {
  const EventTile(this.e, {super.key});
  final SchoolEvent e;
  @override
  Widget build(BuildContext context) {
    final color = switch (e.type) { 'Exam' => C.red, 'Holiday' => C.green, 'Meeting' => C.amber, _ => C.purple };
    return Tile(
      leading: Container(
        width: 48,
        height: 52,
        decoration: BoxDecoration(color: C.soft(color), borderRadius: BorderRadius.circular(12)),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text(fmtDate(e.date, short: true).split(' ').first.toUpperCase(), style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: color)),
          Text('${e.date.day}', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: color)),
        ]),
      ),
      title: e.title,
      subtitle: '${e.time} · ${e.place}',
      trailing: Pill(e.type, color),
      onTap: () => _details(context, color),
    );
  }

  void _details(BuildContext context, Color color) {
    final s = AppStore.read(context);
    showAppSheet(
      context,
      (c) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [Pill(e.type, color), const Spacer(), Text(dueText(e.date).replaceFirst('Due', 'Starts').replaceFirst('Overdue by', 'Ended'), style: const TextStyle(fontSize: 12, color: C.muted))]),
        const SizedBox(height: 10),
        Text(e.title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
        const SizedBox(height: 12),
        KV(icon: Icons.calendar_today_rounded, color: C.primary2, label: 'Date', value: '${weekdays[e.date.weekday - 1]}, ${fmtDate(e.date)}'),
        KV(icon: Icons.schedule_rounded, color: C.amber, label: 'Time', value: e.time),
        KV(icon: Icons.location_on_rounded, color: C.red, label: 'Location', value: e.place),
        const SizedBox(height: 14),
        PrimaryButton('Add to my calendar', icon: Icons.event_available_rounded, onPressed: () {
          Navigator.pop(c);
          snack(context, '"${e.title}" added to your calendar', icon: Icons.event_available_rounded);
        }),
        if (s.role == Role.admin) ...[
          const SizedBox(height: 10),
          PrimaryButton('Cancel event', outlined: true, icon: Icons.delete_outline_rounded, onPressed: () {
            Navigator.pop(c);
            s.deleteEvent(e.id);
            snack(context, 'Event cancelled', icon: Icons.event_busy_rounded, color: C.red);
          }),
        ],
      ]),
    );
  }
}

class AddEventScreen extends StatefulWidget {
  const AddEventScreen({super.key});
  @override
  State<AddEventScreen> createState() => _AddEventScreenState();
}

class _AddEventScreenState extends State<AddEventScreen> {
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController(), _place = TextEditingController();
  DateTime _date = DateTime.now().add(const Duration(days: 7));
  TimeOfDay _time = const TimeOfDay(hour: 9, minute: 0);
  String _type = 'Event';
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const Header('Add Event'),
        body: Form(
          key: _form,
          child: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 24), children: [
            AppField(label: 'Title', controller: _title, hint: 'e.g. Sports Day', validator: (v) => (v ?? '').trim().isEmpty ? 'Required' : null),
            AppDropdown<String>(label: 'Type', value: _type, items: const [('Event', 'Event'), ('Exam', 'Exam'), ('Meeting', 'Meeting'), ('Holiday', 'Holiday')], onChanged: (v) => setState(() => _type = v)),
            Row(children: [
              Expanded(
                child: AppField(
                  label: 'Date',
                  readOnly: true,
                  controller: TextEditingController(text: fmtDate(_date)),
                  suffix: const Icon(Icons.calendar_today_rounded, size: 18),
                  onTap: () async {
                    final d = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 365)));
                    if (d != null) setState(() => _date = d);
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AppField(
                  label: 'Time',
                  readOnly: true,
                  controller: TextEditingController(text: fmtMin(_time.hour * 60 + _time.minute)),
                  suffix: const Icon(Icons.schedule_rounded, size: 18),
                  onTap: () async {
                    final t = await showTimePicker(context: context, initialTime: _time);
                    if (t != null) setState(() => _time = t);
                  },
                ),
              ),
            ]),
            AppField(label: 'Location', controller: _place, hint: 'e.g. Main Hall', icon: Icons.location_on_outlined, validator: (v) => (v ?? '').trim().isEmpty ? 'Required' : null),
            const SizedBox(height: 6),
            PrimaryButton('Create & Notify Everyone', icon: Icons.event_available_rounded, onPressed: () {
              if (!_form.currentState!.validate()) return;
              final s = AppStore.read(context);
              s.addEvent(SchoolEvent(id: s.newEventId(), title: _title.text.trim(), date: _date, time: fmtMin(_time.hour * 60 + _time.minute), place: _place.text.trim(), type: _type));
              Navigator.pop(context);
              snack(context, 'Event created');
            }),
          ]),
        ),
      );
}


// ----------------------------------------------------------------- Profile --
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _form = GlobalKey<FormState>();
  late final AppStore _s = AppStore.read(context);
  late final _phone = TextEditingController(text: _s.contactOf(_s.myId!).phone);
  late final _email = TextEditingController(text: _s.contactOf(_s.myId!).email);
  bool _dirty = false;

  @override
  Widget build(BuildContext context) {
    final s = AppStore.of(context);
    final me = s.me;
    return Scaffold(
      appBar: const Header('My Profile'),
      body: Form(
        key: _form,
        onChanged: () => setState(() => _dirty = true),
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 24), children: [
          Center(
            child: Stack(children: [
              Av(me.name, size: 96, online: true),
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
          const SizedBox(height: 12),
          Text(me.name, textAlign: TextAlign.center, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          Text('${me.kind} · ${me.subtitle}', textAlign: TextAlign.center, style: const TextStyle(color: C.muted, fontSize: 13)),
          const SizedBox(height: 22),
          AppField(label: 'User ID', readOnly: true, controller: TextEditingController(text: me.id.toUpperCase()), icon: Icons.badge_outlined),
          AppField(label: 'Phone', controller: _phone, icon: Icons.call_outlined, keyboard: TextInputType.phone, validator: (v) => (v ?? '').replaceAll(RegExp(r'\D'), '').length < 7 ? 'Enter a valid phone number' : null),
          AppField(label: 'Email', controller: _email, icon: Icons.mail_outline_rounded, keyboard: TextInputType.emailAddress, validator: (v) => RegExp(r'^\S+@\S+\.\S+$').hasMatch(v ?? '') ? null : 'Enter a valid email'),
          const SizedBox(height: 6),
          PrimaryButton('Save Changes', icon: Icons.save_rounded, onPressed: _dirty
              ? () {
                  if (!_form.currentState!.validate()) return;
                  s.updateProfile(_phone.text.trim(), _email.text.trim());
                  setState(() => _dirty = false);
                  snack(context, 'Profile updated');
                }
              : null),
          const SizedBox(height: 10),
          PrimaryButton('Change Password', outlined: true, icon: Icons.lock_rounded, onPressed: () => showChangePassword(context)),
        ]),
      ),
    );
  }
}

void showChangePassword(BuildContext context) {
  final form = GlobalKey<FormState>();
  final cur = TextEditingController(), pw = TextEditingController();
  showAppSheet(
    context,
    (c) => Form(
      key: form,
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Change Password', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
        const SizedBox(height: 14),
        AppField(label: 'Current password', controller: cur, obscure: true, icon: Icons.lock_outline_rounded, validator: (v) => (v ?? '').length < 4 ? 'Enter your current password' : null),
        AppField(label: 'New password', controller: pw, obscure: true, icon: Icons.lock_reset_rounded, validator: (v) {
          if ((v ?? '').length < 8) return 'At least 8 characters';
          if (v == cur.text) return 'Must be different from the current password';
          return null;
        }),
        AppField(label: 'Confirm new password', obscure: true, icon: Icons.lock_reset_rounded, validator: (v) => v != pw.text ? 'Passwords do not match' : null),
        PrimaryButton('Update Password', onPressed: () {
          if (!form.currentState!.validate()) return;
          final st = AppStore.read(context);
          if (st.online) {
            st.changePasswordRemote(cur.text, pw.text).then((err) {
              if (!c.mounted) return;
              if (err != null) return snack(c, err, icon: Icons.error_outline_rounded, color: C.red);
              Navigator.pop(c);
              if (context.mounted) snack(context, 'Password changed · use it next time you log in');
            });
            return;
          }
          final err = st.changePassword(cur.text, pw.text);
          if (err != null) return snack(c, err, icon: Icons.error_outline_rounded, color: C.red);
          Navigator.pop(c);
          snack(context, 'Password changed · use it next time you log in');
        }),
      ]),
    ),
  );
}
