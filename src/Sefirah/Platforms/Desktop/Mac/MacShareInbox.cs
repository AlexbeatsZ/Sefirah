using System.Text.Json;
using FileAttributes = System.IO.FileAttributes;

namespace Sefirah.Platforms.Desktop.Mac;

/// <summary>Validated, atomic handoff from the sandboxed Share extension.</summary>
public sealed class MacShareInbox(string root)
{
    public string Root { get; } = Path.GetFullPath(root);

    public string[] ReadFiles(string requestId, string manifest)
    {
        ValidateId(requestId);
        RejectLink(Root);
        var directory = Path.Combine(Root, requestId);
        RejectLink(directory);
        RejectLink(manifest);
        if (new FileInfo(manifest).Length > 65536)
            throw new InvalidDataException("Share request is too large.");
        using var document = JsonDocument.Parse(File.ReadAllText(manifest));
        var request = document.RootElement;
        if (request.GetProperty("version").GetInt32() != 1)
            throw new InvalidDataException("Unsupported share request version.");
        var entries = request.GetProperty("files");
        if (entries.ValueKind != JsonValueKind.Array || entries.GetArrayLength() is < 1 or > 100)
            throw new InvalidDataException("Select between 1 and 100 files.");
        List<string> result = [];
        foreach (var entry in entries.EnumerateArray())
        {
            var relative = entry.GetProperty("path").GetString() ?? "";
            var parts = relative.Split('/');
            // An index directory preserves equal basenames from different folders.
            if (parts.Length != 2 || parts[0] != result.Count.ToString(System.Globalization.CultureInfo.InvariantCulture)
                || string.IsNullOrEmpty(parts[1]) || parts[1] is "." or ".."
                || parts[1].Contains('\\') || parts[1].Contains('\0'))
                throw new InvalidDataException("Invalid shared file path.");
            RejectLink(Path.Combine(directory, parts[0]));
            var path = Path.Combine(directory, parts[0], parts[1]);
            RejectLink(path);
            var file = new FileInfo(path);
            if (!file.Exists || file.Attributes.HasFlag(FileAttributes.Directory)
                || file.Length != entry.GetProperty("size").GetInt64())
                throw new InvalidDataException("A shared file is missing or incomplete.");
            result.Add(path);
        }
        return [.. result];
    }

    public void Delete(string requestId)
    {
        ValidateId(requestId);
        var directory = Path.Combine(Root, requestId);
        // Never follow an unexpectedly replaced payload root during cleanup.
        if (Directory.Exists(directory))
        {
            RejectLink(directory);
            Directory.Delete(directory, recursive: true);
        }
        File.Delete(Path.Combine(Root, requestId + ".json"));
        File.Delete(Path.Combine(Root, requestId + ".processing"));
    }

    public void Prune(DateTime cutoffUtc)
    {
        foreach (var directory in Directory.EnumerateDirectories(Root))
        {
            var id = Path.GetFileName(directory);
            if (Guid.TryParseExact(id, "D", out _) && Directory.GetLastWriteTimeUtc(directory) < cutoffUtc)
            {
                try { Delete(id); } catch (IOException) { } catch (UnauthorizedAccessException) { }
            }
        }
    }

    private static void ValidateId(string id)
    {
        if (!Guid.TryParseExact(id, "D", out _)) throw new InvalidDataException("Invalid share request ID.");
    }

    private static void RejectLink(string path)
    {
        if ((File.GetAttributes(path) & FileAttributes.ReparsePoint) != 0)
            throw new InvalidDataException("Shared files cannot be symbolic links.");
    }
}
