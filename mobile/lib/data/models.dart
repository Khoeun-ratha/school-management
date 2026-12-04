import 'package:flutter/material.dart';

enum Role { admin, teacher, student, parent }

extension RoleX on Role {
  String get label => switch (this) { Role.admin => 'Admin', Role.teacher => 'Teacher', Role.student => 'Student', Role.parent => 'Parent' };
  String get blurb => switch (this) {
        Role.admin => 'Management & Settings',
        Role.teacher => 'Classes & Grading',
        Role.student => 'Schedule & Homework',
        Role.parent => 'Updates & Fees',
      };
  IconData get icon => switch (this) {
        Role.admin => Icons.admin_panel_settings_rounded,
        Role.teacher => Icons.co_present_rounded,
        Role.student => Icons.school_rounded,
        Role.parent => Icons.family_restroom_rounded,
      };
}

enum Att { present, absent, late }

extension AttX on Att {
  String get short => switch (this) { Att.present => 'P', Att.absent => 'A', Att.late => 'L' };
  String get label => switch (this) { Att.present => 'Present', Att.absent => 'Absent', Att.late => 'Late' };
}

enum FeeStatus { paid, due, overdue }

class Teacher {
  Teacher({required this.id, required this.name, required this.title, required this.subject, required this.dept, required this.position, required this.phone, required this.email, this.status = 'active', this.online = false, DateTime? joined})
      : joined = joined ?? DateTime(2019, 8, 1);
  final String id;
  String name, title, subject, dept, position, phone, email, status;
  bool online;
  DateTime joined;
  String get display => title.isEmpty ? name : '$title ${name.split(' ').last}';
}

class Student {
  Student({required this.id, required this.name, required this.section, required this.gender, required this.dob, required this.guardianId, required this.studentNo, this.status = 'active', this.phone = '', this.address = '123 Scranton Lane, PA 18503', this.blood = 'O Positive', this.allergies = 'None reported', this.stream = 'Science Stream'});
  final String id;
  String name, section, gender, status, phone, address, blood, allergies, stream, studentNo, guardianId;
  DateTime dob;
  int get age {
    final n = DateTime.now();
    var a = n.year - dob.year;
    if (n.month < dob.month || (n.month == dob.month && n.day < dob.day)) a--;
    return a;
  }
}

class Parent {
  Parent({required this.id, required this.name, required this.relation, required this.childIds, this.phone = '', this.occupation = '—', this.office = '—'});
  final String id;
  String name, relation, phone, occupation, office;
  List<String> childIds;
}

class SchoolClass {
  SchoolClass({required this.id, required this.name, required this.subject, required this.teacherId, required this.section, required this.room, required this.start, required this.end, required this.days, required this.icon, required this.color});
  final String id;
  String name, subject, teacherId, section, room;
  int start, end; // minutes from midnight
  List<int> days; // 1 = Mon … 5 = Fri
  IconData icon;
  Color color;
}

class Submission {
  Submission({required this.at, required this.text, this.grade, this.feedback});
  DateTime at;
  String text;
  int? grade;
  String? feedback;
}

class Assignment {
  Assignment({required this.id, required this.classId, required this.title, required this.desc, required this.due, required this.points, required this.created, Map<String, Submission>? submissions})
      : submissions = submissions ?? {};
  final String id;
  String classId, title, desc;
  DateTime due, created;
  int points;
  Map<String, Submission> submissions;
}

class Fee {
  Fee({required this.id, required this.studentId, required this.title, required this.amount, required this.due, required this.status, this.paidAt});
  final String id;
  String studentId, title;
  int amount;
  DateTime due;
  FeeStatus status;
  DateTime? paidAt, remindedAt;
  String? method, receipt;
}

class SchoolEvent {
  SchoolEvent({required this.id, required this.title, required this.date, required this.time, required this.place, required this.type});
  final String id;
  String title, time, place, type;
  DateTime date;
}

class Announcement {
  Announcement({required this.id, required this.title, required this.body, required this.audience, required this.at, required this.author});
  final String id;
  String title, body, audience, author; // audience: all | teacher | student | parent
  DateTime at;
}

class Message {
  Message(this.from, this.text, this.at);
  final String from, text;
  final DateTime at;
}

class ChatThread {
  ChatThread({required this.id, required this.members, List<Message>? messages}) : messages = messages ?? [];
  final String id;
  final List<String> members;
  final List<Message> messages;
  DateTime get lastAt => messages.isEmpty ? DateTime(2000) : messages.last.at;
}

class AppNotif {
  AppNotif({required this.id, required this.to, required this.icon, required this.color, required this.title, required this.body, required this.at, this.read = false, this.link});
  final String id, to, title, body; // to: role name or a user id
  final IconData icon;
  final Color color;
  final DateTime at;
  final String? link; // logical destination key
  bool read;
}

class Activity {
  Activity(this.icon, this.color, this.title, this.sub, this.at);
  final IconData icon;
  final Color color;
  final String title, sub;
  final DateTime at;
}

/// A generic "person" view used by chat, avatars and profile lookups.
class Person {
  Person(this.id, this.name, this.display, this.kind, {this.online = false, this.subtitle = ''});
  final String id, name, display, kind, subtitle;
  final bool online;
}

enum LeaveStatus { pending, approved, rejected }

class LeaveRequest {
  LeaveRequest({required this.id, required this.studentId, required this.from, required this.to, required this.reason, required this.type, required this.at, this.status = LeaveStatus.pending});
  final String id, studentId, reason, type; // type: Sick | Family | Travel | Other
  final DateTime from, to, at;
  LeaveStatus status;
  String? decidedBy, note;
  DateTime? decidedAt;
  bool covers(DateTime d) {
    final x = DateTime(d.year, d.month, d.day);
    return !x.isBefore(DateTime(from.year, from.month, from.day)) && !x.isAfter(DateTime(to.year, to.month, to.day));
  }

  int get days => DateTime(to.year, to.month, to.day).difference(DateTime(from.year, from.month, from.day)).inDays + 1;
}

/// A sign-in account. Demo accounts are seeded in [AppStore]; Register adds more.
class Account {
  Account({required this.email, required this.password, required this.role, required this.name, this.loginId});
  final String email, name;
  final String? loginId; // e.g. student number, can be used instead of email
  String password;
  final Role role;
}
