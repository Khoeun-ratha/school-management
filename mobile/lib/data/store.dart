import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config.dart';

import '../theme.dart';
import 'models.dart';
import 'remote.dart';

/// In-memory app state for the UI prototype.
///
/// Every action calls [notifyListeners], so every screen that reads the store
/// rebuilds instantly (real-time UI). A small simulator also produces live
/// events from "other users" (payments, submissions, presence, chat replies).
class AppStore extends ChangeNotifier {
  AppStore({this.server}) {
    _seed();
    _refreshOverdue();
    _sim = Timer.periodic(const Duration(seconds: 20), (_) => _simTick());
  }

  static AppStore of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<StoreScope>()!.notifier!;
  static AppStore read(BuildContext context) => context.getInheritedWidgetOfExactType<StoreScope>()!.notifier!;

  static const roleUser = {Role.admin: 'a1', Role.teacher: 't1', Role.student: 's1', Role.parent: 'p1'};

  final _rnd = Random();
  Timer? _sim;
  int _seq = 0;
  String _id(String p) => '$p${DateTime.now().microsecondsSinceEpoch}${_seq++}';

  // ------------------------------------------------------------- accounts --
  /// Demo sign-in accounts (one per role). Passwords can be changed in the app.
  final accounts = <Account>[
    Account(email: 'admin@educonnect.edu', password: 'admin123', role: Role.admin, name: 'Principal Smith'),
    Account(email: 'teacher@educonnect.edu', password: 'teacher123', role: Role.teacher, name: 'James Anderson'),
    Account(email: 'student@educonnect.edu', password: 'student123', role: Role.student, name: 'Michael Scott', loginId: 'STU-2024-0891'),
    Account(email: 'parent@educonnect.edu', password: 'parent123', role: Role.parent, name: 'David Scott'),
  ];
  Account? account; // signed-in account
  Account? lastAccount; // remembered for the demo fingerprint sign-in (offline demo data only)

  Account? findAccount(String id) {
    final k = id.trim().toLowerCase();
    return accounts.where((a) => a.email.toLowerCase() == k || a.loginId?.toLowerCase() == k).firstOrNull;
  }

  /// Returns null on success, otherwise an error message.
  String? signIn(String id, String password) {
    final a = findAccount(id);
    if (a == null) return 'No account found for this email or ID';
    if (a.password != password) return 'Incorrect password';
    account = a;
    lastAccount = a;
    role = a.role;
    notifyListeners();
    return null;
  }

  void signInAs(Account a) {
    account = a;
    lastAccount = a;
    role = a.role;
    notifyListeners();
  }

  /// Returns null on success, otherwise an error message.
  String? register({required String name, required String email, required String password, required Role role, String? loginId}) {
    if (findAccount(email) != null) return 'This email is already registered';
    if (loginId != null && loginId.isNotEmpty && findAccount(loginId) != null) return 'This ID is already registered';
    accounts.add(Account(email: email.trim(), password: password, role: role, name: name.trim(), loginId: (loginId?.isEmpty ?? true) ? null : loginId!.trim()));
    notifyListeners();
    return null;
  }

  void setPassword(String emailOrId, String password) {
    findAccount(emailOrId)?.password = password;
    notifyListeners();
  }

  /// Returns null on success, otherwise an error message.
  String? changePassword(String current, String next) {
    final a = account;
    if (a == null) return 'Not signed in';
    if (a.password != current) return 'Current password is incorrect';
    a.password = next;
    notifyListeners();
    return null;
  }

  // ---------------------------------------------------------------- state --
  Role? role;
  bool liveSim = true, push = true, emailDigest = false;
  final teachers = <Teacher>[];
  final students = <Student>[];
  final parents = <Parent>[];
  final classes = <SchoolClass>[];
  final attendance = <String, Map<String, Map<String, Att>>>{}; // date -> class -> student -> Att
  final grades = <String, Map<String, List<num?>>>{}; // student -> subject -> [term1, mid, term2]; null = not entered
  final _gradeEdits = <(String, String, int), num>{}; // typed by the teacher, not published yet
  final assignments = <Assignment>[];
  final fees = <Fee>[];
  final events = <SchoolEvent>[];
  final announcements = <Announcement>[];
  final threads = <ChatThread>[];
  final reads = <String, Map<String, DateTime>>{}; // user -> thread -> last read
  final notifications = <AppNotif>[];
  final activity = <Activity>[];
  final typing = <String>{}; // thread ids where the other side is typing
  final leaves = <LeaveRequest>[];
  final profiles = <String, ({String phone, String email})>{}; // editable contact info per user

  /// Toast feed: the app shell listens and shows a live banner.
  final toasts = StreamController<AppNotif>.broadcast();

  static const _demoSubjects = ['Mathematics', 'Biology', 'English', 'History', 'Chemistry'];
  static const _demoSections = ['9-A', '9-B', '10-A', '10-B', '11-A', '11-B', '12-A'];
  static List<String> subjects = List.of(_demoSubjects);
  static List<String> sections = List.of(_demoSections);

  @override
  void dispose() {
    remote?.stopLive();
    _syncTimer?.cancel();
    _sim?.cancel();
    toasts.close();
    super.dispose();
  }

