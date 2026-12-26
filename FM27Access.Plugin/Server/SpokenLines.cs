using System;
using System.Collections.Generic;
using System.IO;
using System.Text;
using System.Threading;

namespace FM27Access.Plugin.Server;

/// <summary>
/// What the mod says by itself, such as the title of a new screen, for the page to say. The mod's own voice needs
/// Windows; on a Mac the page has VoiceOver say these lines (mac.js). The game only leaves a line here and never waits
/// for a page: each page has a thread of its own that sends them.
/// </summary>
internal sealed class SpokenLines
{
    internal static readonly SpokenLines Current = new(() => Environment.TickCount64, 15_000);

    // A page that does not read gets no more than the last lines. A line that no page has had yet, for example because the
    // page is still loading, waits this long for one.
    private const int Kept = 20;
    private const int KeptMs = 15_000;

    private readonly object _gate = new();
    private readonly List<(long Number, long At, string Event)> _lines = new();
    private readonly Func<long> _clock;
    private readonly int _heartbeatMs;
    private long _next, _sent;

    internal SpokenLines(Func<long> clock, int heartbeatMs)
    {
        _clock = clock;
        _heartbeatMs = heartbeatMs;
    }

    /// <summary>With <paramref name="interrupt"/> the line takes the place of one that was not said yet.</summary>
    internal void Add(string text, bool interrupt)
    {
        string line = (interrupt ? "" : "event: then\n") + "data: " + text.Replace("\r", "").Replace("\n", " ") + "\n\n";
        lock (_gate)
        {
            _lines.Add((_next++, _clock(), line));
            if (_lines.Count > Kept) _lines.RemoveAt(0);
            Monitor.PulseAll(_gate);
        }
    }

    /// <summary>Sends every line to one page. Returns when the page is gone or the server stops.</summary>
    internal void Stream(Stream page, Func<bool> running)
    {
        try
        {
            long from;
            lock (_gate)
            {
                int fresh = _lines.FindIndex(l => _clock() - l.At < KeptMs);
                from = Math.Max(_sent, fresh < 0 ? _next : _lines[fresh].Number);
            }
            Write(page, "HTTP/1.1 200 OK\r\nContent-Type: text/event-stream; charset=utf-8\r\nCache-Control: no-cache\r\n"
                + "Connection: keep-alive\r\n\r\nretry: 1000\n\n");
            while (running())
            {
                var news = new StringBuilder();
                lock (_gate)
                {
                    if (from == _next) Monitor.Wait(_gate, _heartbeatMs);
                    foreach (var line in _lines) if (line.Number >= from) news.Append(line.Event);
                    from = _sent = _next;
                }
                // The heartbeat only finds out whether the page is still there.
                Write(page, news.Length > 0 ? news.ToString() : ": heartbeat\n\n");
            }
        }
        catch (IOException) { }
        catch (ObjectDisposedException) { }
    }

    private static void Write(Stream page, string text)
    {
        byte[] bytes = Encoding.UTF8.GetBytes(text);
        page.Write(bytes, 0, bytes.Length);
    }
}
