# Architecture

How Nen World is put together: the engine setup, the parts of the game, how one frame flows, and the rules that keep it testable.

## Engine setup

| | |
|---|---|
| Engine | Godot 4.7.2, standard (GDScript) build |
| Renderer | Forward+ (Metal on macOS), MSAA 2×, 8192 directional shadow atlas |
| Physics | Jolt, physics interpolation on |
| Main scene | `scenes/sandbox.tscn` |
| Base viewport | 1600 × 900, stretch disabled. UI is scaled with `content_scale_factor` (see [Retina](#retina-and-ui-scale)) |

### Autoloads

| Name | Script | Role |
|---|---|---|
| `InputSetup` | `scripts/core/input_setup.gd` | Registers every input action and default binding in code (layout version 2, migrated from older layouts) |
| `AutoTest` | `scripts/debug/auto_test.gd` | Scripted playtests, inactive unless `--autotest=` is passed |
| `Settings` | `scripts/settings/settings.gd` | Bindings per device, camera, display, graphics presets, audio buses, UI scale. Saved to `user://settings.cfg` |
| `SettingsMenu` | `scripts/settings/settings_menu.gd` | The pause menu (Layout, Controls, Camera, Audio, Display, Interface, Multiplayer), built the first time it opens |
| `Sfx` | `scripts/audio/sfx.gd` | One place to fire one-shot sounds by event name |
| `Progress` | `scripts/progression/progress_store.gd` | The player's `NenProgress` across sessions (`user://progress.cfg`). Sandbox mode unlocks everything |
| `Net` | `scripts/net/net.gd` | Multiplayer session, protocol, peers |
| `Island` | `scripts/island/island_session.gd` | Fudajima: the one door to the island's rules (`IslandState`), its saves (`user://islands/`), scene travel and the lethal check. Idle off the island. See [island.md](island.md) |

## Scene composition

Very little is authored in `.tscn` files. Systems build their nodes in code, so layout and tuning stay in one readable place.

```
Sandbox (Node3D)                       scenes/sandbox.tscn
├── WorldEnvironment, Sun              sky panorama shader + Poly Haven HDRI
├── Ground        ValleyGround         terrain mesher over WorldLayout.height_at
├── Vegetation    Vegetation           GPU grass rings, forest, undergrowth, rocks
├── Level         SandboxBuilder       the training compound (stairs, ramps, ledges, props yard, dojo)
├── Player        player.tscn          CharacterBody3D + X Bot model (see below)
├── Secrets       Secrets              In-hidden content only Gyo reveals
├── DivinationStation                  the glass of water
├── GyoVision     (CanvasLayer)        screen effect of Gyo
├── HUD           (CanvasLayer)        AuraHud, TechniqueHud, TypeHud, ControlHints
├── StoryDirector                      the apprenticeship (start screen first)
├── PartnerSpawner                     Tsumugi on the dojo mat
├── WorldSystems                       time, weather, water, life, training spots, world audio
└── WandererSpawner                    wandering Nen users
```

`scenes/player/player.tscn`: `Player` (CharacterBody3D) holds:
- `Visual/LeanPivot/Model`: the X Bot GLB
- `Animator` (PlayerAnimator): an AnimationTree driven from the movement state
- `Nen` (NenController) and `AuraVisual`
- `Look` (PlayerLook: appearance and outfit)
- `Foley` and `NenAudio`
- `LedgeClimber`
- `CameraRig`: yaw, pitch, spring arm and camera

At runtime the Player also creates:
- `PlayerMoves`: step, sprint, air moves, getting up
- `PlayerCombat`: strikes, guard, hits, health
- `ProceduralPose`: the procedural animation layers
- `PlayerFootIK`
- the lock-on

The same body is reused as a puppet for remote players (`RemotePlayer`).

## Logic and presentation kept apart

Every rule of the game lives in a **pure-logic class**: `RefCounted`, no nodes, no rendering. It can be stepped and unit-tested headless. Nodes only read those classes and draw or play the result.

| Pure logic (tested in `tests/`) | Presentation that reads it |
|---|---|
| `AuraState`: modes, AP, Ren, Ken | `AuraVisual`, `AuraFlame`, `NenAudio`, `AuraHud` |
| `AuraFlow`: regions, Ryu, Ko, Gyo, En, the split | `KoVisual`, `GyoVisual`, `EnSense`, `RyuSplitHud` |
| `NenStats`, `NenProgress`, `NenType` | `ProgressUi`, journal pages, `TypeHud` |
| `DamageModel`, `GuardState`, `Grapple`, `StrikeMove` | `PlayerCombat` (hit feel), `HitEffect`, `GuardMeter`, `DamageNumber` |
| `HatsuParts`, `HatsuDesign`, `HatsuConditions`, `HatsuDraft` | `HatsuBuilder`, carriers' visuals, effect visuals |
| `OpponentBrain`, `OpponentTier`, `MentorProfile` | `SparringPartner`, `MentorFighter`, `Wanderer` |
| `NetSnapshot`, `NetHit`, `NetEffect` | `RemotePlayer`, `NetPvp`, `NetHatsu` |
| `WorldTime`, `WorldWeather`, `WorldLayout` | `DayLighting`, `WeatherFx`, terrain and vegetation |

## A frame, from input to pixels

1. **Input:**
   - `Player` reads movement.
   - `NenController` reads the Nen actions (Ten, Zetsu, Ren, Ko, Gyo, En, Hatsu, and the guard combinations for Ken, In and Shu).
   - `PlayerCombat` reads the strike, kick, heavy and guard actions, with a buffer.
2. **Nen step:** `NenController` steps `AuraState`, which updates the reserve, the shroud intensity and the mode. It then steps `AuraFlow`, which updates the regional shares, Ryu requests, the Ko charge and the bias. Live `NenStats` come from `NenProgress`.
3. **Combat step:**
   - `PlayerCombat` advances the current `StrikeMove` (windup, active, recovery) and asks `AuraFlow` for Ryu into the striking limb.
   - During the active frames it sweeps the fist, shin or object for targets in the `strike_target` group.
   - A contact builds a `Strike`, and the target resolves it: first against `GuardState` (parry, block or break), then through `DamageModel`.
4. **Hatsu:** `ComposedHatsu` (or a classic `HatsuTechnique`) runs its trigger. When it fires, the move's carrier spawns. On contact, `HatsuEffects` applies effects to `NenEffects` on the target.
5. **Pose:**
   - `PlayerAnimator` plays the base clips.
   - `ProceduralPose` layers combat poses, reactions, leaning and Hatsu overlays.
   - `PlayerFootIK` fits the feet to the ground.
   - The held-object grip runs last.
6. **Feedback:**
   - Visuals read the logic state: aura flame, trails, hit effects, HUD.
   - Sound comes from `Sfx` and the per-system audio nodes.
   - Hit-stop and slow motion go through `TimeScaleCoordinator`.

### Groups used as interfaces

| Group | Meaning |
|---|---|
| `strike_target` | Can be hit: implements `take_strike(strike: Strike) -> DamageModel.Result` (the player's own body uses `PlayerCombat.receive_strike`) |
| `nen_user` | Has an aura other systems may read (Gyo, En, the Ryu read) |
| `in_hidden` | Hidden with In: `set_gyo_reveal(amount)` shows it to Gyo |
| `en_sense` | Felt by En |

## Save data (`user://`)

| File | Owner | Contents |
|---|---|---|
| `settings.cfg` | `Settings` | Bindings (only rebinds, plus the layout version), camera, display, graphics, audio, UI scale |
| `progress.cfg` | `Progress` | `NenProgress`: experience per quality, techniques and proficiency, type, Hatsu design, mastery |
| `story.cfg` | `StoryDirector`, graduation record | The current beat, what has been completed |
| `appearance.cfg` | `AppearanceStore` | The character's look |
| `wanderers.cfg` | `WandererLog` | Wanderers met (by seed) |
| `net.cfg` | `Net` | Player name, last address and port |
| `combat_tips.cfg` | `CombatTips` | Which first-time tips were shown |
| `gen_cache/` | `GenCache` | Deterministic generated data (vegetation scatter and similar), rebuilt when missing |

Autotest runs ignore the saved settings and don't write them, so scripted playtests can be reproduced.

## Performance and graphics quality

- `Settings` has four graphics levels (0 Low, 1 Medium, 2 High, 3 Ultra) plus Custom, and `GraphicsQuality` maps them to concrete numbers. **Every effect has a Low path.**
- **Generation cache:** world data built from fixed seeds is cached in `user://gen_cache` (`--no-gen-cache` disables it).
- **Warm-up:** `Warmup` compiles shaders and pays other first-use costs a little each frame while the start screen is up, so the first fight doesn't stutter (`--no-warmup`, `--warmup-log`).
- **Performance suites:** `perf_cpu` and `perf_gpu` measure frame time and render cost over fixed camera views.

## Retina and UI scale

- The root window's `content_scale_factor` is the screen density × `Settings.ui_scale` (the *Interface size* slider). The stretch mode is disabled, so 3D renders at full resolution and only the UI scales.
- UI is sized in **logical px**. Read available room from `get_viewport().get_visible_rect()`, never `get_viewport().size`.
- On first launch the window is sized from the density.
- Autotest forces scale 1, so screenshots can be compared.

## Time

**Never set `Engine.time_scale` to 0**, and never set it directly at all. Hit-stop, parry flashes, Foresight and slow motion each request a scale from `TimeScaleCoordinator` (a keyed request and release, floor 0.0001), which owns the value.

## Conventions

- Typed GDScript, tabs, one `class_name` per system. Run `godot --headless --path . --import` after adding or renaming a class.
- `##` doc comments on every class and non-trivial function. They explain the *why*: the Nen rule followed, the bug avoided.
- UI and VFX are built in code with `UiStyle` colours, sizes and fades. Nothing pops in.
- The plain aura is **white smoke**: smooth, continuous and flame-like, never particle confetti.
- Original content only: no canon names, even in tests or placeholder data.

More engine gotchas are listed in `CLAUDE.md`.
