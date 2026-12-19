namespace EduConnect.Web.Services;

// DTOs mirroring the Python API (snake_case JSON is mapped by ApiClient's naming policy).

public class UserDto
{
    public int Id { get; set; }
    public string Name { get; set; } = "";
    public string Email { get; set; } = "";
    public string Role { get; set; } = "";
    public string? Phone { get; set; }
    public string? LoginId { get; set; }
    public string Status { get; set; } = "";
    public DateTime? CreatedAt { get; set; }
    public List<string> Linked { get; set; } = [];
    public bool MustChangePassword { get; set; }
    public bool Locked { get; set; }
    public bool ResetRequested { get; set; }
}

public class LoginResult
{
    public string Token { get; set; } = "";
    public UserDto User { get; set; } = new();
}

public class PasswordChangeResult
{
    public int SignedOutDevices { get; set; }
}

public class MeDto : UserDto
{
    public TeacherDto? Teacher { get; set; }
    public StudentDto? Student { get; set; }
    public List<StudentDto> Children { get; set; } = [];
}

public class Credential
{
    public string Role { get; set; } = "";
    public string Login { get; set; } = "";
    public string Password { get; set; } = "";
    public string Name { get; set; } = "";
}

public class ParentRef
{
    public int Id { get; set; }
    public string Name { get; set; } = "";
    public string Email { get; set; } = "";
    public string? Phone { get; set; }
}

public class AttSummary
{
    public int Present { get; set; }
    public int Late { get; set; }
    public int Absent { get; set; }
    public int Total { get; set; }
    public double? Rate { get; set; }
}

public class GradeRow
{
    public int StudentId { get; set; }
    public string Name { get; set; } = "";
    public string Subject { get; set; } = "";
    public double? Term1 { get; set; }
    public double? Mid { get; set; }
    public double? Term2 { get; set; }
    public double? Average { get; set; }
    public string Letter { get; set; } = "-";
    public bool Published { get; set; }
}

public class DayRecord
{
    public DateOnly Date { get; set; }
    public string Status { get; set; } = "";
    public string? MarkedBy { get; set; }
}

public class StudentDto
{
    public int Id { get; set; }
    public int? UserId { get; set; }
    public string StudentNo { get; set; } = "";
    public string Name { get; set; } = "";
    public string Section { get; set; } = "";
    public string? Dob { get; set; }
    public string? Gender { get; set; }
    public string Status { get; set; } = "";
    public string? EnrolledAt { get; set; }
    public string? LoginEmail { get; set; }
    public List<ParentRef> Parents { get; set; } = [];
}

public class StudentListItem : StudentDto
{
    public double? Attendance { get; set; }
}

public class StudentDetail : StudentDto
{
    public AttSummary Attendance { get; set; } = new();
    public List<GradeRow> Grades { get; set; } = [];
    public double? Gpa { get; set; }
    public int? Rank { get; set; }
    public List<FeeDto> Fees { get; set; } = [];
    public List<DayRecord> RecentAttendance { get; set; } = [];
}

public class CreatedStudent
{
    public StudentDto Student { get; set; } = new();
    public List<Credential> Credentials { get; set; } = [];
}

public class TeacherDto
{
    public int Id { get; set; }
    public int? UserId { get; set; }
    public string Name { get; set; } = "";
    public string Email { get; set; } = "";
    public string? Phone { get; set; }
    public string Subject { get; set; } = "";
    public string Status { get; set; } = "";
    public List<string> Sections { get; set; } = [];
    public int Periods { get; set; }
    public List<ClassDto> Classes { get; set; } = [];
}

public class CreatedTeacher
{
    public TeacherDto Teacher { get; set; } = new();
    public List<Credential> Credentials { get; set; } = [];
}

public class ClassDto
{
    public int Id { get; set; }
    public string Subject { get; set; } = "";
    public int TeacherId { get; set; }
    public string TeacherName { get; set; } = "";
    public string Section { get; set; } = "";
    public string Room { get; set; } = "";
    public int Day { get; set; }
    public int Start { get; set; }
    public int End { get; set; }
    public bool Marked { get; set; }
}

