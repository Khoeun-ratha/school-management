using System.Security.Claims;
using EduConnect.Web.Services;
using Microsoft.AspNetCore.Components;
using Microsoft.AspNetCore.Components.Authorization;

namespace EduConnect.Web.Components.Shared;

/// <summary>Signed-in user, read from the auth cookie claims.</summary>
public record CurrentUser(int Id, string Name, string Role, string Email)
{
    public bool IsAdmin => Role == "admin";
    public bool IsTeacher => Role == "teacher";
    public bool IsStudent => Role == "student";
    public bool IsParent => Role == "parent";
    public bool IsStaff => IsAdmin || IsTeacher;

    public static CurrentUser From(ClaimsPrincipal p) => new(
        int.TryParse(p.FindFirstValue(ClaimTypes.NameIdentifier), out var id) ? id : 0,
        p.FindFirstValue(ClaimTypes.Name) ?? "",
        p.FindFirstValue(ClaimTypes.Role) ?? "",
        p.FindFirstValue(ClaimTypes.Email) ?? "");
}

/// <summary>
/// Base class for pages: loads data from the API and reloads automatically whenever the API reports a change
/// (so every open browser stays in sync in real time).
/// </summary>
public class AppPage : ComponentBase, IDisposable
{
    [Inject] protected ApiClient Api { get; set; } = default!;
    [Inject] protected LiveBus Bus { get; set; } = default!;
    [Inject] protected UiState Ui { get; set; } = default!;
    [Inject] protected NavigationManager Nav { get; set; } = default!;
    [CascadingParameter] private Task<AuthenticationState>? AuthState { get; set; }

    protected CurrentUser Me { get; private set; } = new(0, "", "", "");
    protected bool Loading { get; private set; } = true;
    protected string? LoadError { get; private set; }
    protected bool Busy { get; set; }

    protected override async Task OnInitializedAsync()
    {
        if (AuthState != null) Me = CurrentUser.From((await AuthState).User);
        Bus.Changed += OnLiveChange;
        Ui.Changed += OnUiChanged;
        await ReloadAsync();
        await OnLoadedAsync();
    }

    /// <summary>The record in the page's address (e.g. the id in /tasks/5). When it changes, the page loads the new record.</summary>
    protected virtual object? PageKey => null;

    /// <summary>Clears what belongs to the previous record before the new one loads.</summary>
    protected virtual void OnPageKeyChanged() { }

    private object? _pageKey;
    private bool _pageKeySet;

    protected override async Task OnParametersSetAsync()
    {
        var same = !_pageKeySet || Equals(_pageKey, PageKey); // the first time, OnInitializedAsync has just loaded it
        _pageKeySet = true;
        _pageKey = PageKey;
        if (same) return;
        OnPageKeyChanged();
        await ReloadAsync();
    }

    /// <summary>Runs once after the first load (e.g. open a dialog requested in the URL).</summary>
    protected virtual Task OnLoadedAsync() => Task.CompletedTask;

    /// <summary>Fetch the page's data.</summary>
    protected virtual Task LoadAsync() => Task.CompletedTask;

    /// <summary>Which live topics should trigger a reload. Return false while the user is editing.</summary>
    protected virtual bool ReloadOn(string topic) => true;

    /// <summary>Called when the parent's selected child changes.</summary>
    protected virtual bool ReloadOnChildChange => false;

    protected async Task ReloadAsync()
    {
        try
        {
            await LoadAsync();
            LoadError = null;
        }
        catch (ApiException ex) when (ex.Status == 401)
        {
            Nav.NavigateTo("/account/logout?expired=1", forceLoad: true);
        }
        catch (ApiException ex)
        {
            LoadError = ex.Message;
        }
        finally
        {
            Loading = false;
        }
    }

    private int? _lastChild;

    private void OnUiChanged()
    {
        if (!ReloadOnChildChange || Ui.ChildId == _lastChild) return;
        _lastChild = Ui.ChildId;
        _ = InvokeAsync(async () => { await ReloadAsync(); StateHasChanged(); });
    }

    private void OnLiveChange(string topic)
    {
        if (!ReloadOn(topic)) return;
        _ = InvokeAsync(async () =>
        {
            await ReloadAsync();
            StateHasChanged();
        });
    }

    /// <summary>Runs an action against the API, showing a toast on success or the API's error message on failure.</summary>
    protected async Task<bool> Run(Func<Task> action, string? success = null)
    {
        if (Busy) return false;
        Busy = true;
        try
        {
            await action();
            if (success != null) Ui.Show(success);
            return true;
        }
        catch (ApiException ex) when (ex.Status == 401)
        {
            Nav.NavigateTo("/account/logout?expired=1", forceLoad: true);
            return false;
        }
        catch (ApiException ex)
        {
            Ui.Show(ex.Message, error: true);
            return false;
        }
        finally
        {
            Busy = false;
        }
    }

    /// <summary>The parent's currently selected child (defaults to the first).</summary>
    protected int? ChildId(IReadOnlyList<StudentDto> children)
    {
        if (children.Count == 0) return null;
        return children.Any(c => c.Id == Ui.ChildId) ? Ui.ChildId : children[0].Id;
    }

    public virtual void Dispose()
    {
        Bus.Changed -= OnLiveChange;
        Ui.Changed -= OnUiChanged;
        GC.SuppressFinalize(this);
    }
}
