using System.Security.Claims;
using EduConnect.Web.Components;
using EduConnect.Web.Services;
using Microsoft.AspNetCore.Authentication;
using Microsoft.AspNetCore.Authentication.Cookies;
using Microsoft.AspNetCore.DataProtection;
using Microsoft.AspNetCore.HttpOverrides;

var builder = WebApplication.CreateBuilder(args);

// Hosting: many hosts (Render, Railway, Fly.io…) give the port in PORT and put HTTPS in front of the app.
if (Environment.GetEnvironmentVariable("PORT") is { Length: > 0 } port && Environment.GetEnvironmentVariable("ASPNETCORE_URLS") is null)
    builder.WebHost.UseUrls($"http://0.0.0.0:{port}");
builder.Services.Configure<ForwardedHeadersOptions>(o =>
{
    o.ForwardedHeaders = ForwardedHeaders.XForwardedFor | ForwardedHeaders.XForwardedProto | ForwardedHeaders.XForwardedHost;
    o.KnownIPNetworks.Clear(); // the host's proxy address isn't known in advance
    o.KnownProxies.Clear();
});

// Keys that encrypt the login cookie. Keep them in a folder that survives restarts/redeploys
// (DataProtection:KeysPath, e.g. a mounted disk) or everyone is logged out on every deploy.
var dp = builder.Services.AddDataProtection().SetApplicationName("EduConnect.Web");
if (builder.Configuration["DataProtection:KeysPath"] is { Length: > 0 } keys)
    dp.PersistKeysToFileSystem(new DirectoryInfo(keys));

builder.Services.AddRazorComponents().AddInteractiveServerComponents();

builder.Services.AddAuthentication(CookieAuthenticationDefaults.AuthenticationScheme)
    .AddCookie(o =>
    {
        o.LoginPath = "/login";
        o.AccessDeniedPath = "/";
        o.Cookie.Name = "educonnect.auth";
        o.Cookie.HttpOnly = true;
        o.Cookie.SameSite = SameSiteMode.Lax;
        o.Cookie.SecurePolicy = CookieSecurePolicy.SameAsRequest; // HTTPS-only cookie when the site runs on HTTPS
        o.ExpireTimeSpan = TimeSpan.FromDays(7);
        o.SlidingExpiration = true;
    });
builder.Services.AddAuthorization();
builder.Services.AddCascadingAuthenticationState();

var server = ApiServer.From(builder.Configuration);
builder.Services.AddSingleton(server);
builder.Services.AddHttpClient<ApiClient>(c => { c.BaseAddress = server.Url; c.Timeout = TimeSpan.FromSeconds(20); });
builder.Services.AddHttpClient("live", c => { c.BaseAddress = server.Url; c.Timeout = TimeSpan.FromSeconds(45); });
builder.Services.AddSingleton<LiveBus>();
builder.Services.AddHostedService<LiveListener>();
builder.Services.AddScoped<UiState>();

var app = builder.Build();
app.Logger.LogInformation("Using API: {Name} ({Url})", server.Name, server.Url);
if (!server.IsLocal && string.IsNullOrEmpty(server.ServiceKey))
    app.Logger.LogWarning("No service key for {Name}: live updates won't work. Set Api:ServiceKeys:{Name} (env Api__ServiceKeys__{Name}).", server.Name, server.Name, server.Name);

app.UseForwardedHeaders();

if (!app.Environment.IsDevelopment())
{
    app.UseExceptionHandler("/Error", createScopeForErrors: true);
    app.UseHsts();
}
app.UseStatusCodePagesWithReExecute("/not-found", createScopeForStatusCodePages: true);

app.UseAuthentication();

// Someone signed in with a one-time password from the office must choose their own password first.
app.Use(async (ctx, next) =>
{
    var path = ctx.Request.Path;
    if (ctx.User.HasClaim(ApiClient.MustChangeClaim, "1") && HttpMethods.IsGet(ctx.Request.Method)
        && !path.StartsWithSegments("/account") && !path.StartsWithSegments("/_framework") && !path.StartsWithSegments("/_blazor")
        && !path.StartsWithSegments("/_content") && !Path.HasExtension(path.Value))
    {
        ctx.Response.Redirect("/account/password");
        return;
    }
    await next();
});

app.UseAuthorization();
app.UseAntiforgery();

// Sign out: end the API session too. GET (with ?expired=1) is used when the API no longer accepts the session.
async Task<IResult> SignOut(HttpContext ctx, ApiClient api, string? expired)
{
    var token = ctx.User.FindFirstValue(ApiClient.TokenClaim);
    if (token != null)
    {
        try { await api.WithToken(token).PostAsync("auth/logout"); } catch (ApiException) { }
    }
    await ctx.SignOutAsync(CookieAuthenticationDefaults.AuthenticationScheme);
    return Results.Redirect(expired == "1" ? "/login?expired=1" : "/login");
}
app.MapGet("/healthz", (LiveBus bus) => Results.Ok(new { ok = true, api = server.Url.ToString(), live = bus.Connected })).AllowAnonymous();
app.MapPost("/account/logout", SignOut);
app.MapGet("/account/logout", SignOut);

app.MapStaticAssets();
app.MapRazorComponents<App>().AddInteractiveServerRenderMode();

app.Run();
