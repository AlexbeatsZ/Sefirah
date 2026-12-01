using System.Runtime.InteropServices;
using System.Text;
using System.Threading.Channels;
using CommunityToolkit.WinUI;

namespace Sefirah.Platforms.Desktop.Mac;

/// <summary>Consumes committed share jobs only after the application is ready.</summary>
public sealed class MacShareService(ILogger logger, IDeviceManager devices, IFileTransferService transfers)
{
    private readonly Channel<bool> changes = Channel.CreateBounded<bool>(new BoundedChannelOptions(1)
    { FullMode = BoundedChannelFullMode.DropWrite });
    private FileSystemWatcher? watcher;
    private int started;

    public void Start()
    {
        if (!OperatingSystem.IsMacOS() || Interlocked.Exchange(ref started, 1) != 0) return;
        try
        {
            var path = new StringBuilder(4096);
            if (GetInboxPath(path, path.Capacity) != 1)
                throw new IOException("The Sefirah shared folder is unavailable.");
            var inbox = new MacShareInbox(path.ToString());
            Directory.CreateDirectory(inbox.Root);
            // Prune only at startup, before we acquire any active request.
            inbox.Prune(DateTime.UtcNow.AddDays(-1));
            watcher = new FileSystemWatcher(inbox.Root, "*.json")
            { NotifyFilter = NotifyFilters.FileName | NotifyFilters.LastWrite };
            watcher.Created += (_, _) => changes.Writer.TryWrite(true);
            watcher.Renamed += (_, _) => changes.Writer.TryWrite(true);
            watcher.Changed += (_, _) => changes.Writer.TryWrite(true);
            watcher.Error += (_, _) => changes.Writer.TryWrite(true);
            watcher.EnableRaisingEvents = true;
            logger.LogInformation("Finder sharing ready (background launch={background}, main window visible={visible})",
                MacAppLifecycleHelper.IsShareStartup, MacAppLifecycleHelper.IsMainWindowVisible());
            _ = RunAsync(inbox);
            changes.Writer.TryWrite(true);
        }
        catch (Exception ex) { logger.Error("Could not start Finder sharing", ex); }
    }

    private async Task RunAsync(MacShareInbox inbox)
    {
        // A fallback scan recovers coalesced/dropped filesystem notifications.
        _ = Task.Run(async () =>
        {
            using var timer = new PeriodicTimer(TimeSpan.FromSeconds(30));
            while (await timer.WaitForNextTickAsync()) changes.Writer.TryWrite(true);
        });
        await foreach (var signal in changes.Reader.ReadAllAsync())
        {
            try
            {
                foreach (var manifest in Directory.EnumerateFiles(inbox.Root, "*.json").Order())
                {
                    var id = Path.GetFileNameWithoutExtension(manifest);
                    if (!Guid.TryParseExact(id, "D", out _)) continue;
                    var claimed = Path.Combine(inbox.Root, id + ".processing");
                    try { File.Move(manifest, claimed); }
                    catch (IOException) { continue; }
                    try
                    {
                        var paths = await Task.Run(() => inbox.ReadFiles(id, claimed));
                        // Only read the observable collection on its UI dispatcher.
                        var online = await App.MainWindow.DispatcherQueue.EnqueueAsync(() =>
                            devices.PairedDevices.Where(d => d.IsConnected).ToArray());
                        for (var attempt = 0; attempt < 20 && online.Length == 0; attempt++)
                        {
                            await Task.Delay(500);
                            online = await App.MainWindow.DispatcherQueue.EnqueueAsync(() =>
                                devices.PairedDevices.Where(d => d.IsConnected).ToArray());
                        }
                        var selected = await MacShareUi.SelectAsync(new
                        {
                            fileCount = paths.Length,
                            devices = online.Select(d => new { id = d.Id, name = d.Name }).ToArray()
                        });
                        logger.LogInformation("Finder share selected {count} devices for {files} files (main window visible={visible})",
                            selected.Length, paths.Length, MacAppLifecycleHelper.IsMainWindowVisible());
                        if (selected.Length == 0) continue;
                        var files = await Task.WhenAll(paths.Select(p => StorageFile.GetFileFromPathAsync(p).AsTask()));
                        await Task.Run(async () =>
                        {
                            foreach (var idToSend in selected)
                            {
                                var device = online.Single(d => d.Id == idToSend);
                                if (!device.IsConnected) throw new IOException($"{device.Name}: device disconnected.");
                                await transfers.Send(files, device);
                                logger.LogInformation("Finder share completed for {device}", device.Name);
                            }
                        });
                    }
                    catch (Exception ex)
                    {
                        logger.Error("Finder share failed", ex);
                        await MacShareUi.SelectAsync(new { error = ex.Message });
                    }
                    finally
                    {
                        try { inbox.Delete(id); }
                        catch (Exception ex) { logger.Error("Could not remove Finder share temporary files", ex); }
                    }
                }
            }
            catch (Exception ex) { logger.Error("Could not read Finder share inbox", ex); }
        }
    }

    [DllImport("libSefirahMacLifecycle.dylib", EntryPoint = "sefirah_macos_share_inbox_path")]
    private static extern int GetInboxPath(StringBuilder path, int capacity);
}
