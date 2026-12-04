using System.Text.Json;

namespace EduConnect.Web.Services;

public record LiveNotice(int UserId, string Title, string Body, string Link);

/// <summary>In-process fan-out of live events from the API to every open browser (Blazor circuit).</summary>
public class LiveBus
{
    public event Action<string>? Changed;
    public event Action<LiveNotice>? Notified;
    public bool Connected { get; private set; }
    public event Action? ConnectionChanged;

    public void SetConnected(bool value)
    {
        if (Connected == value) return;
        Connected = value;
        ConnectionChanged?.Invoke();
    }

    public void Raise(JsonElement msg)
    {
        var type = msg.TryGetProperty("type", out var t) ? t.GetString() : null;
        if (type == "change")
        {
            Changed?.Invoke(msg.GetProperty("topic").GetString() ?? "");
        }
        else if (type == "notify")
        {
            Notified?.Invoke(new LiveNotice(msg.GetProperty("user_id").GetInt32(), msg.GetProperty("title").GetString() ?? "",
                msg.TryGetProperty("body", out var b) ? b.GetString() ?? "" : "", msg.TryGetProperty("link", out var l) ? l.GetString() ?? "/" : "/"));
            Changed?.Invoke("notifications");
        }
    }
}

/// <summary>
/// Long-polls the API's /changes endpoint and forwards events to <see cref="LiveBus"/>.
/// Each request waits up to 25 s for new changes, so it also works when the API runs on Vercel.
/// </summary>
public class LiveListener(IHttpClientFactory factory, LiveBus bus, ApiServer server, ILogger<LiveListener> log) : BackgroundService
{
    protected override async Task ExecuteAsync(CancellationToken stop)
    {
        long? last = null;
        var wasUp = false;
        while (!stop.IsCancellationRequested)
        {
            try
            {
                var http = factory.CreateClient("live");
                using var req = new HttpRequestMessage(HttpMethod.Get, last is null ? "changes" : $"changes?since={last}&wait=25");
                req.Headers.Add("X-Service-Key", server.ServiceKey ?? "");
                using var res = await http.SendAsync(req, stop);
                if (res.StatusCode == System.Net.HttpStatusCode.Unauthorized)
                    throw new InvalidOperationException("The API refused the service key (set Api:ServiceKeys:" + server.Name + ")");
                res.EnsureSuccessStatusCode();
                using var doc = JsonDocument.Parse(await res.Content.ReadAsStringAsync(stop));
                if (last is not null)
                    foreach (var e in doc.RootElement.GetProperty("events").EnumerateArray()) bus.Raise(e);
                last = doc.RootElement.GetProperty("last").GetInt64();
                bus.SetConnected(true);
                if (!wasUp) log.LogInformation("Connected to API live updates at {Url}", server.Url);
                wasUp = true;
                continue;
            }
            catch (OperationCanceledException) when (stop.IsCancellationRequested) { break; }
            catch (Exception ex)
            {
                if (wasUp) log.LogWarning("Live updates lost: {Message}", ex.Message);
                else log.LogDebug("Live updates unavailable: {Message}", ex.Message);
                wasUp = false;
            }
            bus.SetConnected(false);
            try { await Task.Delay(3000, stop); } catch (OperationCanceledException) { break; }
        }
    }
}
