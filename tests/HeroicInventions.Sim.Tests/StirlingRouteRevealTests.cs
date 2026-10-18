using HeroicInventions.Sim.Game;
using HeroicInventions.Sim.Machines;

namespace HeroicInventions.Sim.Tests;

/// <summary>
/// #232: a second route, the hot-air engine (game/routes/stirling.route), beside the windmill. Both join the same found motor, so a
/// generator's steps name what turns it (Generator.Mover.Name): a trace that follows one route reveals only that route's steps, and a
/// trace that mixes both reveals both. The rows follow the Stirling win's run (stirling-win-test.rkt) and the windmill's (e2e-route-test).
/// </summary>
public class StirlingRouteRevealTests
{
    private static IReadOnlyList<Route> Shipped() => RouteLibrary.Parse(
        Directory.GetFiles(Path.Combine(AppContext.BaseDirectory, "routes"), "*.route", SearchOption.AllDirectories).Order().Select(f => (f, File.ReadAllText(f))));

    private static GeneratorReading Motor(double rpm, string? source, double? ratio = 1, bool wired = true) => new("motor", rpm, 1500, wired, ratio, null, source);
    private static BankReading Bank(double c, bool full = false) => new("bank", c, full, 25, full ? 25 : 0);
    private static EngineReading Engine(double heatW = 2866, double shaftW = 0) => new("eng", heatW, shaftW);
    private static RouteReading R(int windmills = 0, GeneratorReading? gen = null, BankReading? bank = null, bool called = false,
                                  double? train = null, EngineReading? engine = null) =>
        new(windmills, gen is null ? [] : [gen], bank is null ? [] : [bank], called, train is { } g ? [g] : null, engine is null ? null : [engine]);

    private static string Shown(RouteView v, string route) =>
        string.Join(" ", v.Routes.Where(r => r.Id == route).SelectMany(r => r.Steps).Select(s => $"{s.StepId}:{s.Status.ToString().ToUpperInvariant()}"));

    private sealed record Row(double T, RouteReading Reading, string Windmill, string Stirling, bool FinalMet = false);

    private static void Play(IEnumerable<Row> rows)
    {
        var tracker = new RouteTracker();
        tracker.Load(Shipped());
        foreach (var row in rows)
        {
            tracker.Update(row.Reading, row.T, 1 + (int)(row.T / 88775));
            var view = tracker.View(row.Reading);
            Assert.Equal(row.Windmill, Shown(view, "windmill"));
            Assert.Equal(row.Stirling, Shown(view, "stirling"));
            Assert.Equal(row.FinalMet, view.Final.Met);
            if (row.Windmill == "") Assert.DoesNotContain(view.Routes, r => r.Id == "windmill");   // hidden and unnamed
            if (row.Stirling == "") Assert.DoesNotContain(view.Routes, r => r.Id == "stirling");
        }
    }

    [Fact]
    public void TheStirlingRouteLoadsWithItsStepsInOrderAndNamesItsProof()
    {
        var route = Shipped().Single(r => r.Id == "stirling");
        Assert.Equal(["engine", "heat", "cut-in", "wired", "warm", "full"], route.Steps.Select(s => s.Id));
        Assert.Equal("racket/heroic/tests/stirling-win-test.rkt", route.ProvenBy);
        Assert.Equal([false, false, false, false, true, true], route.Steps.Select(s => s.Shared));
        Assert.Equal("stirling", route.Steps.Single(s => s.Id == "cut-in").Alternatives.Single().Source);
        Assert.Equal("wind", Shipped().Single(r => r.Id == "windmill").Steps.Single(s => s.Id == "wired").Alternatives.Single().Source);
    }