public class SectionsDto
{
    public List<string> Sections { get; set; } = [];
    public List<string> All { get; set; } = [];
    public List<string> Subjects { get; set; } = [];
}

public class SheetRow
{
    public int StudentId { get; set; }
    public string Name { get; set; } = "";
    public string StudentNo { get; set; } = "";
    public string? Status { get; set; }
    public bool Saved { get; set; }
    public bool OnLeave { get; set; }
    public string? MarkedBy { get; set; }
}

public class AttendanceSaved
{
    public List<string> Absent { get; set; } = [];
    public List<string> Late { get; set; } = [];
    public int Alerted { get; set; }
}

public class StudentAttendance
{
    public AttSummary Summary { get; set; } = new();
    public List<DayRecord> Records { get; set; } = [];
    public List<LeaveDto> Leaves { get; set; } = [];
}

public class SubmissionDto
{
    public int Id { get; set; }
    public int AssignmentId { get; set; }
    public int StudentId { get; set; }
    public string? Text { get; set; }
    public DateTime SubmittedAt { get; set; }
    public int? Score { get; set; }
    public string? Feedback { get; set; }
    public DateTime? GradedAt { get; set; }
}

public class RosterRow
{
    public int StudentId { get; set; }
    public string Name { get; set; } = "";
    public SubmissionDto? Submission { get; set; }
}

public class AssignmentDto
{
    public int Id { get; set; }
    public int TeacherId { get; set; }
    public string TeacherName { get; set; } = "";
    public string Subject { get; set; } = "";
    public string Section { get; set; } = "";
    public string Title { get; set; } = "";
    public string? Description { get; set; }
    public DateTime Due { get; set; }
    public int MaxScore { get; set; }
    public DateTime CreatedAt { get; set; }
    public int Students { get; set; }
    public int Submitted { get; set; }
    public int Graded { get; set; }
    public SubmissionDto? Submission { get; set; }
    public List<RosterRow> Roster { get; set; } = [];
}

public class Gradebook
{
    public string Section { get; set; } = "";
    public string Subject { get; set; } = "";
    public List<GradeRow> Rows { get; set; } = [];
}

public class FeeDto
{
    public int Id { get; set; }
    public int StudentId { get; set; }
    public string StudentName { get; set; } = "";
    public string StudentNo { get; set; } = "";
    public string Section { get; set; } = "";
    public string Title { get; set; } = "";
    public double Amount { get; set; }
    public DateOnly Due { get; set; }
    public DateTime? PaidAt { get; set; }
    public string? Method { get; set; }
    public string? ReceiptNo { get; set; }
    public DateTime? RemindedAt { get; set; }
    public string Status { get; set; } = "";
}

public class LeaveDto
{
    public int Id { get; set; }
    public int StudentId { get; set; }
    public string StudentName { get; set; } = "";
    public string Section { get; set; } = "";
    public int RequestedBy { get; set; }
    public string RequestedByName { get; set; } = "";
    public DateOnly FromDate { get; set; }
    public DateOnly ToDate { get; set; }
    public int Days { get; set; }
    public string Type { get; set; } = "";
    public string Reason { get; set; } = "";
    public string Status { get; set; } = "";
    public string? DecidedBy { get; set; }
    public string? Note { get; set; }
    public DateTime CreatedAt { get; set; }
    public DateTime? DecidedAt { get; set; }
}

public class AnnouncementDto
{
    public int Id { get; set; }
    public string Title { get; set; } = "";
    public string Body { get; set; } = "";
    public string Audience { get; set; } = "";
    public int? AuthorId { get; set; }
    public string AuthorName { get; set; } = "";
    public DateTime CreatedAt { get; set; }
}

public class EventDto
{
    public int Id { get; set; }
    public string Title { get; set; } = "";
    public DateOnly Date { get; set; }
    public string? Time { get; set; }
    public string? Location { get; set; }
    public string? Description { get; set; }
    public string Category { get; set; } = "";
}

public class ContactDto
{
    public int Id { get; set; }
    public string Name { get; set; } = "";
    public string Role { get; set; } = "";
    public string Detail { get; set; } = "";
}

