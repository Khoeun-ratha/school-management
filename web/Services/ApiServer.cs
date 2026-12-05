namespace EduConnect.Web.Services;

/// <summary>
/// Which EduConnect API this website uses. Set in appsettings.json:
/// <code>"Api": { "Server": "local", "Servers": { "local": "http://127.0.0.1:8000/" } }</code>
/// The service key is read from <c>Api:ServiceKeys:{name}</c>; start.ps1 passes the one from api\.env.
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
