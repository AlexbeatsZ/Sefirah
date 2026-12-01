using System.Text.Json;
using Sefirah.Platforms.Desktop.Mac;

var root = Path.Combine(Path.GetTempPath(), ".agents", "sefirah-share-tests-" + Guid.NewGuid().ToString("N"));
Directory.CreateDirectory(root);
var inbox = new MacShareInbox(root);
var passed = 0;
void Check(bool condition, string name)
{
    if (!condition) throw new Exception(name);
    Console.WriteLine("PASS " + name);
    passed++;
}
void Reject(Action action, string name)
{
    try { action(); }
    catch (Exception ex) when (ex is InvalidDataException or IOException or JsonException)
    { Check(true, name); return; }
    throw new Exception("Accepted invalid request: " + name);
}
(string Id, string Manifest) Create(params string[] names)
{
    var id = Guid.NewGuid().ToString("D");
    var files = new List<object>();
    for (var i = 0; i < names.Length; i++)
    {
        var relative = i + "/" + names[i];
        var path = Path.Combine(root, id, relative);
        Directory.CreateDirectory(Path.GetDirectoryName(path)!);
        File.WriteAllText(path, "share 测试\n");
        files.Add(new { path = relative, size = new FileInfo(path).Length });
    }
    var manifest = Path.Combine(root, id + ".json");
    File.WriteAllText(manifest, JsonSerializer.Serialize(new { version = 1, files }));
    return (id, manifest);
}
void Replace((string Id, string Manifest) job, string path, long size = 13, int version = 1)
    => File.WriteAllText(job.Manifest, JsonSerializer.Serialize(new { version, files = new[] { new { path, size } } }));

try
{
    var job = Create("相同文件.txt", "相同文件.txt");
    var files = inbox.ReadFiles(job.Id, job.Manifest);
    Check(files.Length == 2 && files[0] != files[1] && files.All(File.Exists), "Unicode and equal basenames survive handoff");
    var claim = Path.Combine(root, job.Id + ".processing");
    File.Move(job.Manifest, claim);
    Check(inbox.ReadFiles(job.Id, claim).Length == 2, "Atomic claim retains payload until awaited transfer finishes");
    inbox.Delete(job.Id);
    Check(!Directory.Exists(Path.Combine(root, job.Id)) && !File.Exists(claim), "Completion/cancellation removes staged files and claim");

    foreach (var path in new[] { "../outside.txt", "/tmp/outside.txt", "0/../outside.txt", "0/..", "0/sub/file.txt", "1/file.txt", "0/a\\b" })
    {
        job = Create("file.txt");
        Replace(job, path);
        Reject(() => inbox.ReadFiles(job.Id, job.Manifest), "Reject path " + path);
        inbox.Delete(job.Id);
    }
    job = Create("file.txt");
    Replace(job, "0/file.txt", version: 2);
    Reject(() => inbox.ReadFiles(job.Id, job.Manifest), "Reject unknown schema");
    Replace(job, "0/file.txt", size: 999);
    Reject(() => inbox.ReadFiles(job.Id, job.Manifest), "Reject truncated payload");
    File.WriteAllText(job.Manifest, "{\"version\":1,\"files\":[]}");
    Reject(() => inbox.ReadFiles(job.Id, job.Manifest), "Reject empty selection");
    File.WriteAllText(job.Manifest, new string(' ', 65537));
    Reject(() => inbox.ReadFiles(job.Id, job.Manifest), "Bound manifest size");
    inbox.Delete(job.Id);

    if (!OperatingSystem.IsWindows())
    {
        job = Create("file.txt");
        var payload = Path.Combine(root, job.Id, "0", "file.txt");
        File.Delete(payload);
        File.CreateSymbolicLink(payload, "/etc/hosts");
        Reject(() => inbox.ReadFiles(job.Id, job.Manifest), "Reject symlink payload without reading its target");
        inbox.Delete(job.Id);
        Check(File.Exists("/etc/hosts"), "Cleanup leaves external symlink target intact");
        job = Create("file.txt");
        Directory.Delete(Path.Combine(root, job.Id, "0"), true);
        Directory.CreateSymbolicLink(Path.Combine(root, job.Id, "0"), root);
        Reject(() => inbox.ReadFiles(job.Id, job.Manifest), "Reject symlink parent");
        inbox.Delete(job.Id);
    }
    Reject(() => inbox.Delete("../outside"), "Cleanup rejects non-UUID identifiers");
    var old = Create("old.txt");
    var recent = Create("new.txt");
    Directory.SetLastWriteTimeUtc(Path.Combine(root, old.Id), DateTime.UtcNow.AddDays(-2));
    inbox.Prune(DateTime.UtcNow.AddDays(-1));
    Check(!Directory.Exists(Path.Combine(root, old.Id)) && File.Exists(recent.Manifest), "Prune abandoned jobs and preserve fresh selections");
    Console.WriteLine($"{passed} Mac sharing checks passed.");
}
finally { Directory.Delete(root, true); }
