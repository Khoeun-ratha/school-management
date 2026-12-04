using System.Globalization;

namespace EduConnect.Web.Services;

public static class Fmt
{
    static readonly CultureInfo Us = CultureInfo.GetCultureInfo("en-US");
    public static readonly string[] Days = ["", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday"];

    public static string Money(double v) => v.ToString("C0", Us);
    public static string Money2(double v) => v.ToString("C2", Us);
    public static string Date(DateOnly d) => d.ToString("MMM d, yyyy", Us);
    public static string Date(DateTime d) => d.ToString("MMM d, yyyy", Us);
    public static string Short(DateOnly d) => d.ToString("MMM d", Us);
    public static string DateTimeShort(DateTime d) => d.ToString("MMM d, h:mm tt", Us);
    public static string Clock(int minutes) => new TimeOnly(minutes / 60 % 24, minutes % 60).ToString("h:mm tt", Us);
    public static string Pct(double? v) => v is null ? "–" : $"{v:0.#}%";
    public static string Num(double? v) => v is null ? "–" : $"{v:0.#}";
    public static DateOnly Today => DateOnly.FromDateTime(DateTime.Now);

    public static string Ago(DateTime t)
    {
        var s = DateTime.Now - t;
        if (s.TotalSeconds < 60) return "just now";
        if (s.TotalMinutes < 60) return $"{(int)s.TotalMinutes}m ago";
        if (s.TotalHours < 24) return $"{(int)s.TotalHours}h ago";
        if (s.TotalDays < 7) return $"{(int)s.TotalDays}d ago";
        return Date(t);
    }

    public static string Due(DateTime due)
    {
        var d = (due.Date - DateTime.Today).Days;
        return d switch
        {
            < 0 => $"Overdue by {-d}d",
            0 => "Due today",
            1 => "Due tomorrow",
            _ => $"Due in {d} days",
        };
    }

    public static string Att(string? s) => s switch { "P" => "Present", "A" => "Absent", "L" => "Late", _ => "Not marked" };
    public static string AttKind(string? s) => s switch { "P" => "green", "A" => "red", "L" => "amber", _ => "gray" };
    public static string FeeKind(string s) => s switch { "paid" => "green", "overdue" => "red", _ => "amber" };
    public static string LeaveKind(string s) => s switch { "approved" => "green", "declined" => "red", _ => "amber" };
    public static string Cap(string s) => string.IsNullOrEmpty(s) ? s : char.ToUpper(s[0]) + s[1..];
    public static string GradeKind(double? avg) => avg switch { null => "gray", >= 85 => "green", >= 70 => "blue", >= 60 => "amber", _ => "red" };

    public static string Initials(string name)
    {
        var parts = name.Split(' ', StringSplitOptions.RemoveEmptyEntries);
        return parts.Length switch { 0 => "?", 1 => parts[0][..1].ToUpper(), _ => (parts[0][..1] + parts[^1][..1]).ToUpper() };
    }

    public static string SubjectColor(string s) => s switch
    {
        "Mathematics" => "#3B82FF", "Physics" => "#8B5CF6", "English" => "#F59E0B",
        "Chemistry" => "#14B8A6", "Biology" => "#22C55E", "History" => "#EF4444", _ => "#64748B",
    };

    public static string SubjectIcon(string s) => s switch
    {
        "Mathematics" => "calculate", "Physics" => "bolt", "English" => "menu_book",
        "Chemistry" => "science", "Biology" => "biotech", "History" => "history_edu", _ => "school",
    };

    public static string NotifIcon(string? i) => i switch
    {
        "fees" => "payments", "attendance" => "fact_check", "leave" => "event_busy", "task" => "assignment",
        "grade" => "grade", "announcement" => "campaign", "event" => "event", "schedule" => "calendar_month",
        "user" => "person_add", "teacher" => "badge", "check" => "check_circle", "school" => "school", "key" => "key",
        _ => "notifications",
    };
}