  // ---------------------------------------------------------------- seed --
  void _seed() {
    DateTime ago(int min) => DateTime.now().subtract(Duration(minutes: min));
    DateTime dueIn(int d) {
      final n = DateTime.now().add(Duration(days: d));
      return DateTime(n.year, n.month, n.day, 23, 59);
    }

    teachers.addAll([
      Teacher(id: 't1', name: 'James Anderson', title: 'Mr.', subject: 'Mathematics', dept: 'Mathematics', position: 'Senior Mathematics', phone: '+1 (555) 201-3344', email: 'j.anderson@educonnect.edu', online: true, joined: DateTime(2016, 8, 15)),
      Teacher(id: 't2', name: 'Sarah Jenkins', title: 'Ms.', subject: 'Biology', dept: 'Science', position: 'Biological Sciences', phone: '+1 (555) 201-1180', email: 's.jenkins@educonnect.edu', online: true, joined: DateTime(2018, 1, 9)),
      Teacher(id: 't3', name: 'Elena Rodriguez', title: 'Mrs.', subject: 'English', dept: 'Languages', position: 'English Literature', phone: '+1 (555) 201-9021', email: 'e.rodriguez@educonnect.edu', joined: DateTime(2019, 8, 20)),
      Teacher(id: 't4', name: 'Robert Chan', title: 'Mr.', subject: 'History', dept: 'Humanities', position: 'History & Civics', phone: '+1 (555) 201-7765', email: 'r.chan@educonnect.edu', online: true, joined: DateTime(2015, 3, 2)),
      Teacher(id: 't5', name: 'Marcus Johnson', title: 'Dr.', subject: 'Chemistry', dept: 'Science', position: 'Senior Chemistry', phone: '+1 (555) 201-4410', email: 'm.johnson@educonnect.edu', status: 'leave', joined: DateTime(2012, 9, 1)),
      Teacher(id: 't6', name: 'Priya Natarajan', title: 'Ms.', subject: 'Computer Science', dept: 'Technology', position: 'ICT Coordinator', phone: '+1 (555) 201-6652', email: 'p.natarajan@educonnect.edu', online: true, joined: DateTime(2021, 1, 11)),
    ]);

    final raw = [
      ['Michael Scott', '10-A', 'Male', 'active', DateTime(2008, 3, 15)],
      ['Sarah Connor', '10-A', 'Female', 'active', DateTime(2008, 7, 2)],
      ['James Wilson', '10-A', 'Male', 'suspended', DateTime(2008, 1, 19)],
      ['Elena Gilbert', '10-A', 'Female', 'active', DateTime(2008, 6, 22)],
      ['Tyler Lockwood', '10-A', 'Male', 'leave', DateTime(2008, 11, 30)],
      ['Bonnie Bennett', '10-A', 'Female', 'active', DateTime(2008, 9, 12)],
      ['Ryan Howard', '10-A', 'Male', 'active', DateTime(2008, 4, 4)],
      ['Pam Beesly', '11-B', 'Female', 'active', DateTime(2007, 3, 25)],
      ['Jim Halpert', '11-B', 'Male', 'active', DateTime(2007, 10, 1)],
      ['Angela Martin', '11-B', 'Female', 'active', DateTime(2007, 6, 25)],
      ['Kevin Malone', '11-B', 'Male', 'active', DateTime(2007, 6, 1)],
      ['Erin Hannon', '11-B', 'Female', 'active', DateTime(2007, 5, 8)],
    ];
    final parentNames = ['David Scott', 'Kyle Connor', 'Linda Wilson', 'Grayson Gilbert', 'Carol Lockwood', 'Sheila Bennett', 'Helen Howard', 'Gerald Beesly', 'Betsy Halpert', 'Martha Martin', 'Paul Malone', 'Ned Hannon'];
    for (var i = 0; i < raw.length; i++) {
      final r = raw[i];
      final sid = 's${i + 1}', pid = 'p${i + 1}';
      students.add(Student(id: sid, name: r[0] as String, section: r[1] as String, gender: r[2] as String, status: r[3] as String, dob: r[4] as DateTime, guardianId: pid, studentNo: 'STU-2024-${(891 + i).toString().padLeft(4, '0')}', phone: '+1 (555) 30$i-${4567 + i * 13}'));
      parents.add(Parent(id: pid, name: parentNames[i], relation: i == 0 ? 'Father' : (i.isEven ? 'Mother' : 'Father'), childIds: [sid], phone: '+1 (555) 400-${1000 + i * 37}', occupation: i == 0 ? 'Regional Manager' : 'Professional', office: i == 0 ? 'Dunder Mifflin' : '—'));
    }
    students[1].address = '45 Cyberdyne Ave, LA 90012';
    students[1].blood = 'A Positive';
    students[4].allergies = 'Peanuts';

    int t(int h, int m) => h * 60 + m;
    classes.addAll([
      SchoolClass(id: 'c1', name: 'Mathematics 101', subject: 'Mathematics', teacherId: 't1', section: '10-A', room: 'Room 302', start: t(9, 0), end: t(10, 0), days: [1, 2, 3, 4, 5], icon: Icons.calculate_rounded, color: C.primary2),
      SchoolClass(id: 'c4', name: 'Biology', subject: 'Biology', teacherId: 't2', section: '10-A', room: 'Lab 1', start: t(10, 15), end: t(11, 15), days: [1, 2, 4], icon: Icons.biotech_rounded, color: C.green),
      SchoolClass(id: 'c7', name: 'Chemistry', subject: 'Chemistry', teacherId: 't5', section: '10-A', room: 'Lab 3', start: t(10, 15), end: t(11, 15), days: [3, 5], icon: Icons.science_rounded, color: C.red),
      SchoolClass(id: 'c5', name: 'English Literature', subject: 'English', teacherId: 't3', section: '10-A', room: 'Room 204', start: t(11, 30), end: t(12, 30), days: [1, 2, 3, 4, 5], icon: Icons.menu_book_rounded, color: C.purple),
      SchoolClass(id: 'c2', name: 'Physics Lab', subject: 'Physics', teacherId: 't1', section: '11-B', room: 'Lab 2', start: t(11, 30), end: t(12, 30), days: [1, 3, 5], icon: Icons.bolt_rounded, color: C.teal),
      SchoolClass(id: 'c6', name: 'World History', subject: 'History', teacherId: 't4', section: '10-A', room: 'Room 110', start: t(13, 0), end: t(13, 50), days: [2, 3, 5], icon: Icons.public_rounded, color: C.amber),
      SchoolClass(id: 'c3', name: 'Homeroom', subject: 'Homeroom', teacherId: 't1', section: '10-A', room: 'Room 101', start: t(14, 0), end: t(14, 45), days: [1, 2, 3, 4, 5], icon: Icons.groups_rounded, color: C.amber),
      SchoolClass(id: 'c8', name: 'Computer Science', subject: 'Computer Science', teacherId: 't6', section: '11-B', room: 'ICT Lab', start: t(9, 0), end: t(10, 0), days: [1, 2, 3, 4, 5], icon: Icons.terminal_rounded, color: C.primary2),
      SchoolClass(id: 'c9', name: 'Algebra II', subject: 'Mathematics', teacherId: 't1', section: '11-B', room: 'Room 303', start: t(10, 15), end: t(11, 15), days: [2, 4], icon: Icons.functions_rounded, color: C.purple),
    ]);

    // 14 past school days of attendance, deterministic pattern.
    var seed = 7;
    double rand() => (seed = (seed * 9301 + 49297) % 233280) / 233280;
    var n = 0;
    for (var i = 1; n < 14; i++) {
      final d = DateTime.now().subtract(Duration(days: i));
      if (d.weekday > 5) continue;
      n++;
      final day = attendance.putIfAbsent(dateKey(d), () => {});
      for (final c in classes.where((c) => c.days.contains(d.weekday))) {
        day[c.id] = {
          for (final s in classStudents(c.id))
            s.id: () {
              final r = rand(), weak = s.status == 'active' ? 0.0 : 0.25;
              return r < .06 + weak ? Att.absent : (r < .11 + weak ? Att.late : Att.present);
            }()
        };
      }
    }

    for (var i = 0; i < students.length; i++) {
      grades[students[i].id] = {
        for (var j = 0; j < subjects.length; j++)
          subjects[j]: () {
            final base = 70 + ((i * 7 + j * 11) % 27);
            return [base, min(100, base + 3), min(99, base + ((i + j) % 5) - 1)];
          }()
      };
    }

    assignments.addAll([
      Assignment(id: 'as1', classId: 'c1', title: 'Quadratic Equations Worksheet', desc: 'Solve problems 1–20 from Chapter 4. Show all working steps clearly.', due: dueIn(2), points: 20, created: ago(60 * 26), submissions: {
        's2': Submission(at: ago(300), text: 'Attached my answers for all 20 problems.'),
        's4': Submission(at: ago(120), text: 'Done — question 17 was tricky!'),
        's6': Submission(at: ago(60 * 20), text: 'Submitted.', grade: 18),
      }),
      Assignment(id: 'as2', classId: 'c1', title: 'Statistics Mini Project', desc: 'Collect data from 30 classmates (any topic) and present mean, median and mode with a chart.', due: dueIn(6), points: 50, created: ago(60 * 5)),
      Assignment(id: 'as3', classId: 'c5', title: 'Essay: Themes in "Of Mice and Men"', desc: '800–1000 words discussing loneliness and the American Dream.', due: dueIn(4), points: 40, created: ago(60 * 50)),
      Assignment(id: 'as4', classId: 'c4', title: 'Cell Structure Diagram', desc: 'Draw and label plant and animal cells. Note 5 key differences.', due: dueIn(-1), points: 15, created: ago(60 * 24 * 6), submissions: {
        's1': Submission(at: ago(60 * 30), text: 'Diagram attached.', grade: 14, feedback: 'Great labelling!'),
        's2': Submission(at: ago(60 * 40), text: 'Done', grade: 13),
      }),
      Assignment(id: 'as5', classId: 'c2', title: 'Pendulum Lab Report', desc: 'Write up your pendulum experiment: hypothesis, method, results, conclusion.', due: dueIn(3), points: 30, created: ago(60 * 30), submissions: {'s9': Submission(at: ago(90), text: 'Lab report attached.')}),
    ]);

    for (var i = 0; i < students.length; i++) {
      final s = students[i];
      fees.add(Fee(id: 'f${s.id}a', studentId: s.id, title: 'Tuition — Term 2', amount: 1200, due: dueIn(10), status: i % 3 == 0 ? FeeStatus.due : FeeStatus.paid, paidAt: i % 3 == 0 ? null : ago(60 * 24 * (i + 2))));
      fees.add(Fee(id: 'f${s.id}b', studentId: s.id, title: 'School Bus — December', amount: 150, due: dueIn(-3), status: i % 4 == 0 ? FeeStatus.overdue : FeeStatus.paid, paidAt: i % 4 == 0 ? null : ago(60 * 24 * 5)));
      fees.add(Fee(id: 'f${s.id}c', studentId: s.id, title: 'Science Lab Fee', amount: 80, due: dueIn(20), status: FeeStatus.due));
    }

    events.addAll([
      SchoolEvent(id: 'e1', title: 'Parent–Teacher Meeting', date: dueIn(3), time: '4:00 PM', place: 'Main Hall', type: 'Meeting'),
      SchoolEvent(id: 'e2', title: 'Mid-term Exams Begin', date: dueIn(9), time: '8:30 AM', place: 'All classrooms', type: 'Exam'),
      SchoolEvent(id: 'e3', title: 'Annual Science Fair', date: dueIn(14), time: '10:00 AM', place: 'Gymnasium', type: 'Event'),
      SchoolEvent(id: 'e4', title: 'Winter Break', date: dueIn(21), time: 'All day', place: 'School closed', type: 'Holiday'),
    ]);

    announcements.addAll([
      Announcement(id: 'an1', title: 'Winter uniform from Monday', body: 'All students should wear the winter uniform (navy blazer + sweater) starting next Monday.', audience: 'all', at: ago(60 * 5), author: 'Principal Smith'),
      Announcement(id: 'an2', title: 'Library extended hours', body: 'The library will remain open until 6:00 PM during exam preparation weeks.', audience: 'student', at: ago(60 * 28), author: 'Principal Smith'),
      Announcement(id: 'an3', title: 'Staff meeting Friday', body: 'Brief staff meeting in the conference room at 3:15 PM to discuss mid-term logistics.', audience: 'teacher', at: ago(60 * 50), author: 'Principal Smith'),
    ]);

    threads.addAll([
      ChatThread(id: 'th1', members: ['t1', 'p1'], messages: [
        Message('p1', 'Hi Mr. Anderson, how is Michael doing in Math this term?', ago(60 * 20)),
        Message('t1', 'Hello Mr. Scott! He is doing well — 88% on the last quiz. Needs a bit more practice on word problems.', ago(60 * 19)),
        Message('p1', 'Thank you, we will work on that at home.', ago(60 * 18)),
      ]),
      ChatThread(id: 'th2', members: ['a1', 't1'], messages: [Message('a1', 'Please submit the Grade 10 mid-term question paper by Friday.', ago(90))]),
      ChatThread(id: 'th3', members: ['t1', 's1'], messages: [Message('s1', 'Sir, can I get an extension for the worksheet? I was sick yesterday.', ago(45))]),
      ChatThread(id: 'th4', members: ['t3', 'p1'], messages: [Message('t3', "Michael's essay draft was excellent. Keep encouraging his reading!", ago(60 * 30))]),
      ChatThread(id: 'th5', members: ['a1', 'p1'], messages: [Message('a1', 'Reminder: Parent–Teacher meeting this week at 4 PM in the Main Hall.', ago(60 * 8))]),
      ChatThread(id: 'th6', members: ['t2', 's1'], messages: [Message('t2', 'Nice work on the cell diagram, Michael!', ago(60 * 29))]),
    ]);
    reads['t1'] = {'th1': ago(60 * 18)};
    reads['p1'] = {'th1': ago(60 * 18)};
    reads['a1'] = {'th2': DateTime.now(), 'th5': DateTime.now()};
    reads['s1'] = {'th3': DateTime.now()};

    void n0(String to, IconData i, Color c, String t, String b, int m, {bool read = false, String? link}) =>
        notifications.add(AppNotif(id: _id('n'), to: to, icon: i, color: c, title: t, body: b, at: ago(m), read: read, link: link));
    n0('admin', Icons.payments_rounded, C.green, 'Fee payment received', 'Sarah Connor (Grade 10-A) — Tuition \$1,200', 60, link: 'fees');
    n0('admin', Icons.person_off_rounded, C.red, 'Absent report', 'Michael Scott marked absent in Homeroom', 120, read: true);
    n0('teacher', Icons.assignment_turned_in_rounded, C.primary2, 'New submission', 'Elena Gilbert submitted Quadratic Equations Worksheet', 120, link: 'assignment:as1');
    n0('teacher', Icons.campaign_rounded, C.purple, 'Staff meeting Friday', 'Conference room at 3:15 PM', 3000, read: true);
    n0('student', Icons.assignment_rounded, C.primary2, 'New assignment', 'Statistics Mini Project — due in 6 days', 300, link: 'tasks');
    n0('student', Icons.grade_rounded, C.green, 'Graded: Cell Structure Diagram', 'You scored 14/15', 1560, read: true);
    n0('p1', Icons.receipt_long_rounded, C.amber, 'Fee due soon', 'Tuition — Term 2 (\$1,200) for Michael', 420, link: 'fees');
    n0('p1', Icons.event_rounded, C.purple, 'Parent–Teacher Meeting', 'This week, 4:00 PM, Main Hall', 480, read: true);

    leaves.addAll([
      LeaveRequest(id: 'lv1', studentId: 's5', from: dueIn(1), to: dueIn(2), reason: 'Family wedding out of town.', type: 'Family', at: ago(60 * 3)),
      LeaveRequest(id: 'lv2', studentId: 's2', from: dueIn(-6), to: dueIn(-6), reason: 'Fever, doctor advised rest.', type: 'Sick', at: ago(60 * 24 * 7), status: LeaveStatus.approved)
        ..decidedBy = 'Mr. Anderson'
        ..decidedAt = ago(60 * 24 * 7 - 60),
    ]);
    n0('teacher', Icons.event_busy_rounded, C.amber, 'Leave request', 'Tyler Lockwood · 2 days · Family', 180, link: 'leaves');

    activity.addAll([
      Activity(Icons.grade_rounded, C.primary2, 'Grade 10 Math Results', 'Uploaded by Mr. Anderson', ago(10)),
      Activity(Icons.payments_rounded, C.green, 'Fee Payment Received', 'Sarah Connor (Grade 10-A) — Tuition', ago(60)),
      Activity(Icons.person_off_rounded, C.red, 'Absent Report', 'Michael Scott marked as absent', ago(120)),
      Activity(Icons.person_add_rounded, C.purple, 'New Student Enrolled', 'Erin Hannon joined Grade 11-B', ago(60 * 26)),
    ]);
  }

