using FM27Access.Plugin.Contexts;
using Xunit;

namespace FM27Access.Tests;

// Club > Staff: "0 / 1" was there when the row was read, "Director of Football" came some frames later.
public sealed class LateCellsTests
{
    private static LateCells.ReadRow Read(int index, params int[] blank) => new(index, "job " + index, blank);

    private static LateCells.LiveRow Live(int index, params int[] shown)
        => new(index, () => "job " + index, column => shown.Contains(column));

    [Fact]
    public void Finds_a_name_that_came_after_its_row_was_read()
        => Assert.Equal(new[] { 0, 1 }, LateCells.Find(new[] { Read(0, 1, 2), Read(1, 1, 2) }, new[] { Live(0, 0, 1), Live(1, 0, 1) }));

    [Fact]
    public void Leaves_cells_alone_that_are_still_blank()
        => Assert.Empty(LateCells.Find(new[] { Read(0, 2) }, new[] { Live(0, 0, 1) }));

    // Looking costs the game time, and most tables are complete.
    [Fact]
    public void Does_not_look_at_a_table_without_blank_cells()
        => Assert.Empty(LateCells.Find(new[] { Read(0) }, new[] { 0 }.Select<int, LateCells.LiveRow>(_ => throw new Exception("looked"))));

    [Fact]
    public void Leaves_a_row_alone_that_shows_another_record_by_now()
        => Assert.Empty(LateCells.Find(new[] { Read(0, 1) }, new[] { new LateCells.LiveRow(0, () => "job 7", _ => true) }));

    [Fact]
    public void Leaves_a_row_alone_that_was_scrolled_away()
        => Assert.Empty(LateCells.Find(new[] { Read(0, 1) }, new[] { Live(20, 0, 1) }));

    [Fact]
    public void Gives_the_place_on_the_page_and_not_the_place_in_the_whole_table()
        => Assert.Equal(new[] { 1 }, LateCells.Find(new[] { Read(50), Read(51, 1) }, new[] { Live(50, 0, 1), Live(51, 0, 1) }));

    // The game can take a row away while the table is being read. Its place on the page stays empty then.
    [Fact]
    public void Passes_over_a_row_that_was_gone_before_it_was_read()
        => Assert.Equal(new[] { 1 }, LateCells.Find(new LateCells.ReadRow?[] { null, Read(1, 1) }, new[] { Live(0, 0, 1), Live(1, 0, 1) }));

    [Fact]
    public void Works_for_rows_without_a_record()
        => Assert.Equal(new[] { 0 }, LateCells.Find(new[] { new LateCells.ReadRow(0, null, new[] { 1 }) }, new[] { new LateCells.LiveRow(0, () => null, _ => true) }));

    private long _now;
    private int _looks;

    private LateTextWatch Page(LateTextWatch watch, bool arrived = true)
    {
        watch.Start(() => { _looks++; return arrived; });
        return watch;
    }

    [Fact]
    public void Reads_the_page_again_once_when_a_text_arrives()
    {
        var watch = Page(new LateTextWatch(() => _now));
        Assert.True(watch.ReadAgain("Staff"));
        Assert.False(watch.ReadAgain("Staff"));
    }

    [Fact]
    public void Keeps_looking_while_nothing_arrives_and_stops_after_five_seconds()
    {
        var watch = Page(new LateTextWatch(() => _now), arrived: false);
        for (_now = 0; _now <= 20_000; _now += 500) Assert.False(watch.ReadAgain("Staff"));
        Assert.Equal(11, _looks);
    }

    [Fact]
    public void Does_not_look_while_the_next_page_is_being_made()
    {
        var watch = Page(new LateTextWatch(() => _now));
        watch.Stop();
        Assert.False(watch.ReadAgain("Staff"));
        Assert.Equal(0, _looks);
    }

    // A text that comes and goes must not keep a page loading for good.
    [Fact]
    public void Reads_one_screen_again_three_times_at_most()
    {
        var watch = new LateTextWatch(() => _now);
        Assert.Equal(3, Enumerable.Range(0, 10).Count(_ => Page(watch).ReadAgain("Staff")));
        Assert.True(Page(watch).ReadAgain("Squad"));
    }
}
