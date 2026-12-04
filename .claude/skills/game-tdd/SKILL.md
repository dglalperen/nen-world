---
name: game-tdd
description: Test-driven game development for Nen World. Use when writing or changing gameplay code, fixing a bug, adding a suite or unit test, running the test set, or verifying a round before commit. Covers headless unit tests, AutoTest playtest suites with screenshots, the Hatsu duel sim, the clean criteria, and disk hygiene.
---

# Test-driven game dev

Three layers. Pick the cheapest one that can prove the behaviour, and always check that the change shows in the real game.

| Layer | Proves | Speed |
|---|---|---|
| Unit test, `tests/test_<area>.gd` | Rules, numbers, state machines, save formats, net packing | Seconds, headless |
| AutoTest suite, `scripts/debug/suites/<name>.gd` | Behaviour in the running game: input, physics, story flow, UI, visuals | Minutes, windowed, screenshots |
| Duel sim, `scripts/hatsu/sim/duel_sim.gd` | Hatsu balance across presets and random designs | Minutes, headless |

## The loop

1. **Write the failing check first.** Write a unit check for the rule, or a suite step that asserts the outcome (`PASS`/`FAIL` line). For a bug, reproduce it in a test before fixing.
2. Implement.
3. Run the narrow test, then the related suites.
4. **Look at the screenshots** for anything visual (`visual-check` skill). A passing assert with an ugly frame is not done.
5. Before committing a round, run the whole set (below).

## Unit tests

Pattern (copy `tests/test_settings.gd`):

```gdscript
extends SceneTree
## What this covers. Run headless:
##   godot --headless --path . --script res://tests/test_<area>.gd

var _failures := 0
var _checks := 0

func _initialize() -> void:
	await process_frame            # autoloads are ready after one frame
	var settings: Node = root.get_node("Settings")
	settings.autotest = true       # never touch the player's saved files
	_check(1 + 1 == 2, "label that reads as the rule")
	print("%d/%d checks passed" % [_checks - _failures, _checks])
	quit(1 if _failures > 0 else 0)

func _check(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("%s %s" % ["PASS" if ok else "FAIL", label])
```

- Reach autoloads with `root.get_node("Name")`, not by bare name: `-s` scripts compile before autoloads exist. `load()` scripts that name autoloads inside `_initialize`.
- Run all: `for t in tests/test_*.gd; do godot --headless --path . -s $t > "$D/u_$(basename $t .gd).log" 2>&1 || echo "FAIL $t"; done`

## AutoTest suites

A suite is a `RefCounted` with `func run(t) -> void`, run by `godot --path . -- --autotest=<outdir> --suite=<name>[,...]`. Helpers on `t`:

- `t.player`
- `t.wait(s)`
- `t.wait_until(cond, timeout)`
- `t.press_once("action")`, plus `t.action_press` / `t.action_release` (Input passthrough)
- `t.route(start, yaw, actions, [[delay, "shot"]...])`
- `t.shot("label")`: saves a PNG and logs the player's state
- `t.log_line(text)`

Conventions:
- Header comment: what the suite plays through, step by step, and its run line.
- Report checks as `t.log_line("PASS label  (detail)")` / `"FAIL ..."` (see `capstone.gd` `_check`). Log the numbers behind each check.
- Drive the **real input** (actions, interact rule) rather than calling internals, unless the step is setup.
- Leave the world as found: stop sparring, restore time of day, close menus, free spawned nodes.
- Story suites run in order in one process: `onboarding,trials_ken_in_shu,trials_ryu_ko,trials_hatsu_en,opponent,opponent_hatsu,sparring,capstone` (about 45 min).
- Net suites: start `net_*_host` and `net_*_client` as two processes with separate out dirs (`net_spar_*`, `net_social_*`, `net_host`/`net_client`, `net_quad`).

## Clean criteria

A run is clean only if `grep -E "SCRIPT ERROR|FAIL|leaked|never freed|still in use"` on its log finds nothing. Also check every unit test exits 0, and `--import` is clean after `class_name` changes.

## Full set before a commit

**Ask the user first.** It opens several game windows for most of an hour. For small changes, run only the narrow tests.

```sh
D=$(mktemp -d)
godot --headless --path . --import > $D/import.log 2>&1
# unit tests (loop above), then three windowed batches in parallel:
A=movement,ledge,aura,combat,combat_feel,techniques,progression,divination,gyo_hud,ken_in_shu,flow_smoke,settings_menu,creator,aura_look,world_land,world_vegetation,world_architecture,audio_world
B=hatsu_smoke,hatsu_shape,hatsu_body,hatsu_effects,hatsu_design,hatsu_builder,hatsu_builder_compose,hatsu_compose,hatsu_round3,carriers_btms,carriers_ec,audio_hatsu,audio_nen
C=wanderers,training_spots,world_life,net_common,net_mirror,net_ui
# plus the ordered story run and the net_spar host/client pair
```

Run each batch with `timeout 3000 godot --path . -- --autotest=$D/<batch> --suite=$X > $D/<batch>.log 2>&1`, in the background, and wait for the notification.

## Debugging a failing suite

- Reproduce with only the failing suite plus the ones it depends on (story order).
- Add a temporary scratch suite (`zz_*.gd`) or temporary prints. Remove the prints before reporting. Claude can't `rm`, so ask the user to delete scratch suites and their `.uid` files.
- Suspect state leaking between suites first: coroutines from a stopped story run, time scale requests, sparring left on, settings changed.
- Question the test before weakening it. If a rule changed on purpose, update the expectation and say why in the suite comment.

## Hygiene

- Output only to `mktemp -d` dirs, never the repo. After review, `find "$D" -name '*.png' -delete`. Screenshots once filled the disk (45 GB, ENOSPC).
- Kill abandoned runs: `pkill -f "autotest="`.
- Never let a test write the player's save. Test code keeps `Settings.autotest` / `Progress.autotest` on.