  // ------------------------------------------------------------- queries --
  static String dateKey(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  String get todayKey => dateKey(DateTime.now());

  String? get myId => role == null ? null : roleUser[role];

  Person? person(String id) {
    for (final t in teachers) {
      if (t.id == id) return Person(t.id, t.name, t.display, 'Teacher', online: t.online, subtitle: t.position);
    }
    for (final s in students) {
      if (s.id == id) return Person(s.id, s.name, s.name, 'Student', subtitle: 'Grade ${s.section}');
    }
    for (final p in parents) {
      if (p.id == id) return Person(p.id, p.name, p.name, 'Parent', subtitle: 'Parent of ${p.childIds.map((c) => student(c)?.name.split(' ').first ?? '').join(', ')}');
    }
    if (id == 'a1') return Person('a1', adminName, adminName, 'Admin', online: true, subtitle: 'School Administration');
    return extraPeople[id];
  }

  Person get me => person(myId!)!;
  Student? student(String id) => students.where((s) => s.id == id).firstOrNull;
  Teacher? teacher(String id) => teachers.where((t) => t.id == id).firstOrNull;
  Parent? parent(String id) => parents.where((p) => p.id == id).firstOrNull;
  SchoolClass cls(String id) => classes.firstWhere((c) => c.id == id);
  Student get myChild => student(parent('p1')!.childIds.first)!;

  List<Student> classStudents(String cid) {
    final c = cls(cid);
    return students.where((s) => s.section == c.section).toList();
  }

  List<SchoolClass> classesOn(int weekday, [bool Function(SchoolClass)? f]) =>
      classes.where((c) => c.days.contains(weekday) && (f == null || f(c))).toList()..sort((a, b) => a.start.compareTo(b.start));
  List<SchoolClass> teacherClasses(String tid) => classes.where((c) => c.teacherId == tid).toList();
  List<SchoolClass> sectionClasses(String sec) => classes.where((c) => c.section == sec).toList();

  ({int p, int a, int l, int total, double pct}) attendanceOf(String sid) {
    var p = 0, a = 0, l = 0;
    if (online) {
      for (final v in (dailyAtt[sid] ?? const <String, Att>{}).values) {
        switch (v) {
          case Att.present: p++;
          case Att.absent: a++;
          case Att.late: l++;
        }
      }
      final t = p + a + l;
      return (p: p, a: a, l: l, total: t, pct: t == 0 ? 100.0 : ((p + l) / t * 1000).round() / 10);
    }
    for (final day in attendance.values) {
      for (final rec in day.values) {
        switch (rec[sid]) {
          case Att.present: p++;
          case Att.absent: a++;
          case Att.late: l++;
          case null: break;
        }
      }
    }
    final t = p + a + l;
    return (p: p, a: a, l: l, total: t, pct: t == 0 ? 100.0 : ((p + l) / t * 1000).round() / 10);
  }

  /// Per-day status for a student, newest first.
  List<({DateTime date, Att status, List<(SchoolClass, Att)> recs})> attendanceDays(String sid) {
    final keys = attendance.keys.toList()..sort((a, b) => b.compareTo(a));
    final out = <({DateTime date, Att status, List<(SchoolClass, Att)> recs})>[];
    for (final k in keys) {
      final recs = <(SchoolClass, Att)>[];
      attendance[k]!.forEach((cid, r) {
        if (r[sid] != null) recs.add((cls(cid), r[sid]!));
      });
      if (recs.isEmpty) continue;
      final st = recs.any((r) => r.$2 == Att.absent) ? Att.absent : (recs.any((r) => r.$2 == Att.late) ? Att.late : Att.present);
      out.add((date: DateTime.parse(k), status: st, recs: recs));
    }
    return out;
  }

  double? attendanceToday() {
    final day = attendance[todayKey];
    if (day == null) return null;
    var p = 0, t = 0;
    for (final r in day.values) {
      for (final v in r.values) {
        t++;
        if (v != Att.absent) p++;
      }
    }
    return t == 0 ? null : (p / t * 1000).round() / 10;
  }

  double attendanceAvg() {
    var p = 0, t = 0;
    for (final d in attendance.values) {
      for (final r in d.values) {
        for (final v in r.values) {
          t++;
          if (v != Att.absent) p++;
        }
      }
    }
    return t == 0 ? 0 : (p / t * 1000).round() / 10;
  }

  List<(DateTime, int)> attendanceTrend([int days = 7]) {
    final keys = attendance.keys.toList()..sort();
    return keys.skip(max(0, keys.length - days)).map((k) {
      var p = 0, t = 0;
      for (final r in attendance[k]!.values) {
        for (final v in r.values) {
          t++;
          if (v != Att.absent) p++;
        }
      }
      return (DateTime.parse(k), t == 0 ? 0 : (p / t * 100).round());
    }).toList();
  }

  /// Average of the scores entered so far (the same rule as the server), or null when there are none.
  static double? average(List<num?> scores) {
    final v = scores.whereType<num>().toList();
    return v.isEmpty ? null : v.reduce((a, b) => a + b) / v.length;
  }

  /// Average over all subjects that have scores, or null.
  double? overall(String sid) => average([for (final x in (grades[sid] ?? const {}).values) average(x)]);

  double gpa(String sid) {
    if (online) return statGpa[sid] ?? 0;
    final g = grades[sid];
    if (g == null || g.isEmpty) return 0;
    final avg = overall(sid) ?? 0;
    return (avg / 25 * 100).round() / 100;
  }

  int rank(String sid) {
    if (online && statRank[sid] != null) return statRank[sid]!;
    final s = student(sid)!;
    final peers = students.where((x) => x.section == s.section).toList()..sort((a, b) => gpa(b.id).compareTo(gpa(a.id)));
    return peers.indexWhere((x) => x.id == sid) + 1;
  }

  List<Fee> feesOf(String sid) => fees.where((f) => f.studentId == sid).toList()..sort((a, b) => a.due.compareTo(b.due));
  ({int paid, int out, int overdue}) feeTotals() => (
        paid: fees.where((f) => f.status == FeeStatus.paid).fold(0, (a, f) => a + f.amount),
        out: fees.where((f) => f.status != FeeStatus.paid).fold(0, (a, f) => a + f.amount),
        overdue: fees.where((f) => f.status == FeeStatus.overdue).length,
      );

  List<Assignment> assignmentsFor(String sid) {
    final cids = sectionClasses(student(sid)!.section).map((c) => c.id).toSet();
    return assignments.where((a) => cids.contains(a.classId)).toList()..sort((a, b) => a.due.compareTo(b.due));
  }

  List<Assignment> teacherAssignments(String tid) {
    final cids = teacherClasses(tid).map((c) => c.id).toSet();
    return assignments.where((a) => cids.contains(a.classId)).toList()..sort((a, b) => b.created.compareTo(a.created));
  }

  bool _isMine(AppNotif n) => role != null && (n.to == role!.name || n.to == 'all' || n.to == myId);
  List<AppNotif> get myNotifs => notifications.where(_isMine).toList()..sort((a, b) => b.at.compareTo(a.at));
  int get unreadNotifs => myNotifs.where((n) => !n.read).length;

  List<ChatThread> threadsOf(String uid) => threads.where((t) => t.members.contains(uid)).toList()..sort((a, b) => b.lastAt.compareTo(a.lastAt));
  int unreadIn(ChatThread t, String uid) {
    final r = reads[uid]?[t.id] ?? DateTime(2000);
    return t.messages.where((m) => m.from != uid && m.at.isAfter(r)).length;
  }

  int get unreadMsgs => myId == null ? 0 : threadsOf(myId!).fold(0, (n, t) => n + unreadIn(t, myId!));

  List<Announcement> announcementsFor(Role r) =>
      announcements.where((a) => r == Role.admin || a.audience == 'all' || a.audience == r.name || (role != null && a.author == me.display)).toList()..sort((a, b) => b.at.compareTo(a.at));

  List<LeaveRequest> leavesOf(String sid) => leaves.where((l) => l.studentId == sid).toList()..sort((a, b) => b.at.compareTo(a.at));
  List<LeaveRequest> get pendingLeaves => leaves.where((l) => l.status == LeaveStatus.pending).toList()..sort((a, b) => a.from.compareTo(b.from));
  bool onApprovedLeave(String sid, DateTime d) => leaves.any((l) => l.studentId == sid && l.status == LeaveStatus.approved && l.covers(d));
  ({String phone, String email}) contactOf(String uid) {
    if (profiles[uid] != null) return profiles[uid]!;
    final t = teacher(uid);
    if (t != null) return (phone: t.phone, email: t.email);
    final p = parent(uid);
    if (p != null) return (phone: p.phone, email: '${p.name.split(' ').first.toLowerCase()}@mail.com');
    final st = student(uid);
    if (st != null) return (phone: st.phone, email: '${st.name.split(' ').first.toLowerCase()}.${st.studentNo.split('-').last}@student.educonnect.edu');
    return (phone: '+1 (555) 200-0001', email: 'principal@educonnect.edu');
  }

  // ------------------------------------------------------------- actions --
  void _notify(String to, IconData icon, Color color, String title, String body, {String? link}) {
    if (online) return; // the server sends real notifications
    final n = AppNotif(id: _id('n'), to: to, icon: icon, color: color, title: title, body: body, at: DateTime.now(), link: link);
    notifications.insert(0, n);
    if (notifications.length > 100) notifications.removeLast();
    if (push && _isMine(n)) toasts.add(n);
  }

  void _log(IconData icon, Color color, String title, String sub) {
    if (online) return;
    activity.insert(0, Activity(icon, color, title, sub, DateTime.now()));
    if (activity.length > 50) activity.removeLast();
  }

  /// Switches role (demo "Switch role"); signs in as that role's demo account.
  void login(Role r) {
    role = r;
    account = accounts.firstWhere((a) => a.role == r);
    notifyListeners();
  }

  void logout() {
    final r = remote;
    if (r != null) {
      remote = null;
      r.logout();
      _resetDemo();
      _clearSession();
    }
    mustChangePassword = false;
    role = null;
    account = null;
    notifyListeners();
  }

  void setSetting({bool? live, bool? pushOn, bool? email}) {
    if (live != null) liveSim = live;
    if (pushOn != null) push = pushOn;
    if (email != null) emailDigest = email;
    notifyListeners();
  }

  void saveAttendance(String cid, Map<String, Att> rec) {
    final c = cls(cid);
    _call((r) => r.post('attendance', {
          'section': c.section,
          'date': todayKey,
          'records': [for (final e in rec.entries) if (_apiId[e.key] != null) {'student_id': _apiId[e.key], 'status': e.value.short}],
        }));
    final day = attendance.putIfAbsent(todayKey, () => {});
    final prev = day[cid] ?? {};
    day[cid] = Map.of(rec);
    final absent = rec.entries.where((e) => e.value == Att.absent && prev[e.key] != Att.absent).map((e) => student(e.key)!).toList();
    final late = rec.entries.where((e) => e.value == Att.late && prev[e.key] != Att.late).map((e) => student(e.key)!).toList();
    final by = teacher(c.teacherId)!.display;
    for (final s in absent) {
      if (onApprovedLeave(s.id, DateTime.now())) continue; // already excused
      _notify(s.guardianId, Icons.person_off_rounded, C.red, '${s.name} marked absent', '${c.name} · by $by', link: 'attendance');
      if (s.id == 's1') _notify('student', Icons.person_off_rounded, C.red, 'You were marked absent', c.name, link: 'attendance');
    }
    for (final s in late) {
      _notify(s.guardianId, Icons.schedule_rounded, C.amber, '${s.name} arrived late', '${c.name} · by $by', link: 'attendance');
    }
    final p = rec.values.where((v) => v != Att.absent).length;
    _log(Icons.fact_check_rounded, C.primary2, 'Attendance: ${c.name}', '$p/${rec.length} present · ${rec.values.where((v) => v == Att.absent).length} absent');
    if (absent.isNotEmpty) {
      _notify('admin', Icons.person_off_rounded, C.red, 'Absent report · ${c.section}', '${absent.map((s) => s.name).join(', ')} — ${c.name}', link: 'reports');
    }
    notifyListeners();
  }

  String saveStudent(Student s, {String? guardianName, String? guardianPhone}) {
    if (online) {
      if (_apiId[s.id] != null) {
        _putStudent(s);
      } else {
        _call((r) async {
          final res = await r.post('students', {
            'name': s.name, 'section': s.section, 'dob': dateKey(s.dob), 'gender': s.gender.isEmpty ? null : s.gender[0],
            'parent_name': guardianName, 'parent_phone': guardianPhone,
          }) as Map<String, dynamic>;
          final creds = [for (final c in res['credentials'] as List) '${c['role']}: ${c['login']} / ${c['password']}'].join('\n');
          toasts.add(AppNotif(id: _id('n'), to: myId ?? '', icon: Icons.key_rounded, color: C.green, title: 'Logins created', body: creds, at: DateTime.now()));
        });
      }
    }
    if (students.any((x) => x.id == s.id)) {
      _log(Icons.edit_rounded, C.primary2, 'Student profile updated', s.name);
    } else {
      parents.add(Parent(id: s.guardianId, name: (guardianName?.isNotEmpty ?? false) ? guardianName! : 'Guardian of ${s.name.split(' ').first}', relation: 'Guardian', childIds: [s.id], phone: guardianPhone ?? ''));
      students.add(s);
      grades[s.id] = {for (final sub in subjects) sub: [null, null, null]};
      fees.add(Fee(id: _id('f'), studentId: s.id, title: 'Admission Fee', amount: 500, due: DateTime.now().add(const Duration(days: 7)), status: FeeStatus.due));
      _log(Icons.person_add_rounded, C.purple, 'New Student Enrolled', '${s.name} joined Grade ${s.section}');
      _notify('teacher', Icons.person_add_rounded, C.purple, 'New student in ${s.section}', '${s.name} has joined the class');
    }
    notifyListeners();
    return s.id;
  }

  String newStudentId() => _id('s');
  String newParentId() => _id('p');

  void setStudentStatus(String sid, String status) {
    student(sid)!.status = status;
    if (online) _putStudent(student(sid)!);
    _log(Icons.manage_accounts_rounded, C.amber, 'Status changed', '${student(sid)!.name} → $status');
    notifyListeners();
  }

  void saveTeacher(Teacher t) {
    if (online) {
      final body = {'name': t.name, 'email': t.email, 'phone': t.phone, 'subject': t.subject, 'status': t.status == 'leave' ? 'On leave' : 'Active'};
      final id = _apiId[t.id];
      _call((r) => id == null ? r.post('teachers', body) : r.put('teachers/$id', body));
    }
    if (!teachers.contains(t)) {
      teachers.add(t);
      _log(Icons.badge_rounded, C.purple, 'New Teacher Added', '${t.display} · ${t.dept}');
    }
    notifyListeners();
  }

  void createAssignment(Assignment a) {
    final c = cls(a.classId);
    _call((r) => r.post('assignments', {'section': c.section, 'title': a.title, 'description': a.desc, 'due': a.due.toIso8601String().split('.').first, 'max_score': a.points}));
    assignments.insert(0, a);
    _notify('student', Icons.assignment_rounded, C.primary2, 'New assignment · ${c.subject}', '${a.title} — due ${a.due.month}/${a.due.day}', link: 'tasks');
    _log(Icons.assignment_rounded, C.primary2, 'Assignment posted', '${a.title} · ${c.name}');
    notifyListeners();
  }

  String newAssignmentId() => _id('as');

  void submitAssignment(String aid, String sid, String text) {
    final apiA = _apiId[aid];
    if (apiA != null) _call((r) => r.post('assignments/$apiA/submit', {'text': text}));
    final a = assignments.firstWhere((x) => x.id == aid);
    a.submissions[sid] = Submission(at: DateTime.now(), text: text);
    final s = student(sid)!;
    _notify('teacher', Icons.assignment_turned_in_rounded, C.primary2, 'New submission', '${s.name} submitted ${a.title}', link: 'assignment:$aid');
    _log(Icons.assignment_turned_in_rounded, C.teal, 'Assignment submitted', '${s.name} · ${a.title}');
    notifyListeners();
  }

  void gradeSubmission(String aid, String sid, int grade, String? feedback) {
    final sub = _subId['$aid|$sid'];
    if (sub != null) _call((r) => r.post('submissions/$sub/grade', {'score': grade, 'feedback': feedback ?? ''}));
    final a = assignments.firstWhere((x) => x.id == aid);
    a.submissions[sid]!
      ..grade = grade
      ..feedback = (feedback?.isEmpty ?? true) ? null : feedback;
    final s = student(sid)!;
    if (sid == 's1') _notify('student', Icons.grade_rounded, C.green, 'Graded: ${a.title}', 'You scored $grade/${a.points}', link: 'task:$aid');
    _notify(s.guardianId, Icons.grade_rounded, C.green, '${s.name.split(' ').first} received a grade', '${a.title} — $grade/${a.points}', link: 'report');
    notifyListeners();
  }

  void updateGrade(String sid, String subject, int idx, num val) {
    grades[sid]![subject]![idx] = val;
    if (online) _gradeEdits[(sid, subject, idx)] = val;
    notifyListeners();
  }

  void publishGrades(String cid) {
    final c = cls(cid);
    _call((r) async {
      await r.put('gradebook', {
        'section': c.section,
        'subject': c.subject,
        'rows': [
          for (final st in classStudents(cid))
            if (_apiId[st.id] != null && grades[st.id]?[c.subject] != null)
              {'student_id': _apiId[st.id], 'term1': grades[st.id]![c.subject]![0], 'mid': grades[st.id]![c.subject]![1], 'term2': grades[st.id]![c.subject]![2]},
        ],
      });
      final sent = {for (final st in classStudents(cid)) st.id};
      _gradeEdits.removeWhere((k, _) => k.$2 == c.subject && sent.contains(k.$1)); // the server has them now
      await r.post('gradebook/publish', {'section': c.section, 'subject': c.subject});
    });
    for (final s in classStudents(cid)) {
      _notify(s.guardianId, Icons.workspace_premium_rounded, C.green, 'Results published · ${c.subject}', 'Term results for ${s.name} are now available', link: 'report');
    }
    _notify('student', Icons.workspace_premium_rounded, C.green, 'Results published · ${c.subject}', 'Your term results are now available', link: 'grades');
    _log(Icons.grade_rounded, C.primary2, 'Grade ${c.section} ${c.subject} Results', 'Published by ${teacher(c.teacherId)!.display}');
    notifyListeners();
  }

  String payFee(String fid, String method) {
    final apiF = _apiId[fid];
    if (apiF != null) _call((r) => r.post('fees/$apiF/pay', {'method': method}));
    final f = fees.firstWhere((x) => x.id == fid);
    f
      ..status = FeeStatus.paid
      ..paidAt = DateTime.now()
      ..method = method
      ..receipt = 'RCP-${DateTime.now().millisecondsSinceEpoch.toString().substring(5)}';
    final s = student(f.studentId)!;
    _notify('admin', Icons.payments_rounded, C.green, 'Fee payment received', '${s.name} (Grade ${s.section}) — ${f.title} \$${f.amount}', link: 'fees');
    _log(Icons.payments_rounded, C.green, 'Fee Payment Received', '${s.name} (Grade ${s.section}) — ${f.title}');
    notifyListeners();
    return f.receipt!;
  }

  void remindFee(String fid) {
    final apiF = _apiId[fid];
    if (apiF != null) _call((r) => r.post('fees/$apiF/remind'));
    final f = fees.firstWhere((x) => x.id == fid);
    final s = student(f.studentId)!;
    f.remindedAt = DateTime.now();
    _notify(s.guardianId, Icons.receipt_long_rounded, C.amber, 'Payment reminder', '${f.title} (\$${f.amount}) for ${s.name.split(' ').first} is ${f.status == FeeStatus.overdue ? 'overdue' : 'due soon'}', link: 'fees');
    notifyListeners();
  }

  void issueFee(List<String> sids, String title, int amount, DateTime due) {
    _call((r) => Future.wait([
          for (final sid in sids)
            if (_apiId[sid] != null) r.post('fees', {'title': title, 'amount': amount, 'due': dateKey(due), 'student_id': _apiId[sid]}),
        ]));
    for (final sid in sids) {
      fees.add(Fee(id: _id('f'), studentId: sid, title: title, amount: amount, due: due, status: FeeStatus.due));
      _notify(student(sid)!.guardianId, Icons.receipt_long_rounded, C.amber, 'New fee issued', '$title — \$$amount', link: 'fees');
    }
    _log(Icons.request_quote_rounded, C.amber, 'Fee issued: $title', '${sids.length} students · \$$amount each');
    notifyListeners();
  }

  void postAnnouncement(String title, String body, String audience) {
    _call((r) => r.post('announcements', {'title': title, 'body': body, 'audience': audience == 'all' ? 'all' : '${audience}s'}));
    announcements.insert(0, Announcement(id: _id('an'), title: title, body: body, audience: audience, at: DateTime.now(), author: me.display));
    for (final r in audience == 'all' ? ['teacher', 'student', 'parent'] : [audience]) {
      _notify(r, Icons.campaign_rounded, C.purple, title, body, link: 'announcements');
    }
    _log(Icons.campaign_rounded, C.purple, 'Announcement posted', '$title → ${audience == 'all' ? 'Everyone' : '${audience}s'}');
    notifyListeners();
  }

  void addEvent(SchoolEvent e) {
    _call((r) => r.post('events', {'title': e.title, 'date': dateKey(e.date), 'time': e.time, 'location': e.place, 'category': e.type}));
    events
      ..add(e)
      ..sort((a, b) => a.date.compareTo(b.date));
    for (final r in ['teacher', 'student', 'parent']) {
      _notify(r, Icons.event_rounded, C.purple, 'New event: ${e.title}', '${e.date.month}/${e.date.day} · ${e.time} · ${e.place}', link: 'events');
    }
    _log(Icons.event_rounded, C.purple, 'Event scheduled', e.title);
    notifyListeners();
  }

  String newEventId() => _id('e');

  String openThread(String me, String other) {
    var t = threads.where((x) => x.members.contains(me) && x.members.contains(other)).firstOrNull;
    if (t == null) {
      t = ChatThread(id: _id('th'), members: [me, other]);
      threads.add(t);
    }
    return t.id;
  }

  void markThreadRead(String uid, String tid) {
    final t = threads.where((x) => x.id == tid).firstOrNull;
    final other = t == null ? null : _uidOfPid[t.members.firstWhere((m) => m != uid, orElse: () => '')];
    if (online && other != null && unreadIn(t!, uid) > 0) remote!.get('messages/$other').ignore();
    reads.putIfAbsent(uid, () => {})[tid] = DateTime.now();
    notifyListeners();
  }

  static const _replies = ['Thanks for the update!', 'Noted, I will check and get back to you.', 'Sounds good 👍', 'Could we discuss this at the meeting?', 'Thank you, appreciate it.', 'Sure, no problem.'];

  void send(String tid, String text) {
    final t = threads.firstWhere((x) => x.id == tid);
    final from = myId!;
    t.messages.add(Message(from, text, DateTime.now()));
    reads.putIfAbsent(from, () => {})[tid] = DateTime.now();
    notifyListeners();
    if (online) {
      final uid = _uidOfPid[t.members.firstWhere((m) => m != from)];
      if (uid != null) _call((r) => r.post('messages/$uid', {'text': text}));
      return; // real people reply on the server
    }
    // Simulated live reply from the other side.
    final other = t.members.firstWhere((m) => m != from);
    Future.delayed(const Duration(milliseconds: 700), () {
      typing.add(tid);
      notifyListeners();
    });
    Future.delayed(Duration(milliseconds: 2400 + _rnd.nextInt(1500)), () {
      typing.remove(tid);
      t.messages.add(Message(other, _replies[_rnd.nextInt(_replies.length)], DateTime.now()));
      final p = person(other)!;
      if (push && myId == from) {
        toasts.add(AppNotif(id: _id('n'), to: from, icon: Icons.chat_rounded, color: C.primary2, title: p.display, body: t.messages.last.text, at: DateTime.now(), link: 'chat:$tid'));
      }
      notifyListeners();
    });
  }

  void markAllRead() {
    _call((r) => r.post('notifications/read-all'));
    for (final n in myNotifs) {
      n.read = true;
    }
    notifyListeners();
  }

  void readNotif(AppNotif n) {
    final apiN = _apiId[n.id];
    if (apiN != null && !n.read) _call((r) => r.post('notifications/$apiN/read'));
    n.read = true;
    notifyListeners();
  }

  void _refreshOverdue() {
    final today = DateTime.now();
    for (final f in fees) {
      if (f.status == FeeStatus.due && DateTime(f.due.year, f.due.month, f.due.day).isBefore(DateTime(today.year, today.month, today.day))) {
        f.status = FeeStatus.overdue;
      }
    }
  }

  void requestLeave(String sid, DateTime from, DateTime to, String type, String reason) {
    _call((r) => r.post('leaves', {'student_id': _apiId[sid], 'from_date': dateKey(from), 'to_date': dateKey(to), 'type': type, 'reason': reason}));
    final st = student(sid)!;
    leaves.add(LeaveRequest(id: _id('lv'), studentId: sid, from: from, to: to, reason: reason, type: type, at: DateTime.now()));
    final days = DateTime(to.year, to.month, to.day).difference(DateTime(from.year, from.month, from.day)).inDays + 1;
    _notify('teacher', Icons.event_busy_rounded, C.amber, 'Leave request', '${st.name} · $days day${days > 1 ? 's' : ''} · $type', link: 'leaves');
    _notify('admin', Icons.event_busy_rounded, C.amber, 'Leave request · ${st.section}', '${st.name} · $days day${days > 1 ? 's' : ''} · $type', link: 'leaves');
    _log(Icons.event_busy_rounded, C.amber, 'Leave requested', '${st.name} · ${from.month}/${from.day}–${to.month}/${to.day}');
    notifyListeners();
  }

  void decideLeave(String id, bool approve, [String? note]) {
    final apiL = _apiId[id];
    if (apiL != null) _call((r) => r.post('leaves/$apiL/decide', {'approve': approve, 'note': note ?? ''}));
    final l = leaves.firstWhere((x) => x.id == id);
    l
      ..status = approve ? LeaveStatus.approved : LeaveStatus.rejected
      ..decidedBy = me.display
      ..decidedAt = DateTime.now()
      ..note = (note?.isEmpty ?? true) ? null : note;
    final st = student(l.studentId)!;
    final title = 'Leave ${approve ? 'approved' : 'declined'}';
    final body = '${st.name.split(' ').first} · ${l.from.month}/${l.from.day}–${l.to.month}/${l.to.day} · by ${me.display}${l.note != null ? ' · "${l.note}"' : ''}';
    _notify(st.guardianId, approve ? Icons.event_available_rounded : Icons.event_busy_rounded, approve ? C.green : C.red, title, body, link: 'leaves');
    if (st.id == 's1') _notify('student', approve ? Icons.event_available_rounded : Icons.event_busy_rounded, approve ? C.green : C.red, title, body);
    _log(Icons.event_available_rounded, approve ? C.green : C.red, title, st.name);
    notifyListeners();
  }

  void cancelLeave(String id) {
    final apiL = _apiId[id];
    if (apiL != null) _call((r) => r.post('leaves/$apiL/cancel'));
    leaves.removeWhere((l) => l.id == id && l.status == LeaveStatus.pending);
    notifyListeners();
  }

  void setTeacherStatus(String tid, String status) {
    teacher(tid)!.status = status;
    final apiT = _apiId[tid];
    if (apiT != null) {
      final t = teacher(tid)!;
      _call((r) => r.put('teachers/$apiT', {'name': t.name, 'phone': t.phone, 'subject': t.subject, 'status': status == 'leave' ? 'On leave' : 'Active'}));
    }
    _log(Icons.manage_accounts_rounded, C.amber, 'Teacher status changed', '${teacher(tid)!.display} → ${status == 'leave' ? 'on leave' : status}');
    notifyListeners();
  }

  void touch() => notifyListeners();

  String newClassId() => _id('c');

  void saveClass(SchoolClass c) {
    if (online) {
      final old = _classIds[c.id] ?? const <int>[];
      Map<String, dynamic> body(int day) => {'subject': c.subject, 'teacher_id': _apiId[c.teacherId], 'section': c.section, 'room': c.room, 'day': day, 'start': c.start, 'end': c.end};
      _call((r) async {
        for (final x in old) {
          await r.delete('classes/$x');
        }
        for (final day in c.days) {
          await r.post('classes', body(day));
        }
      });
    }
    final isNew = !classes.contains(c);
    if (isNew) classes.add(c);
    _log(Icons.calendar_month_rounded, C.primary2, isNew ? 'Class scheduled' : 'Timetable updated', '${c.name} · Grade ${c.section} · ${teacher(c.teacherId)?.display}');
    _notify(c.teacherId, Icons.calendar_month_rounded, C.primary2, isNew ? 'New class assigned' : 'Timetable changed', '${c.name} · Grade ${c.section} · ${c.room}');
    _notify('student', Icons.calendar_month_rounded, C.primary2, 'Timetable updated', '${c.name} · Grade ${c.section}');
    notifyListeners();
  }

  /// Returns a conflicting class (same room or same teacher or same section, overlapping time) if any.
  SchoolClass? clash(SchoolClass c) {
    for (final o in classes) {
      if (o.id == c.id) continue;
      if (!o.days.any(c.days.contains)) continue;
      if (o.start >= c.end || c.start >= o.end) continue;
      if (o.room == c.room || o.teacherId == c.teacherId || o.section == c.section) return o;
    }
    return null;
  }

  void deleteClass(String cid) {
    final rowsC = _classIds[cid];
    if (rowsC != null) _call((r) => Future.wait([for (final x in rowsC) r.delete('classes/$x')]));
    final c = cls(cid);
    classes.remove(c);
    assignments.removeWhere((a) => a.classId == cid);
    for (final d in attendance.values) {
      d.remove(cid);
    }
    _log(Icons.event_busy_rounded, C.red, 'Class removed', '${c.name} · Grade ${c.section}');
    notifyListeners();
  }

  void deleteEvent(String id) {
    final apiE = _apiId[id];
    if (apiE != null) _call((r) => r.delete('events/$apiE'));
    events.removeWhere((e) => e.id == id);
    notifyListeners();
  }

  void deleteAnnouncement(String id) {
    final apiA = _apiId[id];
    if (apiA != null) _call((r) => r.delete('announcements/$apiA'));
    announcements.removeWhere((a) => a.id == id);
    notifyListeners();
  }

  void updateProfile(String phone, String email) {
    _call((r) => r.put('me', {'email': email, 'phone': phone}));
    profiles[myId!] = (phone: phone, email: email);
    final t = teacher(myId!);
    if (t != null) {
      t
        ..phone = phone
        ..email = email;
    }
    parent(myId!)?.phone = phone;
    student(myId!)?.phone = phone;
    notifyListeners();
  }

  // ---------------------------------------------------------- simulator --
  T _pick<T>(List<T> l) => l[_rnd.nextInt(l.length)];

  void _simTick() {
    if (!liveSim || role == null || online) return;
    _refreshOverdue();
    final r = _rnd.nextDouble();
    if (r < .3) {
      final open = fees.where((f) => f.status != FeeStatus.paid && f.studentId != 's1').toList();
      if (open.isNotEmpty) {
        payFee(_pick(open).id, _pick(['Card', 'Bank transfer', 'ABA Pay', 'Wallet']));
        return;
      }
    }
    if (r < .6) {
      final a = _pick(assignments);
      final studs = classStudents(a.classId).where((s) => !a.submissions.containsKey(s.id) && s.id != 's1').toList();
      if (studs.isNotEmpty) {
        submitAssignment(a.id, _pick(studs).id, 'Submitted via mobile app.');
        return;
      }
    }
    if (r < .8) {
      final t = teacher(_pick(['t2', 't3', 't4', 't6']))!;
      t.online = !t.online;
      _log(Icons.circle, t.online ? C.green : C.dim, '${t.display} ${t.online ? 'is now online' : 'went offline'}', t.subject);
      notifyListeners();
      return;
    }
    _log(Icons.local_library_rounded, C.purple, 'Library book returned', '${_pick(students).name} returned "${_pick(['The Hobbit', '1984', 'A Brief History of Time', 'To Kill a Mockingbird'])}"');
    notifyListeners();
  }

  // ------------------------------------------------------------- server --
  /// Default school server for sign-in; null = offline demo data only.
  String? server;
  Remote? remote;
  bool get online => remote?.token != null;
  bool syncing = false;
  String? syncError;
  Timer? _syncTimer, _debounce;
  String adminName = 'Principal Smith';
  final extraPeople = <String, Person>{};
  final dailyAtt = <String, Map<String, Att>>{}; // student -> date -> status (server data)
  final statGpa = <String, double>{};
  final statRank = <String, int>{};
  final _apiId = <String, int>{}; // local id -> server id
  final _subId = <String, int>{}; // 'assignment|student' -> submission id
  final _classIds = <String, List<int>>{}; // local class -> server rows (one per day)
  final _pidOfUid = <int, String>{}; // server user id -> local person id
  final _uidOfPid = <String, int>{};

  /// Connection status of [server]: 'offline' (demo data), 'checking', 'ok' or 'down'.
  String serverStatus = 'offline';
  String? serverNote; // e.g. "MySQL · 12 ms" or the error

  /// Loads the remembered server (if the user picked one before).
  Future<void> loadSettings() async {
    try {
      final p = await SharedPreferences.getInstance();
      final saved = p.getString('server');
      if (saved != null) server = saved.isEmpty ? null : saved;
    } catch (_) {
      // no storage (tests): keep the default
    }
    notifyListeners();
  }

  /// Chooses the school server ('' or null = offline demo data), remembers it and checks it.
  Future<void> setServer(String? url) async {
    final u = ServerConfig.normalize(url ?? '');
    server = u.isEmpty ? null : u;
    notifyListeners();
    try {
      (await SharedPreferences.getInstance()).setString('server', server ?? '');
    } catch (_) {}
    await checkServer();
  }

  /// Contacts [url] (default: the chosen server). Returns null when it answers, otherwise the problem.
  /// Without [url] it also updates [serverStatus] for the status badges.
  Future<String?> checkServer([String? url]) async {
    final target = url == null ? server : ServerConfig.normalize(url);
    if (target == null) {
      if (url == null) {
        serverStatus = 'offline';
        serverNote = 'Built-in demo data · nothing is saved';
        notifyListeners();
      }
      return null;
    }
    if (url == null) {
      serverStatus = 'checking';
      serverNote = null;
      notifyListeners();
    }
    String? err;
    String? note;
    try {
      final h = await Remote(target).health();
      if (h['ok'] != true || h['name'] != 'EduConnect API') throw ApiError(0, 'This address is not an EduConnect server');
      note = '${h['database'] == 'mysql' ? 'MySQL' : 'SQLite'} · ${h['ms']} ms';
    } on ApiError catch (e) {
      err = e.status == 404 ? 'This address is not an EduConnect server' : e.message;
    } catch (e) {
      err = 'Unexpected answer from $target';
    }
    if (url == null && target == server) {
      serverStatus = err == null ? 'ok' : 'down';
      serverNote = err ?? note;
      notifyListeners();
    }
    return err;
  }

  /// Like [checkServer] but returns the success note too (for the "Test connection" button).
  Future<({bool ok, String text})> testServer(String url) async {
    final target = ServerConfig.normalize(url);
    try {
      final h = await Remote(target).health();
      if (h['name'] != 'EduConnect API') return (ok: false, text: 'This address is not an EduConnect server');
      return (ok: true, text: 'Connected · ${h['database'] == 'mysql' ? 'MySQL' : 'SQLite'} · ${h['ms']} ms');
    } on ApiError catch (e) {
      return (ok: false, text: e.status == 404 ? 'This address is not an EduConnect server' : e.message);
    } catch (_) {
      return (ok: false, text: 'Unexpected answer from $target');
    }
  }

  /// True after signing in with a one-time password from the school office: the server allows
  /// nothing else until [completePasswordChange] succeeds.
  bool mustChangePassword = false;

  /// Called when the server no longer accepts the session (expired, password changed elsewhere,
  /// account deactivated). The app returns to the login screen.
  void Function()? onSessionEnded;

  /// Signs in on the school server. Returns null on success, otherwise an error.
  /// On success check [mustChangePassword] before entering the app.
  Future<String?> signInRemote(String id, String password) async {
    final r = Remote(server!);
    try {
      final res = await r.login(id, password);
      final u = res['user'] as Map<String, dynamic>;
      remote = r;
      serverStatus = 'ok';
      account = _accountOf(u);
      role = account!.role;
      mustChangePassword = u['must_change_password'] == true;
      if (mustChangePassword) {
        notifyListeners();
        return null; // the session is not kept until a new password is chosen
      }
      await _startOnline(r);
      return null;
    } on ApiError catch (e) {
      remote = null;
      if (e.offline) {
        serverStatus = 'down';
        serverNote = e.message;
        notifyListeners();
      }
      return e.status == 401 ? 'Incorrect email, ID or password' : e.message;
    }
  }

  /// Replaces the one-time password after [signInRemote] and opens the session.
  Future<String?> completePasswordChange(String current, String next) async {
    final r = remote;
    if (r == null) return 'Not signed in';
    try {
      await r.post('me/password', {'current': current, 'new': next});
      mustChangePassword = false;
      await _startOnline(r);
      return null;
    } on ApiError catch (e) {
      return e.message;
    }
  }

  static Account _accountOf(Map<String, dynamic> u) => Account(
      email: u['email'] as String,
      password: '', // never kept: the server session token is used instead
      role: Role.values.firstWhere((x) => x.name == u['role']),
      name: u['name'] as String,
      loginId: u['login_id'] as String?);

  Future<void> _startOnline(Remote r) async {
    await sync();
    r.startLive(_onLive);
    _syncTimer?.cancel();
    _syncTimer = Timer.periodic(const Duration(seconds: 45), (_) => sync());
    await _saveSession(r);
    notifyListeners();
  }

  // ------------------------------------------------------ saved session --
  // The session token (not the password) is kept in the phone's secure storage (Android Keystore /
  // iOS Keychain), so the app opens signed in until the user logs out or the server ends the session.
  static const _secure = FlutterSecureStorage();
  static const _sessionKey = 'session';

  Future<void> _saveSession(Remote r) async {
    try {
      await _secure.write(key: _sessionKey, value: '${r.base}\n${r.token}');
    } catch (_) {
      // no secure storage (tests, unsupported platform): the user signs in at each start
    }
  }

  Future<void> _clearSession() async {
    try {
      await _secure.delete(key: _sessionKey);
    } catch (_) {}
  }

  /// Reopens the saved session on [server], if there is one and the server still accepts it.
  /// Returns true when signed in.
  Future<bool> restoreSession() async {
    if (server == null || online) return online;
    String? saved;
    try {
      saved = await _secure.read(key: _sessionKey);
    } catch (_) {
      return false;
    }
    final parts = saved?.split('\n');
    if (parts == null || parts.length != 2 || parts[0] != server) return false;
    final r = Remote(server!)..token = parts[1];
    try {
      final me = await r.get('me') as Map<String, dynamic>;
      if (me['must_change_password'] == true) throw ApiError(401, 'one-time password');
      remote = r;
      serverStatus = 'ok';
      account = _accountOf(me);
      role = account!.role;
      await _startOnline(r);
      return true;
    } on ApiError catch (e) {
      if (e.status == 401) await _clearSession(); // ended on the server; offline: keep it for next time
      return false;
    }
  }

  /// The server refused the session: sign out locally and go back to the login screen.
  void _sessionEnded() {
    logout();
    onSessionEnded?.call();
  }

  /// "Forgot password": asks the school office to reset it. Returns the message to show.
  Future<({bool ok, String text})> forgotRemote(String login) async {
    try {
      final r = await Remote(server!).post('auth/forgot', {'login': login.trim()}) as Map<String, dynamic>;
      return (ok: true, text: '${r['message']}');
    } on ApiError catch (e) {
      return (ok: false, text: e.message);
    }
  }

  Future<String?> registerRemote({required String name, required String email, required String password, required Role role, String? loginId}) async {
    if (role != Role.parent && role != Role.student) return 'Staff accounts are created by the school office';
    try {
      await Remote(server!).post('auth/register', {'name': name.trim(), 'email': email.trim(), 'password': password, 'role': role.name, 'student_no': loginId?.trim()});
      return null;
    } on ApiError catch (e) {
      return e.message;
    }
  }

  /// Pays fees on the server and waits for its receipts. Returns null on success, otherwise an error.
  Future<String?> payFeesRemote(List<String> ids, String method) async {
    try {
      for (final id in ids) {
        await remote!.post('fees/${_apiId[id]}/pay', {'method': method});
      }
      await sync();
      return null;
    } on ApiError catch (e) {
      sync();
      return e.message;
    }
  }

  Future<String?> changePasswordRemote(String current, String next) async {
    try {
      await remote!.post('me/password', {'current': current, 'new': next});
      return null;
    } on ApiError catch (e) {
      return e.message;
    }
  }

  void _onLive(Map<String, dynamic> e) {
    if (e['type'] == 'notify') {
      sync().then((_) {
        final n = notifications.where((x) => x.id == 'N${e['id']}').firstOrNull ??
            AppNotif(id: _id('n'), to: myId ?? '', icon: _notifIcon(e['icon'] as String?, '${e['title']}'), color: _color(_notifIcon(e['icon'] as String?, '${e['title']}')), title: '${e['title']}', body: '${e['body'] ?? ''}', at: DateTime.now(), link: _link(e['link'] as String?));
        if (push && !toasts.isClosed) toasts.add(n);
      });
      return;
    }
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), sync);
  }

  /// Runs a server call, then re-syncs so the app shows what the server stored.
  void _call(Future<dynamic> Function(Remote r) f) {
    final r = remote;
    if (r == null || r.token == null) return;
    f(r).then((_) => sync(), onError: (Object e) {
      final msg = e is ApiError ? e.message : 'Something went wrong';
      if (!toasts.isClosed) toasts.add(AppNotif(id: _id('n'), to: myId ?? '', icon: Icons.error_outline_rounded, color: C.red, title: "Couldn't save", body: msg, at: DateTime.now()));
      sync();
    });
  }

  void _putStudent(Student s) {
    final id = _apiId[s.id];
    if (id == null) return;
    const st = {'active': 'Active', 'suspended': 'Suspended', 'leave': 'On leave', 'inactive': 'Inactive'};
    _call((r) => r.put('students/$id', {'name': s.name, 'section': s.section, 'dob': dateKey(s.dob), 'gender': s.gender.isEmpty ? null : s.gender[0], 'status': st[s.status] ?? 'Active'}));
  }

  Future<void>? _inFlight;
  bool _again = false;

  /// Fetches everything from the server. Calls made while a sync is running
  /// are coalesced into one follow-up sync, so no live change is missed.
  Future<void> sync() {
    if (_inFlight != null) {
      _again = true;
      return _inFlight!;
    }
    return _inFlight = () async {
      do {
        _again = false;
        await _syncOnce();
      } while (_again && online);
      _inFlight = null;
    }();
  }

  Future<void> _syncOnce() async {
    final r = remote;
    if (r == null || r.token == null) return;
    syncing = true;
    try {
      final d = await r.get('sync') as Map<String, dynamic>;
      if (!identical(remote, r)) return;
      _apply(d);
      syncError = null;
    } on ApiError catch (e) {
      syncError = e.message;
      if (e.status == 401 && identical(remote, r)) {
        r.stopLive();
        _sessionEnded();
      }
    } finally {
      syncing = false;
      if (!toasts.isClosed) notifyListeners();
    }
  }

  static DateTime _dt(dynamic v) => v == null ? DateTime.now() : (DateTime.tryParse('$v')?.toLocal() ?? DateTime.now());
  static int _int(dynamic v) => v == null ? 0 : (v as num).round();

  /// Icon for a server notification: by its icon name, refined by its title.
  static IconData _notifIcon(String? n, String title) {
    final t = title.toLowerCase();
    if (n == 'attendance') return t.contains('late') ? Icons.schedule_rounded : (t.contains('present') ? Icons.how_to_reg_rounded : Icons.person_off_rounded);
    if (n == 'leave') return t.contains('declined') || t.contains('rejected') ? Icons.event_busy_rounded : (t.contains('approved') ? Icons.event_available_rounded : Icons.event_busy_rounded);
    if (n == 'fees') return t.contains('payment') ? Icons.payments_rounded : Icons.receipt_long_rounded;
    if (n == 'task') return t.contains('submission') ? Icons.assignment_turned_in_rounded : Icons.assignment_rounded;
    return _icon(n);
  }

  static IconData _icon(String? n) => switch (n) {
        'payments' || 'paid' => Icons.payments_rounded,
        'receipt_long' || 'request_quote' => Icons.receipt_long_rounded,
        'person_off' || 'absent' => Icons.person_off_rounded,
        'schedule' || 'late' => Icons.schedule_rounded,
        'assignment' => Icons.assignment_rounded,
        'assignment_turned_in' => Icons.assignment_turned_in_rounded,
        'grade' || 'workspace_premium' => Icons.grade_rounded,
        'campaign' => Icons.campaign_rounded,
        'event' => Icons.event_rounded,
        'event_busy' => Icons.event_busy_rounded,
        'event_available' => Icons.event_available_rounded,
        'chat' || 'mail' => Icons.chat_rounded,
        'school' => Icons.school_rounded,
        'announcement' => Icons.campaign_rounded,
        'check' => Icons.verified_rounded,
        'message' => Icons.chat_rounded,
        'attendance' => Icons.fact_check_rounded,
        'fees' => Icons.receipt_long_rounded,
        'task' => Icons.assignment_rounded,
        'leave' => Icons.event_busy_rounded,
        'info' => Icons.info_rounded,
        'user' || 'person_add' => Icons.person_add_rounded,
        'teacher' || 'badge' => Icons.badge_rounded,
        'fact_check' => Icons.fact_check_rounded,
        'calendar_month' => Icons.calendar_month_rounded,
        _ => Icons.notifications_rounded,
      };

  static Color _color(IconData i) => switch (i) {
        Icons.payments_rounded || Icons.grade_rounded || Icons.event_available_rounded || Icons.verified_rounded || Icons.how_to_reg_rounded => C.green,
        Icons.person_off_rounded => C.red,
        Icons.receipt_long_rounded || Icons.schedule_rounded || Icons.event_busy_rounded => C.amber,
        Icons.campaign_rounded || Icons.event_rounded || Icons.person_add_rounded => C.purple,
        _ => C.primary2,
      };

  /// Web paths (/fees, /tasks/5 …) to the app's link keys.
  String? _link(String? path) {
    if (path == null) return null;
    final p = path.split('?').first.split('/').where((x) => x.isNotEmpty).toList();
    if (p.isEmpty) return null;
    if (p.length > 1 && p[0] == 'assignments') return 'assignment:A${p[1]}';
    if (p.length > 1 && p[0] == 'tasks') return 'task:A${p[1]}';
    return switch (p[0]) {
      'fees' || 'receipt' => 'fees',
      'attendance' => 'attendance',
      'leaves' => 'leaves',
      'tasks' => 'tasks',
      'grades' => role == Role.parent ? 'report' : 'grades',
      'announcements' => 'announcements',
      'events' => 'events',
      'reports' => 'reports',
      _ => null,
    };
  }

  static IconData _subjectIcon(String s) => switch (s) {
        'Mathematics' => Icons.calculate_rounded,
        'Biology' => Icons.biotech_rounded,
        'Chemistry' => Icons.science_rounded,
        'Physics' => Icons.bolt_rounded,
        'English' => Icons.menu_book_rounded,
        'History' => Icons.public_rounded,
        'Computer Science' => Icons.terminal_rounded,
        _ => Icons.class_rounded,
      };
  static Color _subjectColor(String s) => switch (s) {
        'Mathematics' => C.primary2,
        'Biology' => C.green,
        'Chemistry' => C.red,
        'Physics' => C.teal,
        'English' => C.purple,
        'History' => C.amber,
        _ => C.primary2,
      };

  void _clearData() {
    for (final l in <List>[teachers, students, parents, classes, assignments, fees, events, announcements, threads, notifications, activity, leaves]) {
      l.clear();
    }
    for (final m in <Map>[attendance, grades, reads, profiles, extraPeople, dailyAtt, statGpa, statRank, _apiId, _subId, _classIds, _pidOfUid, _uidOfPid]) {
      m.clear();
    }
    typing.clear();
  }

  void _resetDemo() {
    _syncTimer?.cancel();
    _debounce?.cancel();
    _clearData();
    _gradeEdits.clear();
    AppStore.subjects = List.of(_demoSubjects);
    AppStore.sections = List.of(_demoSections);
    adminName = 'Principal Smith';
    _seed();
    _refreshOverdue();
  }

  /// Loads a /sync payload without starting the live feed (used by tests).
  @visibleForTesting
  void applySnapshot(Remote r, Map<String, dynamic> d) {
    remote = r;
    _apply(d);
    role = Role.values.firstWhere((x) => x.name == (d['me'] as Map)['role']);
    account = Account(email: (d['me'] as Map)['email'] as String, password: '', role: role!, name: (d['me'] as Map)['name'] as String);
    notifyListeners();
  }

  void _apply(Map<String, dynamic> d) {
    _clearData();
    final me = d['me'] as Map<String, dynamic>;
    final myUid = me['id'] as int, myRole = me['role'] as String;
    AppStore.subjects = List<String>.from(d['subjects'] as List);
    AppStore.sections = List<String>.from(d['sections'] as List);
    List<Map<String, dynamic>> list(String k) => [for (final x in (d[k] as List? ?? const [])) x as Map<String, dynamic>];

    void person(int uid, String pid) {
      _pidOfUid[uid] = pid;
      _uidOfPid[pid] = uid;
    }

    final admins = list('admins');
    final myAdmin = myRole == 'admin' ? me : admins.firstOrNull;
    if (myAdmin != null) {
      adminName = myAdmin['name'] as String;
      person(myAdmin['id'] as int, 'a1');
      _apiId['a1'] = myAdmin['id'] as int;
    }
    for (final a in admins) {
      if (_pidOfUid[a['id']] == null) {
        person(a['id'] as int, 'U${a['id']}');
        extraPeople['U${a['id']}'] = Person('U${a['id']}', a['name'] as String, a['name'] as String, 'Admin', subtitle: 'School Administration');
      }
    }

    for (final t in list('teachers')) {
      final lid = t['id'] == me['teacher_id'] ? 't1' : 'T${t['id']}';
      _apiId[lid] = t['id'] as int;
      if (t['user_id'] != null) person(t['user_id'] as int, lid);
      final subj = t['subject'] as String;
      teachers.add(Teacher(id: lid, name: t['name'] as String, title: '', subject: subj, dept: subj, position: '$subj Teacher', phone: (t['phone'] ?? '') as String, email: (t['email'] ?? '') as String, status: t['status'] == 'Active' ? 'active' : 'leave'));
    }

    final childOf = <int, String>{};
    final myChildren = [for (final c in (me['children'] as List? ?? const [])) c as int];
    // The app's screens know the signed-in student (or a parent's first child) as 's1'.
    final s1 = me['student_id'] ?? (myChildren.isEmpty ? null : myChildren.first);
    final parentRows = list('parents');
    for (final p in parentRows) {
      final lid = p['id'] == myUid ? 'p1' : 'P${p['id']}';
      person(p['id'] as int, lid);
      for (final c in p['children'] as List) {
        childOf.putIfAbsent(c as int, () => lid);
        if (lid == 'p1') childOf[c] = 'p1';
      }
    }
    for (final s in list('students')) {
      final sid = s['id'] as int;
      final lid = sid == s1 ? 's1' : 'S$sid';
      _apiId[lid] = sid;
      if (s['user_id'] != null) person(s['user_id'] as int, lid);
      final g = (s['gender'] ?? '') as String;
      students.add(Student(
        id: lid,
        name: s['name'] as String,
        section: s['section'] as String,
        gender: g.startsWith('F') ? 'Female' : (g.startsWith('M') ? 'Male' : g),
        status: switch (s['status']) { 'Active' => 'active', 'Suspended' => 'suspended', 'On leave' => 'leave', final x => '$x'.toLowerCase() },
        dob: DateTime.tryParse('${s['dob']}') ?? DateTime(2008, 1, 1),
        guardianId: childOf[sid] ?? '',
        studentNo: s['student_no'] as String,
        address: '—',
        blood: '—',
        allergies: '—',
        stream: 'Grade ${s['section']}',
      ));
    }
    String? sLocal(dynamic apiSid) => apiSid == s1 ? 's1' : (students.any((x) => x.id == 'S$apiSid') ? 'S$apiSid' : null);
    for (final p in parentRows) {
      final lid = _pidOfUid[p['id']]!;
      parents.add(Parent(id: lid, name: p['name'] as String, relation: 'Parent', childIds: [for (final c in p['children'] as List) if (sLocal(c) != null) sLocal(c)!], phone: (p['phone'] ?? '') as String, occupation: '—', office: '—'));
      profiles[lid] = (phone: (p['phone'] ?? '') as String, email: (p['email'] ?? '') as String);
    }
    if (myRole == 'parent' && parents.every((p) => p.id != 'p1')) {
      parents.add(Parent(id: 'p1', name: me['name'] as String, relation: 'Parent', childIds: [for (final c in myChildren) if (sLocal(c) != null) sLocal(c)!]));
    }
    if (myRole == 'admin') profiles['a1'] = (phone: (me['phone'] ?? '') as String, email: me['email'] as String);

    // Classes: the server stores one row per weekday; the app groups them.
    final groups = <String, List<Map<String, dynamic>>>{};
    for (final c in list('classes')) {
      groups.putIfAbsent('${c['subject']}|${c['teacher_id']}|${c['section']}|${c['room']}|${c['start']}|${c['end']}', () => []).add(c);
    }
    var first = true;
    for (final g in groups.values) {
      final c0 = g.first;
      final tLocal = c0['teacher_id'] == me['teacher_id'] ? 't1' : 'T${c0['teacher_id']}';
      final lid = (tLocal == 't1' && first) ? 'c1' : 'C${c0['id']}';
      if (lid == 'c1') first = false;
      _apiId[lid] = c0['id'] as int;
      _classIds[lid] = [for (final x in g) x['id'] as int];
      final subj = c0['subject'] as String;
      classes.add(SchoolClass(id: lid, name: subj, subject: subj, teacherId: tLocal, section: c0['section'] as String, room: c0['room'] as String, start: c0['start'] as int, end: c0['end'] as int, days: [for (final x in g) x['day'] as int]..sort(), icon: _subjectIcon(subj), color: _subjectColor(subj)));
    }

    // Attendance is per student per day on the server.
    for (final a in list('attendance')) {
      final sid = sLocal(a['student_id']);
      if (sid == null) continue;
      final v = switch (a['status']) { 'A' => Att.absent, 'L' => Att.late, _ => Att.present };
      final date = a['date'] as String;
      dailyAtt.putIfAbsent(sid, () => {})[date] = v;
      final st = student(sid)!;
      final wd = DateTime.parse(date).weekday;
      final day = attendance.putIfAbsent(date, () => {});
      for (final c in classes.where((c) => c.section == st.section && c.days.contains(wd))) {
        day.putIfAbsent(c.id, () => {})[sid] = v;
      }
    }

    for (final s in students) {
      grades[s.id] = {for (final sub in AppStore.subjects) sub: [null, null, null]};
    }
    for (final g in list('grades')) {
      final sid = sLocal(g['student_id']);
      if (sid == null) continue;
      grades[sid]![g['subject'] as String] = [g['term1'] as num?, g['mid'] as num?, g['term2'] as num?];
    }
    // Keep the scores a teacher is still entering when something else in the school changes.
    _gradeEdits.forEach((k, v) => grades[k.$1]?[k.$2]?[k.$3] = v);
    for (final st in list('stats')) {
      final sid = sLocal(st['student_id']);
      if (sid == null) continue;
      if (st['gpa'] != null) statGpa[sid] = (st['gpa'] as num).toDouble();
      if (st['rank'] != null) statRank[sid] = st['rank'] as int;
    }

    for (final a in list('assignments')) {
      final cls = classes.where((c) => c.section == a['section'] && c.subject == a['subject']).firstOrNull ?? classes.where((c) => c.section == a['section']).firstOrNull;
      if (cls == null) continue;
      final lid = 'A${a['id']}';
      _apiId[lid] = a['id'] as int;
      final subs = <String, Submission>{};
      for (final x in a['submissions'] as List) {
        final sid = sLocal(x['student_id']);
        if (sid == null) continue;
        subs[sid] = Submission(at: _dt(x['submitted_at']), text: (x['text'] ?? '') as String, grade: x['score'] == null ? null : _int(x['score']), feedback: x['feedback'] as String?);
        _subId['$lid|$sid'] = x['id'] as int;
      }
      assignments.add(Assignment(id: lid, classId: cls.id, title: a['title'] as String, desc: (a['description'] ?? '') as String, due: _dt(a['due']), points: _int(a['max_score']), created: _dt(a['created_at']), submissions: subs));
    }

    for (final f in list('fees')) {
      final sid = sLocal(f['student_id']);
      if (sid == null) continue;
      final lid = 'F${f['id']}';
      _apiId[lid] = f['id'] as int;
      fees.add(Fee(id: lid, studentId: sid, title: f['title'] as String, amount: _int(f['amount']), due: _dt(f['due']), status: switch (f['status']) { 'paid' => FeeStatus.paid, 'overdue' => FeeStatus.overdue, _ => FeeStatus.due }, paidAt: f['paid_at'] == null ? null : _dt(f['paid_at']))
        ..method = f['method'] as String?
        ..receipt = f['receipt_no'] as String?
        ..remindedAt = f['reminded_at'] == null ? null : _dt(f['reminded_at']));
    }

    for (final l in list('leaves')) {
      final sid = sLocal(l['student_id']);
      if (sid == null) continue;
      final lid = 'L${l['id']}';
      _apiId[lid] = l['id'] as int;
      leaves.add(LeaveRequest(id: lid, studentId: sid, from: _dt(l['from_date']), to: _dt(l['to_date']), reason: l['reason'] as String, type: l['type'] as String, at: _dt(l['created_at']), status: switch (l['status']) { 'approved' => LeaveStatus.approved, 'rejected' || 'declined' => LeaveStatus.rejected, _ => LeaveStatus.pending })
        ..decidedBy = l['decided_by'] as String?
        ..note = l['note'] as String?
        ..decidedAt = l['decided_at'] == null ? null : _dt(l['decided_at']));
    }

    for (final a in list('announcements')) {
      final aud = a['audience'] as String;
      _apiId['AN${a['id']}'] = a['id'] as int;
      announcements.add(Announcement(id: 'AN${a['id']}', title: a['title'] as String, body: a['body'] as String, audience: aud == 'all' ? 'all' : aud.replaceAll(RegExp(r's$'), ''), at: _dt(a['created_at']), author: a['author_name'] as String));
    }
    for (final e in list('events')) {
      _apiId['E${e['id']}'] = e['id'] as int;
      events.add(SchoolEvent(id: 'E${e['id']}', title: e['title'] as String, date: _dt(e['date']), time: (e['time'] ?? 'All day') as String, place: (e['location'] ?? '—') as String, type: e['category'] as String));
    }

    // People who are only known through messages or contacts.
    for (final u in [...list('users'), ...list('contacts')]) {
      final uid = u['id'] as int;
      if (_pidOfUid[uid] != null || uid == myUid) continue;
      person(uid, 'U$uid');
      final r = '${u['role']}';
      extraPeople['U$uid'] = Person('U$uid', u['name'] as String, u['name'] as String, r.isEmpty ? 'User' : '${r[0].toUpperCase()}${r.substring(1)}');
    }
    final myPid = _pidOfUid[myUid] ?? switch (myRole) { 'admin' => 'a1', 'teacher' => 't1', 'student' => 's1', _ => 'p1' };
    person(myUid, myPid);
    final byThread = <String, ChatThread>{};
    final lastRead = <String, DateTime>{};
    for (final m in list('messages')) {
      final mine = m['from_id'] == myUid;
      final other = _pidOfUid[mine ? m['to_id'] : m['from_id']];
      if (other == null) continue;
      final at = _dt(m['sent_at']);
      final t = byThread.putIfAbsent(other, () => ChatThread(id: 'th$other', members: [myPid, other]));
      t.messages.add(Message(mine ? myPid : other, m['text'] as String, at));
      if (mine || m['read'] == 1) lastRead[t.id] = at;
    }
    threads.addAll(byThread.values);
    reads[myPid] = lastRead;

    for (final n in list('notifications')) {
      final icon = _notifIcon(n['icon'] as String?, '${n['title']}');
      _apiId['N${n['id']}'] = n['id'] as int;
      notifications.add(AppNotif(id: 'N${n['id']}', to: myPid, icon: icon, color: _color(icon), title: n['title'] as String, body: (n['body'] ?? '') as String, at: _dt(n['created_at']), read: n['read'] == 1, link: _link(n['link'] as String?)));
    }
    for (final a in list('activity')) {
      final icon = _icon(a['icon'] as String?);
      activity.add(Activity(icon, _color(icon), a['text'] as String, '', _dt(a['created_at'])));
    }
  }
}

class StoreScope extends InheritedNotifier<AppStore> {
  const StoreScope({super.key, required AppStore store, required super.child}) : super(notifier: store);
}
