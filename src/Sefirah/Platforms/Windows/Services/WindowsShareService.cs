using System.Text;
using System.Runtime.InteropServices;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Sefirah.Data.Models;
using Sefirah.Helpers;
using Windows.ApplicationModel.Activation;
using Microsoft.Windows.AppLifecycle;

namespace Sefirah.Platforms.Windows.Services;

/// <summary>External shares own their window; the main window is never their UI host.</summary>
internal static class WindowsShareService
{
    [DllImport("user32.dll")]
    private static extern uint GetDpiForWindow(nint window);

    private static readonly SemaphoreSlim ShareGate = new(1, 1);
    private static string DisabledMarker => Path.Combine(ApplicationData.Current.LocalFolder.Path, "WindowsShareMenu.disabled");
    public static bool IsShareUri(Uri uri) => uri.Scheme == "sefirah" && uri.Host == "share";
    public static bool IsShareActivation(AppActivationArguments args) => args.Data is ShareTargetActivatedEventArgs
        || args.Data is ProtocolActivatedEventArgs protocol && IsShareUri(protocol.Uri);

    public static void SetContextMenuEnabled(bool enabled)
    {
        if (enabled) File.Delete(DisabledMarker);
        else File.WriteAllText(DisabledMarker, string.Empty);
    }

    public static async Task HandleContextMenuAsync(Uri uri)
    {
        // A URI supplies only an opaque ID. Never accept an arbitrary request-file path.
        if (!Guid.TryParseExact(uri.AbsolutePath.Trim('/'), "D", out var id)) return;
        var folder = Path.Combine(ApplicationData.Current.LocalFolder.Path, "ShareRequests");
        var path = Path.Combine(folder, id.ToString("D") + ".share");
        if (!File.Exists(path)) return;
        IReadOnlyList<IStorageItem> items;
        try
        {
            if (File.GetLastWriteTimeUtc(path) < DateTime.UtcNow.AddMinutes(-10)) return;
            var size = new FileInfo(path).Length;
            if (size == 0 || size > 4 * 1024 * 1024 || size % 2 != 0) throw new InvalidDataException("Invalid share request");
            var paths = Encoding.Unicode.GetString(await File.ReadAllBytesAsync(path)).Split('\0', StringSplitOptions.RemoveEmptyEntries);
            if (paths.Length is 0 or > 1000) throw new InvalidDataException("Invalid file count");
            var files = new List<IStorageItem>();
            foreach (var file in paths)
                files.Add(await StorageFile.GetFileFromPathAsync(file));
            items = files;
        }
        finally { File.Delete(path); }
        await ShareAsync(items);
    }

    public static async Task ShareAsync(IReadOnlyList<IStorageItem> items)
    {
        await ShareGate.WaitAsync();
        try
        {
            var files = items.OfType<StorageFile>().ToArray();
            var valid = files.Length > 0 && files.Length == items.Count;
            var devices = Ioc.Default.GetRequiredService<IDeviceManager>();
            var completion = new TaskCompletionSource<List<PairedDevice>>(TaskCreationOptions.RunContinuationsAsynchronously);
            var window = new Window { Title = "Sefirah · " + "SelectDevice".GetLocalizedResource() };
            window.SetWindowIcon();
            var scale = Math.Max(1, GetDpiForWindow(WinRT.Interop.WindowNative.GetWindowHandle(window)) / 96.0);
            window.AppWindow.Resize(new global::Windows.Graphics.SizeInt32((int)(460 * scale), (int)(480 * scale)));
            var layout = new StackPanel { Spacing = 16, Margin = new Thickness(24) };
            layout.Children.Add(new TextBlock { Text = "ShareChooseDevices".GetLocalizedResource(), FontSize = 22 });
            layout.Children.Add(new TextBlock { Text = valid ? string.Format("ShareFileCount".GetLocalizedResource(), files.Length)
                : "ShareInvalidFiles".GetLocalizedResource(), TextWrapping = TextWrapping.Wrap });
            var status = new TextBlock { TextWrapping = TextWrapping.Wrap };
            layout.Children.Add(status);
            var list = new StackPanel { Spacing = 10 };
            layout.Children.Add(new ScrollViewer { Content = list, MaxHeight = 230 });
            var buttons = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 12 };
            var send = new Button { Content = "Start".GetLocalizedResource(), IsEnabled = false };
            var cancel = new Button { Content = "Cancel".GetLocalizedResource() };
            buttons.Children.Add(send); buttons.Children.Add(cancel); layout.Children.Add(buttons);
            window.Content = layout;
            Ioc.Default.GetRequiredService<IAppThemeModeService>().ManageAppearance(window);
            var selected = new HashSet<string>();
            string previous = "\0";
            void Refresh()
            {
                var online = devices.PairedDevices.Where(d => d.IsConnected).ToList();
                var signature = string.Join("\0", online.Select(d => d.Id + ":" + d.Name));
                if (signature != previous)
                {
                    previous = signature;
                    list.Children.Clear();
                    foreach (var device in online)
                    {
                        var check = new CheckBox { Content = device.Name, IsChecked = selected.Contains(device.Id), IsEnabled = valid };
                        check.Checked += (_, _) => { selected.Add(device.Id); Refresh(); };
                        check.Unchecked += (_, _) => { selected.Remove(device.Id); Refresh(); };
                        list.Children.Add(check);
                    }
                }
                status.Text = online.Count == 0 ? "ShareNoDevices".GetLocalizedResource() : string.Empty;
                send.IsEnabled = valid && online.Any(d => selected.Contains(d.Id));
            }
            var timer = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(500) };
            timer.Tick += (_, _) => Refresh();
            window.Closed += (_, _) => { timer.Stop(); completion.TrySetResult([]); };
            cancel.Click += (_, _) => window.Close();
            send.Click += (_, _) =>
            {
                var targets = devices.PairedDevices.Where(d => d.IsConnected && selected.Contains(d.Id)).ToList();
                if (targets.Count == 0) { Refresh(); return; }
                completion.TrySetResult(targets);
                window.Close();
            };
            Refresh(); timer.Start(); window.Activate();
            var targets = await completion.Task;
            foreach (var device in targets)
                await Ioc.Default.GetRequiredService<IFileTransferService>().Send(files, device);
        }
        finally { ShareGate.Release(); }
    }
}