    /// <summary>The Stirling win's trace: the engine built and lit and the motor joined and wired at noon of sol 1, the bank warm at 19:27, the rotor over its cut-in and the bank full on sol 2, the call at 03:00 on sol 3. The windmill route never shows.</summary>
    [Fact]
    public void AStirlingOnlyTraceRevealsOnlyTheStirlingRoute() => Play(
    [
        new(0,      R(bank: Bank(-63)), "", ""),
        new(4,      R(gen: Motor(0, "stirling"), bank: Bank(-63), train: 1, engine: Engine()), "", "cut-in:NEXT wired:MET warm:AFTER"),
        new(26857,  R(gen: Motor(0, "stirling"), bank: Bank(0.1), train: 1, engine: Engine(0)), "", "cut-in:NEXT warm:MET full:AFTER"),
        new(80000,  R(gen: Motor(1600, "stirling"), bank: Bank(20), train: 1, engine: Engine(2500, 200)), "", "warm:MET full:NEXT"),
        new(85000,  R(gen: Motor(1600, "stirling"), bank: Bank(22, full: true), train: 1, engine: Engine(2700, 200)), "", "full:MET"),
        new(144260, R(gen: Motor(2500, "stirling"), bank: Bank(34.5, full: true), train: 1, engine: Engine(0), called: true), "", "full:MET", FinalMet: true),
    ]);

    /// <summary>The windmill's trace (e2e-route-test's): the Stirling route never shows, though its generator steps are the same kinds.</summary>
    [Fact]
    public void AWindmillOnlyTraceRevealsOnlyTheWindmillRoute() => Play(
    [
        new(0,     R(1, Motor(0, "wind", 256), Bank(-63)), "cut-in:NEXT wired:MET warm:AFTER", ""),
        new(26900, R(1, Motor(0, "wind", 256), Bank(0.1)), "cut-in:NEXT warm:MET full:AFTER", ""),
        new(32100, R(1, Motor(0, "wind", 256), Bank(8.9, full: true)), "cut-in:NEXT full:MET", ""),
        new(54800, R(1, Motor(3000, "wind", 256), Bank(24.5, full: true)), "full:MET", ""),
        new(55490, R(1, Motor(3000, "wind", 256), Bank(24.6, full: true), called: true), "full:MET", "", FinalMet: true),
    ]);

    /// <summary>A trace that mixes both: a windmill and its train joined to the motor, then an engine built and lit beside it. Both show.</summary>
    [Fact]
    public void ATraceThatMixesBothRevealsBoth() => Play(
    [
        new(0,   R(1, Motor(0, "wind", 256), Bank(-63)), "cut-in:NEXT wired:MET warm:AFTER", ""),
        new(100, R(1, Motor(0, "wind", 256), Bank(-63), engine: Engine()), "cut-in:NEXT wired:MET warm:AFTER", "heat:MET cut-in:NEXT wired:AFTER"),
    ]);

    [Theory]
    [InlineData("(rotor-over-cut-in sun)", "no prime mover named sun")]
    [InlineData("(bank-full wind)", "takes no prime mover")]
    [InlineData("(stirling-exists 1)", "takes 0 number(s)")]
    public void AConditionNamesOnlyAPrimeMoverItCanTake(string met, string why)
    {
        var e = Assert.Throws<MachineFormatException>(() => Route.Parse(
            $"(route r (name \"N\") (description \"d\") (proven-by \"p\") (step s (title \"T\") (reason \"r\") (met {met})))", "r.route"));
        Assert.Contains(why, e.Message);
    }

    [Fact]
    public void ANamedPrimeMoverReadsOnlyTheGeneratorsItTurns()
    {
        var wind = new RouteCondition("rotor-over-cut-in", [], "wind");
        var any = new RouteCondition("rotor-over-cut-in", []);
        Assert.False(wind.Holds(R(gen: Motor(3000, "stirling"))));
        Assert.True(wind.Holds(R(gen: Motor(3000, "wind"))));
        Assert.True(any.Holds(R(gen: Motor(3000, "stirling"))));
        Assert.False(new RouteCondition("generator-wired", [], "stirling").Holds(R(gen: Motor(0, "wind"))));
    }
}
