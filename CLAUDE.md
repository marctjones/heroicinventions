# Heroic Inventions: working notes for a session

A Godot 4 .NET game (the Lonely Rover) over a Racket machine language and an engine-independent C# solver. The README says what the project is. This file says how to work in it. The rules are in [docs/conventions.md](docs/conventions.md); read its "Done when" and "Traps already met" before changing anything.

**Trust `git log`, `gh issue list` and the code over any note, hand-off or plan.** Dated notes live in `docs/archive/` and are out of date by design. The plans in `docs/plans/` are design rationale that source files cite; they are not a to-do list.

## Layout

| Path | What |
|---|---|
| `racket/heroic/` | the `#lang heroic` package: DSL, compile-time checks, emitter, geometry; `tests/` holds the Racket tests |
| `racket/machines/`, `racket/maps/` | machine and map sources; `racket/build.rkt` writes `game/machines/*.machine`, meshes, maps and `materials.json` |
| `src/HeroicInventions.Sim/` | the C# solvers, `.machine` reader, `MachineRuntime`, editor (`BuildSession`, `Lessons`); no Godot dependency |
| `src/HeroicInventions.SimHost/` | runs a machine's solvers without Godot, for Racket tests |
| `tests/HeroicInventions.Sim.Tests/` | xUnit tests of the above |
| `game/` | the Godot project: `scripts/` (views, build mode, rover), `worlds/`, `lessons/`, `routes/` |
| `tools/` | scripts that drive the game in a hidden window, and the release script |

A feature is done only when it is in all four layers it touches: the Racket DSL, the C# sim, the Godot view, and the editor (conventions, "Done when"). Prefer putting logic in `Sim`, where it can be tested without a window.

## C# projects

`Directory.Build.props` sets `Nullable` and `ImplicitUsings` for every project and makes a nullable warning an error (other warnings stay warnings). The target frameworks differ on purpose: the game and `Sim` are net8.0 (Godot), the tests and `SimHost` net10.0 (the runtime installed on the dev machine). Do not move `SimHost` to another framework without clearing `src/HeroicInventions.SimHost/bin`: `racket/heroic/simhost.rkt` takes the first `bin/Release/<framework>` folder it finds, so a stale one wins silently.

## Running the tests

Three tiers, cheapest first. Times are measured on an Apple M-series Mac (2026-12-11); a busy machine makes them several times longer.

| Tier | Command | Time |
|---|---|---|
| C# solvers (what CI runs) | `dotnet test tests/HeroicInventions.Sim.Tests` | about 1.5 min |
| Quick Racket (what CI runs) | `raco test racket/heroic/tests/{bimetal,geometry,handson,map}-test.rkt` | about 40 s |
| Slow pure Racket | `raco test racket/heroic/tests/machine-test.rkt racket/heroic/tests/thermal-mass-test.rkt` | about 11 min and 2.5 min of CPU |
| Godot-driven Racket | `raco test racket/heroic/tests/<name>-test.rkt`, one at a time | minutes each; the whole directory is about 20 min |

- Most files in `racket/heroic/tests/` start headless Godot. Run them one at a time: timing tests (`sleep-charge`, `rover-dig`, `vault-zone`) flake under load, so rerun a failure alone before believing it.
- `raco test` is not matched by `pkill -f "raco test"` (its command line is `raco -l- raco/main.rkt test`). Stop a stale run by process id, and only one you started.
- CI is `.github/workflows/ci.yml`: the first two tiers, on every push to `main` and every pull request. It does not run the Godot-driven tests.
- A passing exit code does not show a machine works. Check a trace against a number worked out beforehand, and look at the frames (conventions).

## Running the game without taking over the screen

- Godot is not on `PATH`: `/Applications/Godot_mono.app/Contents/MacOS/Godot`.
- `tools/gui-check.sh --hidden VAR=value ... -- 'wait 30; shot /abs/path.png; quit'` runs the real window in the background, never takes focus, and feeds scripted input through Godot's own pipeline. `HEROIC_INPUT_FILE=<steps file>` takes the same steps, one a line, and so can hold `shot` and `quit`. Use it, not computer-use, for GUI checks. The step vocabulary is in `game/scripts/ScriptedInput.cs` and `Main.Director.cs`; the environment variables are in conventions.
- Headless Godot has no real window, so projected screen positions there are meaningless.

## Worktrees and parallel sessions

- One session merges and pushes `main`. Others work in their own worktree and branch and hand back; list the files each owns.
- A fresh worktree needs `racket racket/build.rkt` (the gitignored mesh catalogue), then `cd game && dotnet build && /Applications/Godot_mono.app/Contents/MacOS/Godot --headless --import` once, or the first Godot run hangs.
- In a worktree, put `PLTCOLLECTS=$PWD/racket:` in front of `racket`/`raco`, or the main checkout's `heroic` package is used silently.
- Before starting work, check `git branch -a`, `git worktree list` and the other sessions, and say what you are changing.

## Generated files

`game/machines/*.machine`, `game/meshes/*.glb`, `game/maps/*.map` and `src/HeroicInventions.Sim/Materials/materials.json` are committed so players need no Racket. Regenerate them with `racket racket/build.rkt` and commit the result with the source change. A rebuild on Linux x64 with Racket 9.0 differs from one on macOS arm64 with Racket 9.3 in 22 files (#283), so regenerate on the same machine and Racket version as before until that is understood, and expect a diff you did not cause if you do not.

## Git

- Work lands on `main`, which stays green: run the C# tier and any test you touched first. Do not push a commit that is unfinished or unverified; use a branch for that.
- A commit's subject says what changed in the player's or the code's terms and ends with the issue number, `(#NNN)`. Say in the body what was checked and what was not.
