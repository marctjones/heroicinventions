# #219: the windmill route over more than one sol

**Question.** One night is proven: the e2e route sleeps from noon on sol 1 and wins at 03:00 on sol 2 with a 25 Wh bank. The loop a player lives in is longer: a full-size bank (250-500 Wh) that the first night does not fill, the rock heated again each sol, the bank charged each night and day it is warm enough. Two numbers were assumed and never measured: **how many hours a sol the cells are in the charging range** (0-45 °C; assumed about 10, daylight only), and **the bank's charge each dawn**.

**Scope.** One C# test (the vault over three sols), one Godot route test (the windmill route over two sols on a 500 Wh bank), and the doc lines that said "#219 measures that". No new route file, no sim change, no world file: the 500 Wh bank is the 25 Wh e2e bank set to 500 Wh at load (`HEROIC_SET "battery-bank:bank capacity 500"`; `bank.capacity` is a settable field, and `label:part` addresses another placed machine).

## 1. The vault over three sols (C# sim, worked first)

`route-vault` and `found-bank` placed at (254.5, 137.9) as `lonely-rover-e2e` places them, joined by `WorldZones` (the cells in the vault's air), stepped together at 1 s from noon on sol 1. The harness reproduces the e2e route test's own measurement at the 02:49 wake to the digit (cells 14.504 °C, rock 49.9 °C, vault 15.7 °C, lid 0.694; the game measured 14.504, 49.886, 15.708, 0.694), so its later numbers are the prediction for the game.

A sol is 88,775 s, an hour 3,698.96 s; noon on sol 1 is 0 s; sunrise 06:59.

| clock | s | cells °C | rock °C | vault °C | lid open |
|---|---|---|---|---|---|
| sol 1 20:08 | 30,130 | 0.00, **into the range** | | | |
| sol 2 02:48 | 54,800 | 14.504 | 49.9 | 15.7 | 0.694 |
| sol 2 06:59 | 70,237 | 13.557 | 32.0 | 10.9 | 0.830 |
| sol 2 12:00 | 88,775 | 21.257 | 156.3 | 32.7 | 0.210 |
| sol 2 17:05 | 107,600 | 31.856 | 168.5 | 36.0 | 0.116 |
| sol 3 02:54 | 143,900 | 34.491 | 109.7 | 33.9 | 0.174 |
| sol 3 03:00 | 144,260 | 34.474 | 109.3 | 33.9 | 0.175 |
| sol 3 06:59 | 159,012 | 33.507 | 91.3 | 32.4 | 0.217 |
| sol 3 12:00 | 177,550 | 33.779 | 135.9 | 35.5 | 0.130 |

The rock's peak each sol (midnight to midnight): **167.9 °C on sol 1, 176.7 on sol 2, 154.1 on sol 3**. It cools to 32 °C by dawn on sol 2 and 91 °C by dawn on sol 3, and the mirror heats it again each day: the strip shuts the lid as the vault passes 40 °C, so the rock is held, not run away (#280).

**Hours in the charging range.** The cells enter it once, at 20:08 on sol 1, and **never leave it** in the three sols: from then on they are between 0.10 and 36.46 °C (the highest on sol 3), never closer than 8.5 K to the 45 °C limit. So on sol 1 they are in range from 20:08 (3.9 h of sol 1's 12 h from noon to midnight), and on sol 2 and sol 3 for **all 24 hours**, not 10. The vault is a thermostat: the rock and the lid keep the cells warm through the night and from overheating by day.

## 2. The windmill route over two sols (Godot, 500 Wh)

The e2e route test's build (the windmill and the four-stage 256:1 train at (180, 105)), saved, the shaft and the wire written into the save's links, loaded with `HEROIC_SET "battery-bank:bank capacity 500"`, then a chain of sleeps (a machine trace writes no rows inside a paused sleep, so each wake is a measuring point):

```
sleep until scene.elapsed above 54800 limit 60000 paused; waitsim 55600       ; noon sol 1 to 02:49 sol 2, then live through the pass
sleep until scene.elapsed above 70237 limit 20000 paused; waitsim 70257       ; dawn sol 2
sleep until scene.elapsed above 88775 limit 20000 paused; waitsim 88795       ; noon sol 2
sleep until scene.elapsed above 107600 limit 20000 paused; waitsim 107620     ; 17:05 sol 2
sleep until scene.elapsed above 143900 limit 40000 paused; waitsim 144300     ; 02:54 sol 3, live through the pass
sleep until scene.elapsed above 159012 limit 20000 paused; waitsim 159100     ; dawn sol 3
```
`waitsim T` waits for the clock to reach T seconds (absolute, not a duration). The run is ended by `HEROIC_QUIT_AFTER_SIM_SECONDS`, not the scripted `quit` step: `quit` ends the game without flushing the machine traces (measured: each trace lost its unflushed tail, cut at a 4 KB block).

**Measured first (a probe of the first sleep, 2026-12-12).** The noon sleep holds the found motor at **33.0 W, estimated** (no steady rate yet: the bank is cold), from the wind and the train. The cells pass 0 °C at 20:09 on sol 1 (the C# sim: 20:08). At 33 W from 30,130 s to the 54,800 s wake the bank takes 33 × 24,670 / 3,600 = **226.1 Wh**; the probe measured 225.99 Wh (125 Wh at 23:50 on the log, worked 23:49). Live after the wake the windmill charges 80-173 W in the gusts, about 140 W on average (226 to 259 Wh by 55,500 s), and its settled power (the last ten steady seconds, what a paused sleep holds) swings between 106 and 172 W.

**Predictions.**

| when | what |
|---|---|
| the pass, 03:00 sol 2 (55,484 s) | about 259 Wh, short of 500: **no call** (`bank.won` 0 in every frame of sol 2) |
| the second sleep, from 55,600 s | held at P2, read from its `[sleep]` line: the settled power if ten charging seconds in a row fell within 5% of their mean in the gusts (106-172 W in the probe), else the estimate from the wind and the train (125.1 W in a run that slept at the wake), the cells in range throughout, so full at t2 + (500 - c2) × 3,600 / P2: from about 262 Wh at 55,600 s that is 04:23 (172 W) to 05:13 (106 W) on sol 2; any P2 above 59 W fills it before dawn |
| dawn sol 2 (70,300 s) | **500 Wh**, cells 13.6 °C, rock 32.0 °C |
| noon and 17:05 sol 2 | 500 Wh; cells 21.3 and 31.9 °C; rock 156.3 and 168.5 °C (the rock heated again) |
| the pass, 03:00 sol 3 (144,259 s) | **the call goes out**: the first won frame at 144,259-144,270 s, sol 3, cells 34.5 °C |
| dawn sol 3 (159,100 s) | 500 Wh, cells 33.5 °C, rock 91.3 °C |
| the rover log | one "back in its charging range" (sol 1, about 20:08) and no "left its charging range" from then to the end |

Wall time: about 12 minutes (the build run, then about 1,300 s of live physics at 120 Hz between the paused sleeps).

## 3. Measured (2026-12-12, `multi-sol-test.rkt`, all six cases pass)

| | worked | measured |
|---|---|---|
| first hold (noon sol 1) | 33.0 W, estimated | 33.0 W, estimated |
| the cells into the range | 20:08 sol 1 (30,130 s) | logged 20:09; never out again |
| 02:49 sol 2 (54,800 s) | 226.1 Wh, cells 14.504 °C | 225.92 Wh, 14.504 °C |
| the sol-2 pass | about 259 Wh, no call | 258.98 Wh at 55,480 s; no call |
| second hold (55,600 s) | 106-172 W settled, or about 125 W estimated | **83.1 W, settled** (263.08 Wh at the sleep) |
| full | t2 + (500 - c2) × 3,600 / P2 = 65,864 s with the measured P2 | logged 05:48 sol 2 (65,841 s); the plan's 04:23-05:13 assumed P2 above 106 W |
| dawn, noon, 17:05 sol 2 | 500 Wh; cells 13.557, 21.257, 31.856 °C; rock 32.0, 156.3, 168.5 °C | 500 Wh; 13.557, 21.256, 31.855 °C; 32.04, 156.29, 168.53 °C |
| 02:54 sol 3 | cells 34.491 °C, rock 109.7 °C | 34.490 °C, 109.74 °C |
| the call | 144,259-144,270 s, sol 3, cells 34.474 °C | 144,260.0 s, 03:00 sol 3, 34.474 °C |
| dawn sol 3 | 500 Wh, cells 33.507 °C | 500 Wh, 33.507 °C |

The one miss is the second hold: the windmill settled at 83.1 W, under the probe's 106-172 W (each run's gusts differ with where its sleep starts). The fill came at 05:48 instead of by 05:13, still before dawn: any hold over 59 W fills it there.

**What this answers.**
- **Hours a sol in the charging range:** all 24 on sol 2 and sol 3, from 20:08 on sol 1. The 10 hours assumed (daylight) is wrong in the safe direction: the vault that keeps the cells warm at night keeps them in range by day as well.
- **The bank each dawn:** (the run starts at noon on sol 1, so there is no dawn before the first night) 500 Wh at dawn sol 2 and sol 3 on the windmill: the first night gives 226 Wh, and the windmill fills the rest before dawn.
- **A 500 Wh bank needs two passes on this route** when the player sleeps from noon: the first night's held estimate (33 W) is too low, and the call goes out at 03:00 on sol 3. (The director's solve fills it on the first night because it sleeps after watching the windmill settle, at 118 W.)
