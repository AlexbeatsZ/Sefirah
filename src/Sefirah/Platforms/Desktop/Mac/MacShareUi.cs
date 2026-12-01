using System.Runtime.InteropServices;

namespace Sefirah.Platforms.Desktop.Mac;

internal static class MacShareUi
{
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
    private delegate void SelectionCallback(nint json, nint context);
    private static readonly SelectionCallback Completed = OnCompleted;

    public static Task<string[]> SelectAsync(object request)
    {
        var completion = new TaskCompletionSource<string[]>(TaskCreationOptions.RunContinuationsAsynchronously);
        var handle = GCHandle.Alloc(completion);
        try { Select(JsonSerializer.Serialize(request), Completed, GCHandle.ToIntPtr(handle)); }
        catch { handle.Free(); throw; }
        return completion.Task;
    }

    private static void OnCompleted(nint json, nint context)
    {
        var handle = GCHandle.FromIntPtr(context);
        var completion = (TaskCompletionSource<string[]>)handle.Target!;
        try { completion.TrySetResult(JsonSerializer.Deserialize<string[]>(Marshal.PtrToStringUTF8(json) ?? "[]") ?? []); }
        catch (Exception ex) { completion.TrySetException(ex); }
        finally { handle.Free(); }
    }

    [DllImport("libSefirahMacShare.dylib", EntryPoint = "sefirah_macos_share_select")]
    private static extern void Select([MarshalAs(UnmanagedType.LPUTF8Str)] string request,
        SelectionCallback callback, nint context);
}
