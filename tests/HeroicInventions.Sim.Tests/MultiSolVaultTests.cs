using HeroicInventions.Sim.Machines;
using HeroicInventions.Sim.Materials;
using Xunit.Abstractions;

namespace HeroicInventions.Sim.Tests;

/// <summary>
/// Issue #219: the e2e vault (route-vault) round the found bank's cells, placed as lonely-rover-e2e places them and joined by
/// <see cref="WorldZones"/>, in the C# sim alone over three sols from noon on sol 1 (docs/plans/multi-sol-plan.md, section 1). It answers
/// how many hours a sol the cells are in their charging range (0-45 °C; assumed about 10, daylight only) and shows the rock heated again
/// each sol. The same numbers at the wakes are what racket/heroic/tests/multi-sol-test.rkt checks the game against; at the 02:49 wake the
/// game measured 14.504 °C cells, 49.886 rock, 15.708 vault and 0.694 lid (e2e-route-test), which this reproduces.
/// </summary>
public class MultiSolVaultTests(ITestOutputHelper output)
{
    private static readonly MaterialLibrary Materials = MaterialLibrary.LoadDefault();
    private static string Text(string name) => File.ReadAllText(Path.Combine(AppContext.BaseDirectory, "machines", name + ".machine"));
    private static MachineRuntime Placed(string text, string label, Vec3 at) =>
        new(WorldDef.Placed(MachineDef.Parse(text), new Placement(label, label, at, null), null), Materials);

    private const double Sol = 88775.0, Hour = Sol / 24;
    private static int SolAt(double t) => 1 + (int)Math.Floor((12 + t / Hour) / 24);   // noon on sol 1 is 0 s; a sol begins at midnight

    [Fact]
    public void TheVaultKeepsTheCellsInRangeAllSolFromTheFirstEveningAndHeatsTheRockAgainEachSol()
    {
        var at = new Vec3(254.5, 0, 137.9);
        var vault = Placed(Text("route-vault"), "vault", at);
        var found = Placed(Text("found-bank"), "battery-bank", at);
        var machines = new List<(string, MachineRuntime)> { ("vault", vault), ("battery-bank", found) };
        var zones = new WorldZones();
        Vec3 Point(string label, string id) => (label == "vault" ? vault : found).Def.Part(id)!.At;
        Assert.Equal(["battery-bank.cells joined vault.vault at -63.00 C (the room at -55.00 C)"], zones.Update(machines, Point));
        var cells = found.HeatStores["cells"];
        var bank = found.Banks.Values.Single();
        var rock = vault.HeatStores["rock"];
        var room = vault.Enclosures["vault"];

        // the wakes the route test measures at: (s, cells °C, rock °C, vault °C, lid open), worked here first (the plan's table)
        (double T, double Cells, double Rock, double Vault, double Lid)[] wakes =
        [
            (54800, 14.504, 49.9, 15.7, 0.694),     // 02:48 sol 2, the e2e route test's wake
            (70237, 13.557, 32.0, 10.9, 0.830),     // dawn sol 2
            (88775, 21.257, 156.3, 32.7, 0.210),    // noon sol 2
            (107600, 31.856, 168.5, 36.0, 0.116),   // 17:05 sol 2
            (144260, 34.474, 109.3, 33.9, 0.175),   // the pass, 03:00 sol 3
            (159012, 33.507, 91.3, 32.4, 0.217),    // dawn sol 3
            (177550, 33.779, 135.9, 35.5, 0.130),   // noon sol 3
        ];
        var crossings = new List<(double T, bool In)>();
        var peaks = new Dictionary<int, double>();
        double low = double.MaxValue, high = double.MinValue;
        int next = 0;
        bool inRange = bank.InRange;
        for (double t = 1; t <= 3 * Sol; t += 1)
        {
            zones.Update(machines, Point);
            vault.Step(1); found.Step(1);
            if (bank.InRange != inRange) crossings.Add((t, inRange = bank.InRange));
            int sol = SolAt(t);
            peaks[sol] = Math.Max(peaks.GetValueOrDefault(sol, double.MinValue), rock.Temperature);
            if (t > 30200) { low = Math.Min(low, cells.Temperature); high = Math.Max(high, cells.Temperature); }
            if (next < wakes.Length && t >= wakes[next].T)
            {
                var w = wakes[next++];
                output.WriteLine($"{t} s: cells {cells.Temperature:0.000} C, rock {rock.Temperature:0.0} C, vault {room.Temperature:0.0} C, lid {vault.GetField("bin", "open"):0.000}");
                Assert.Equal(w.Cells, cells.Temperature, 0.0015);
                Assert.Equal(w.Rock, rock.Temperature, 0.06);
                Assert.Equal(w.Vault, room.Temperature, 0.06);
                Assert.Equal(w.Lid, vault.GetField("bin", "open"), 0.0006);
            }
        }
        output.WriteLine($"crossings: {string.Join(", ", crossings.Select(c => $"{c.T} s {(c.In ? "in" : "out")}"))}; cells {low:0.00} to {high:0.00} C after");
        output.WriteLine($"rock peaks: {string.Join(", ", peaks.Select(p => $"sol {p.Key} {p.Value:0.0} C"))}");

        // in range once, at 20:08 on sol 1 (30,130 s), and never out again in three sols: 24 hours a sol on sol 2 and sol 3, not 10
        var into = Assert.Single(crossings);
        Assert.True(into.In);
        Assert.Equal(30130, into.T, 60.0);   // s, give or take a minute
        Assert.True(low > 0 && high < 36.6, $"the cells {low:0.00} to {high:0.00} C from 20:08 on sol 1 (worked 0.10 to 36.46): inside 0-45 throughout");

        // the rock heated again each sol (midnight to midnight; sol 4 is its first twelve hours), held by the lid, not run away (#280)
        Assert.Equal(167.9, peaks[1], 0.06);
        Assert.Equal(176.7, peaks[2], 0.06);
        Assert.Equal(154.1, peaks[3], 0.06);
    }
}
