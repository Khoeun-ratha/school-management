using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Security.Claims;
using System.Text.Json;
using System.Text.Json.Serialization;
using Microsoft.AspNetCore.Components.Authorization;

namespace EduConnect.Web.Services;

/// <summary>An error returned by the Python API, with a message that can be shown to the user.</summary>
public class ApiException(int status, string message) : Exception(message)
{
    public int Status { get; } = status;

    public static async Task<ApiException> FromAsync(HttpResponseMessage res)
    {
        var msg = res.ReasonPhrase ?? "Request failed";
        try
        {
            using var doc = JsonDocument.Parse(await res.Content.ReadAsStringAsync());
            if (doc.RootElement.TryGetProperty("detail", out var d))
            {
                if (d.ValueKind == JsonValueKind.String) msg = d.GetString()!;
                else if (d.ValueKind == JsonValueKind.Array && d.GetArrayLength() > 0)
                {
                    var e = d[0];
                    var field = e.TryGetProperty("loc", out var loc) && loc.GetArrayLength() > 0 ? loc[loc.GetArrayLength() - 1].ToString().Replace('_', ' ') : "";
                    var text = e.TryGetProperty("msg", out var m) ? m.GetString() : "Invalid value";
                    msg = string.IsNullOrEmpty(field) ? text! : Readable($"{char.ToUpper(field[0])}{field[1..]}", text!);
                }
            }
        }
        catch (JsonException) { }
        return new ApiException((int)res.StatusCode, msg);
    }

    /// <summary>Turns the API's validation messages ("String should have at least 3 characters") into plain sentences.</summary>
    private static string Readable(string field, string text) => text switch
    {
        "Field required" or "String should have at least 1 character" => $"{field} is required",
        _ when text.StartsWith("String should have ") => $"{field} must have {text["String should have ".Length..]}",
        _ when text.StartsWith("Input should be ") => $"{field} must be {text["Input should be ".Length..]}",
        _ => $"{field}: {text}",
    };
}

/// <summary>Typed client for the EduConnect Python API. Sends the signed-in user's API token.</summary>
public class ApiClient(HttpClient http, AuthenticationStateProvider auth)
{
    public static readonly JsonSerializerOptions Json = new(JsonSerializerDefaults.Web)
    {
        PropertyNamingPolicy = JsonNamingPolicy.SnakeCaseLower,
        NumberHandling = JsonNumberHandling.AllowReadingFromString,
    };

    public const string TokenClaim = "api_token";
    public const string MustChangeClaim = "must_change_password";

    /// <summary>Only same-site paths ("/x"), never "//host" or "/\host", which browsers treat as another site.</summary>
    public static string SafeReturnUrl(string? url) =>
        !string.IsNullOrEmpty(url) && url[0] == '/' && (url.Length == 1 || (url[1] != '/' && url[1] != '\\')) ? url : "/";

    private string? _token;

    /// <summary>Use an explicit token (e.g. right after login, before the cookie exists).</summary>
    public ApiClient WithToken(string? token)
    {
        _token = token;
        return this;
    }

    private async Task<string?> TokenAsync()
    {
        if (_token != null) return _token;
        try
        {
            var state = await auth.GetAuthenticationStateAsync();
            return state.User.FindFirstValue(TokenClaim);
        }
        catch (InvalidOperationException)
        {
            return null; // no auth state available (e.g. static login page)
        }
    }

    private async Task<HttpResponseMessage> SendAsync(HttpMethod method, string url, object? body)
    {
        using var req = new HttpRequestMessage(method, url);
        var token = await TokenAsync();
        if (!string.IsNullOrEmpty(token)) req.Headers.Authorization = new AuthenticationHeaderValue("Bearer", token);
        if (body != null) req.Content = JsonContent.Create(body, options: Json);
        HttpResponseMessage res;
        try
        {
            res = await http.SendAsync(req);
        }
        catch (HttpRequestException)
        {
            throw new ApiException(503, "The EduConnect API is not running. Start it with start.ps1 (or see README).");
        }
        catch (TaskCanceledException)
        {
            throw new ApiException(504, "The EduConnect API took too long to answer. Please try again.");
        }
        if (!res.IsSuccessStatusCode) throw await ApiException.FromAsync(res);
        return res;
    }

    public async Task<T> GetAsync<T>(string url) => await ReadAsync<T>(await SendAsync(HttpMethod.Get, url, null));
    public async Task<T> PostAsync<T>(string url, object? body = null) => await ReadAsync<T>(await SendAsync(HttpMethod.Post, url, body ?? new { }));
    public async Task<T> PutAsync<T>(string url, object body) => await ReadAsync<T>(await SendAsync(HttpMethod.Put, url, body));
    public async Task PostAsync(string url, object? body = null) => (await SendAsync(HttpMethod.Post, url, body ?? new { })).Dispose();
    public async Task PutAsync(string url, object body) => (await SendAsync(HttpMethod.Put, url, body)).Dispose();
    public async Task DeleteAsync(string url) => (await SendAsync(HttpMethod.Delete, url, null)).Dispose();

    private static async Task<T> ReadAsync<T>(HttpResponseMessage res)
    {
        using (res) return (await res.Content.ReadFromJsonAsync<T>(Json))!;
    }

    public static string Q(string s) => Uri.EscapeDataString(s);
}
