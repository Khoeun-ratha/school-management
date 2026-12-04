namespace EduConnect.Web.Services;

public record Toast(Guid Id, string Text, bool Error, string? Link = null, string? Title = null);

/// <summary>Per-browser-tab UI state: toasts and the parent's selected child.</summary>
public class UiState
{
    public List<Toast> Toasts { get; } = [];
    public event Action? Changed;
    public int? ChildId { get; private set; }

    public void SelectChild(int id)
    {
        ChildId = id;
        Changed?.Invoke();
    }

    public void Show(string text, bool error = false, string? link = null, string? title = null)
    {
        var t = new Toast(Guid.NewGuid(), text, error, link, title);
        lock (Toasts) Toasts.Add(t);
        Changed?.Invoke();
        _ = Task.Delay(error ? 6000 : 4500).ContinueWith(_ => Dismiss(t.Id));
    }

    public void Dismiss(Guid id)
    {
        lock (Toasts) Toasts.RemoveAll(t => t.Id == id);
        Changed?.Invoke();
    }
}
