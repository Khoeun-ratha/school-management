using System.Security.Claims;
using EduConnect.Web.Components;
using EduConnect.Web.Services;
using Microsoft.AspNetCore.Authentication;
using Microsoft.AspNetCore.Authentication.Cookies;

var builder = WebApplication.CreateBuilder(args);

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
async Task<IResult> SignOut(HttpContext ctx, ApiClient api, bool? expired)
{
    var token = ctx.User.FindFirstValue(ApiClient.TokenClaim);
    if (token != null)
    {
        try { await api.WithToken(token).PostAsync("auth/logout"); } catch (ApiException) { }
    }
    await ctx.SignOutAsync(CookieAuthenticationDefaults.AuthenticationScheme);
    return Results.Redirect(expired == true ? "/login?expired=1" : "/login");
}
app.MapPost("/account/logout", SignOut);
app.MapGet("/account/logout", SignOut);

app.MapStaticAssets();
app.MapRazorComponents<App>().AddInteractiveServerRenderMode();

app.Run();
