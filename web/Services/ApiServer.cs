namespace EduConnect.Web.Services;

/// <summary>
/// Which EduConnect API this website uses. Set in appsettings.json:
/// <code>"Api": { "Server": "local" | "online", "Servers": { "local": "...", "online": "..." } }</code>
/// The service key for each server is read from <c>Api:ServiceKeys:{name}</c>; keep the online one in
/// user-secrets (<c>dotnet user-secrets set "Api:ServiceKeys:online" "..."</c>), not in this file.
/// </summary>
public record ApiServer(string Name, Uri Url, string? ServiceKey)
{
    public bool IsLocal => Url.IsLoopback;
    public string Label => IsLocal ? "Local server" : $"Online · {Url.Host}";

    public static ApiServer From(IConfiguration cfg)
    {
        var name = cfg["Api:Server"] ?? "local";
        var url = cfg[$"Api:Servers:{name}"] ?? cfg["Api:BaseUrl"]
                  ?? throw new InvalidOperationException($"No URL configured for Api:Servers:{name} in appsettings.json");
        if (!url.EndsWith('/')) url += "/";
        return new ApiServer(name, new Uri(url), cfg[$"Api:ServiceKeys:{name}"] ?? cfg["Api:ServiceKey"]);
    }
}
