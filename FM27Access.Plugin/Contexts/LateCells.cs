#nullable enable
namespace FM27Access.Plugin.Contexts;

// Finds rows the game completed after they were read. All bindings of a row can be ready while a
// cell is still blank: the number of a staff job comes directly, but its name goes through a colour
// asset and lands some frames later.
internal static class LateCells
{
    // A row as it was read, with the columns that were blank then.
    internal sealed record ReadRow(int DataIndex, string? Identity, IReadOnlyList<int> BlankColumns);

    // The same row in the game now. Both answers cost native reads, so they are only asked for when needed.
    internal readonly record struct LiveRow(int DataIndex, Func<string?> Identity, Func<int, bool> HasText);

    // Places in rows where a blank cell has a text by now. A row the game took away before it could be read is null.
    internal static List<int> Find(IReadOnlyList<ReadRow?> rows, IEnumerable<LiveRow> live)
    {
        var late = new List<int>();
        var waiting = new Dictionary<int, int>();
        for (int i = 0; i < rows.Count; i++)
            if (rows[i] is { BlankColumns.Count: > 0 } row) waiting.TryAdd(row.DataIndex, i);
        if (waiting.Count == 0) return late;
        foreach (var now in live)
            if (waiting.TryGetValue(now.DataIndex, out int i)
                && rows[i]!.BlankColumns.Any(now.HasText) && now.Identity() == rows[i]!.Identity)
                late.Add(i);
        return late;
    }
}

// Tells when a page has to be read again because a blank table cell got its text after all.
internal sealed class LateTextWatch
{
    private const int WatchMs = 5000;
    // A text that comes and goes must not keep a page loading for good.
    private const int MaxPerScreen = 3;

    private readonly Func<long> _now;
    private Func<bool>? _arrived;
    private long _until;
    private string? _screen;
    private int _left;

    internal LateTextWatch(Func<long> now) => _now = now;

    internal void Start(Func<bool> arrived) => (_arrived, _until) = (arrived, _now() + WatchMs);

    internal void Stop() => _arrived = null;

    internal bool ReadAgain(string screen)
    {
        if (screen != _screen) (_screen, _left) = (screen, MaxPerScreen);
        if (_arrived == null || _left == 0 || _now() > _until || !_arrived()) return false;
        _arrived = null;
        _left--;
        return true;
    }
}
