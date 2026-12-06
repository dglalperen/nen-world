# Nen World

An original 3D action game in Godot 4.7.2 (GDScript, Jolt physics, Forward+ on Metal, developed on an M3 Pro MacBook). Its subject is the most realistic Nen system possible: aura as a resource you hold, push, hide and shape, learned through an apprenticeship with a mentor, then free training, sparring and a composed Hatsu of your own.

## Non-negotiables

- **Original content only.** Inspired by HxH's *Nen rules*, never its characters, names, places, art or story. No canon names anywhere, tests and placeholder data included (a test once used "Gon"; it is now "Haru"). Our cast: Oboro (mentor), Tsumugi (sparring partner), wanderers.
- **Nen realism first.** Mechanics follow the logic of the system: Ten/Zetsu/Ren/Hatsu, Gyo/In/En/Shu/Ko/Ken/Ryu, the six types and their distance penalties, vows and limits strengthening a Hatsu, AP as a finite pool with fatigue. When unsure, pick the behaviour a Nen user in the story would recognise.
- **Visual quality ships with every mechanic.** A feature is not done until it looks and sounds right: animation, aura response, particles, sound, HUD feedback. The aura is white smoke, and it must move smoothly like the anime, never as particle confetti.
- **The player experience is the test.** Controls responsive, physics believable, text readable on a Retina MacBook.
- **No summary/report markdown files** after a task. Report in chat. Project docs live in `README.md` and `docs/` (architecture, nen-system, combat, hatsu, story-and-world, island, multiplayer, controls, development) and in code comments: when a round changes a system, controls or credits, update the matching doc in the same commit.

## Layout

| Path | What |
|---|---|
| `scenes/` | Main scene and a few packed scenes; most nodes are built in code |
| `scripts/core/` | Input setup, generation cache (`gen_cache.gd`), shader warm-up, `TimeScaleCoordinator` |
| `scripts/player/`, `camera/`, `character/` | Movement, ledge climbing, procedural pose, camera rig, appearance and creator |
| `scripts/nen/` | `AuraState`, aura visuals (`aura_flame.gd`), techniques |
| `scripts/combat/`, `opponent/` | Strikes, `DamageModel`, feel FX, sparring partner AI |
| `scripts/hatsu/` | Classic Hatsu, vows, `compose/` (carriers, properties, effects, triggers, presets), `ui/` (builder), `sim/` (duel balance sim) |
| `scripts/story/` | `StoryDirector`, lessons, trials, dialogue, capstone |
| `scripts/world/`, `wanderers/` | Terrain, vegetation, architecture, `WorldTime`, weather, wildlife, training spots |
| `scripts/island/` | Fudajima, the Isle of Slips: rules, catalog, cases, `IslandState`, the `Island` autoload; `world/`, `slips/`, `ui/`, `rivals/` |
| `scripts/net/` | Multiplayer (ENet, snapshots, PvP, Hatsu mirroring, host-owned world) |
| `scripts/audio/` | `Sfx` and procedural audio buses |
| `scripts/settings/`, `ui/` | Settings + menu, HUD, journal, hints, `UiStyle` |
| `scripts/debug/` | `AutoTest` autoload and `suites/` |
| `tests/` | Headless unit tests |

Autoloads: InputSetup, AutoTest, Settings, SettingsMenu, Sfx, Progress, Net, Island.

## Code conventions

- Typed GDScript, tabs, one `class_name` per system. After adding or renaming a `class_name`, run `godot --headless --path . --import`.
- `##` doc comments on every class and non-trivial function, explaining *why* (the rule it follows, the bug it avoids), not restating the code.
- Build UI and VFX in code using `UiStyle` colours and sizes; nothing pops, things fade (`UiStyle.FADE_TIME`).
- Keep features data-driven where a designer would tune them (Hatsu parts, presets, beat hours, damage tables).
- Graphics cost scales with `Settings.quality_level(...)` and `GraphicsQuality`; every new effect needs a Low path.

## Engine gotchas (each one cost a debugging session)

- **Never set `Engine.time_scale` to 0.** Request slow-motion via `TimeScaleCoordinator` (keyed request/release, floor 0.0001).
- **Never name a `GPUParticles3D` before `add_child`.** It leaks its process material shader.
- **`is_equal_approx` has a 1e-5 floor.** An easing value stuck at 3e-6 counts as "equal to 0" and the final write is skipped. Snap small values to exactly 0.
- **Story coroutines must await through the director** (`d.say`, `d.wait`, `d.until`, `d.next_frame()`), never raw `process_frame`. These carry the story run id and park when the run ends; a raw await resumes inside the next run and hijacks it.
- **`-s` scripts compile before autoloads exist.** In a `-s` main script, `load()` anything that names an autoload inside `_initialize`, don't `preload` it.
- **Retina:** the root window's `content_scale_factor` = screen density × `Settings.ui_scale` (stretch mode disabled, so 3D stays full-res). Size UI in logical px; read layout room from `get_viewport().get_visible_rect()`, never `get_viewport().size`.
- **Autotest mode** (`Settings.autotest`) forces scale 1, skips saving settings and skips story hour holds. Code that branches on it must keep the real path tested elsewhere.

## Testing (test-driven game dev)

Every change is verified, not assumed. Details are in the `game-tdd` skill.

```sh
godot --headless --path . --import                       # after class_name changes
godot --headless --path . -s tests/test_<area>.gd        # unit tests: logic, rules, balance
godot --path . -- --autotest=<outdir> --suite=a,b,c      # scripted playtests, windowed, screenshots
godot --headless --path . -s scripts/hatsu/sim/duel_sim.gd -- --random=40   # Hatsu balance
```

- **Ask the user before running the full set** (the windowed batches). It takes over the machine for most of an hour. For small changes, run only the relevant unit test or one targeted suite, and never run tests while the user is playing.
- A suite run is clean only with **no** `SCRIPT ERROR`, `FAIL`, `leaked`, `never freed` or `still in use` lines.
- Story suites depend on order: run `onboarding` before `trials_*`, `opponent*`, `sparring` and `capstone` in one process.
- Net suites run as two processes (`net_*_host` + `net_*_client`).
- **Write test output to a fresh `mktemp -d` dir, never inside the repo.** Look at the screenshots, then remove the PNGs. Old screenshots once filled 45 GB and the disk. Kill leftover `godot` processes when a run is abandoned.
- Launch flags for profiling and isolation: `--no-gen-cache`, `--no-warmup`, `--audio-log`, `--no-world`.

## How we work

- Work comes in **rounds** (`dev-round` skill): pick themes, brief parallel subagents with **contract-first file ownership** (each agent owns specific files; shared APIs are agreed in the brief), integrate, run the whole test set, fix regressions, then commit the round.
- Single features follow the `feature` skill: Nen rule → design → test → implement → polish visuals and sound → suite with screenshots → review them.
- New Hatsu parts follow the `hatsu-part` skill; check them with the duel sim.
- Looking at the game: use the `visual-check` skill. `screencapture` has no screen-recording permission here; take screenshots through AutoTest.
- Commit after each round or finished feature, with a message summarising what changed for the player. End with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- `rm` is not permitted for Claude in this repo. Ask the user to delete scratch files (list exact paths). Prefer not creating them in the repo at all.
- Long runs: `caffeinate -d` in the background; stop it when done.
