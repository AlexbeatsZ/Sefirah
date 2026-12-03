using System.Text.RegularExpressions;

namespace Sefirah.Helpers;

/// <summary>Maps a DNS-SD service instance to the Sefirah device ID it advertises.</summary>
public static partial class MdnsInstance
{
    public const string DeviceIdProperty = "deviceId";

    /// <summary>
    /// mDNS responders rename an instance to "name (2)" after a probe conflict (RFC 6762 §9),
    /// so the instance label is only a hint. Prefer the advertised TXT device ID, otherwise
    /// strip the conflict suffix.
    /// </summary>
    public static string ToDeviceId(string instance, IReadOnlyDictionary<string, string>? txt = null)
    {
        if (txt is not null && txt.TryGetValue(DeviceIdProperty, out var advertised) && !string.IsNullOrWhiteSpace(advertised))
            return advertised.Trim();
        return ConflictSuffix().Replace(instance.Trim(), string.Empty);
    }

    [GeneratedRegex(@"\s\(\d+\)$")]
    private static partial Regex ConflictSuffix();
}
