using System.Collections.Concurrent;
using System.Diagnostics;
using System.Text;
using FM27Access.Plugin.Server;

namespace FM27Access.Tests;

public sealed class SpokenLinesTests : IDisposable
{
    private long _now = 100_000;
    private volatile bool _running = true;
    private readonly SpokenLines _lines;

    public SpokenLinesTests() => _lines = new SpokenLines(() => _now, heartbeatMs: 40);
    public void Dispose() => _running = false;

    // The page's end of the connection.
    private sealed class Page : MemoryStream
    {
        private readonly BlockingCollection<string> _sent = new();
        public readonly ManualResetEventSlim Reads = new(true);
        public volatile bool Gone;
        public Thread Worker = null!;   // Connect sets it

        public override void Write(byte[] bytes, int offset, int count)
        {
            Reads.Wait();
            if (Gone) throw new IOException("Broken pipe");
            _sent.Add(Encoding.UTF8.GetString(bytes, offset, count));
        }

        // Everything the page is sent up to the first part that contains the text, without the heartbeats.
        public string Until(string text)
        {
            var all = "";
            for (var limit = Stopwatch.StartNew(); limit.ElapsedMilliseconds < 2000;)
            {
                if (!_sent.TryTake(out var part, 50) || part.StartsWith(':')) continue;
                all += part;
                if (part.Contains(text)) return all;
            }
            throw new TimeoutException($"\"{text}\" never came, only: {all}");
        }

        public bool Heartbeat()
        {
            for (var limit = Stopwatch.StartNew(); limit.ElapsedMilliseconds < 2000;)
                if (_sent.TryTake(out var part, 50) && part.StartsWith(':')) return true;
            return false;
        }
    }

    private Page Connect()
    {
        var page = new Page();
        page.Worker = new Thread(() => _lines.Stream(page, () => _running)) { IsBackground = true };
        page.Worker.Start();
        return page;
    }

    private Page Connected()
    {
        var page = Connect();
        page.Until("retry:");
        return page;
    }

    [Fact]
    public void APageIsSentEveryLineAtOnceAndWhetherItMayCutIn()
    {
        var page = Connect();
        Assert.StartsWith("HTTP/1.1 200 OK\r\nContent-Type: text/event-stream; charset=utf-8\r\n", page.Until("retry:"));

        _lines.Add("Escalação", true);
        _lines.Add("Set for you", false);

        Assert.Equal("data: Escalação\n\nevent: then\ndata: Set for you\n\n", page.Until("Set for you"));
    }

    [Fact]
    public void ALineBreakDoesNotEndTheLine()
    {
        var page = Connected();

        _lines.Add("Saved\r\nas a new game", true);

        Assert.Equal("data: Saved as a new game\n\n", page.Until("new game"));
    }

    [Fact]
    public void EveryOpenPageIsSentTheLine()
    {
        Page one = Connected(), two = Connected();

        _lines.Add("Messages", true);

        Assert.Equal(one.Until("Messages"), two.Until("Messages"));
    }

    [Fact]
    public void ALineWaitsAMomentForAPageThatIsStillLoading()
    {
        _lines.Add("Overview", true);
        _now += 20_000;
        _lines.Add("Main menu loaded", true);
        _now += 10_000;

        Assert.EndsWith("retry: 1000\n\ndata: Main menu loaded\n\n", Connect().Until("Main menu loaded"));
    }

    [Fact]
    public void ALineThatAPageHadIsNotSentToTheNextOne()
    {
        var first = Connected();
        _lines.Add("Messages", true);
        first.Until("Messages");
        var second = Connected();

        _lines.Add("First Team", true);

        Assert.Equal("data: First Team\n\n", second.Until("First Team"));
    }

    [Fact]
    public void TheGameNeverWaitsForAPageThatDoesNotRead()
    {
        var page = Connected();
        page.Reads.Reset();

        var time = Stopwatch.StartNew();
        for (int i = 0; i < 5000; i++) _lines.Add("Line " + i, true);
        Assert.True(time.ElapsedMilliseconds < 1000, $"5000 lines took {time.ElapsedMilliseconds} ms");

        page.Reads.Set();
        var sent = page.Until("Line 4999\n");
        Assert.True(sent.Split("data: ").Length < 50, "old lines must not pile up");
    }

    [Fact]
    public void ItEndsWhenThePageIsGoneAndWhenTheServerStops()
    {
        Page closed = Connected(), open = Connected();
        closed.Gone = true;
        Assert.True(closed.Worker.Join(2000), "page gone");
        Assert.True(open.Heartbeat(), "the other page is still served");

        _running = false;
        Assert.True(open.Worker.Join(2000), "server stopped");
    }
}