public class MessageDto
{
    public int Id { get; set; }
    public int FromId { get; set; }
    public int ToId { get; set; }
    public string Text { get; set; } = "";
    public DateTime SentAt { get; set; }
    public int Read { get; set; }
}

public class ThreadDto
{
    public ContactDto User { get; set; } = new();
    public MessageDto Last { get; set; } = new();
    public int Unread { get; set; }
}

public class ConversationDto
{
    public ContactDto User { get; set; } = new();
    public List<MessageDto> Messages { get; set; } = [];
}

public class NotificationDto
{
    public int Id { get; set; }
    public string Title { get; set; } = "";
    public string? Body { get; set; }
    public string? Icon { get; set; }
    public string? Link { get; set; }
    public DateTime CreatedAt { get; set; }
    public int Read { get; set; }
}

public class NotificationsDto
{
    public int Unread { get; set; }
    public int UnreadMessages { get; set; }
    public List<NotificationDto> Items { get; set; } = [];
}

public class ActivityDto
{
    public int Id { get; set; }
    public string Text { get; set; } = "";
    public string? Icon { get; set; }
    public DateTime CreatedAt { get; set; }
}

public class RecentGrade
{
    public string Title { get; set; } = "";
    public string Subject { get; set; } = "";
    public int MaxScore { get; set; }
    public int Score { get; set; }
    public DateTime? GradedAt { get; set; }
}

public class ChildCard
{
    public StudentDto Student { get; set; } = new();
    public AttSummary Attendance { get; set; } = new();
    public string? TodayStatus { get; set; }
    public bool OnLeaveToday { get; set; }
    public double? Gpa { get; set; }
    public int? Rank { get; set; }
    public List<ClassDto> ClassesToday { get; set; } = [];
    public double Outstanding { get; set; }
    public List<AssignmentDto> TasksDue { get; set; } = [];
    public List<RecentGrade> RecentGrades { get; set; } = [];
}

public class DashboardDto
{
    public string Role { get; set; } = "";
    public List<AnnouncementDto> Announcements { get; set; } = [];
    public List<EventDto> Events { get; set; } = [];
    public int UnreadMessages { get; set; }
    // admin
    public int Students { get; set; }
    public int Teachers { get; set; }
    public int Classes { get; set; }
    public double? AttendanceRate { get; set; }
    public int AbsentToday { get; set; }
    public int MarkedToday { get; set; }
    public double Collected { get; set; }
    public double Outstanding { get; set; }
    public int OverdueCount { get; set; }
    public int PendingLeaves { get; set; }
    public int PendingAccounts { get; set; }
    public List<ActivityDto> Activity { get; set; } = [];
    // teacher
    public List<ClassDto> ClassesToday { get; set; } = [];
    public int MyStudents { get; set; }
    public int ToGrade { get; set; }
    public List<AssignmentDto> Assignments { get; set; } = [];
    // student / parent
    public ChildCard? Child { get; set; }
    public List<ChildCard> Children { get; set; } = [];
}

public class SectionRate
{
    public string Section { get; set; } = "";
    public int Students { get; set; }
    public double? Rate { get; set; }
}

public class SubjectAvg
{
    public string Subject { get; set; } = "";
    public double? Average { get; set; }
}

public class FeeByTitle
{
    public string Title { get; set; } = "";
    public double Billed { get; set; }
    public double Collected { get; set; }
}

public class TrendPoint
{
    public DateOnly Date { get; set; }
    public double Rate { get; set; }
}

public class TopStudent
{
    public string Name { get; set; } = "";
    public string Section { get; set; } = "";
    public double Average { get; set; }
    public int Days { get; set; }
}

public class ReportsDto
{
    public List<SectionRate> AttendanceBySection { get; set; } = [];
    public List<SubjectAvg> Subjects { get; set; } = [];
    public List<FeeByTitle> FeesByTitle { get; set; } = [];
    public List<TrendPoint> AttendanceTrend { get; set; } = [];
    public List<TopStudent> TopStudents { get; set; } = [];
    [System.Text.Json.Serialization.JsonPropertyName("absentees_30d")]
    public List<TopStudent> Absentees30d { get; set; } = [];
}

public class RegisterResult
{
    public string Status { get; set; } = "";
}
