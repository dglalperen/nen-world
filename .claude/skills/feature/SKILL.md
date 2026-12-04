---
name: feature
description: Build one gameplay feature in Nen World end to end, from the Nen rule it models to polished visuals, sound and tests. Use when the user asks for a new mechanic, technique, Hatsu behaviour, UI screen, world system or story beat, or a change to how one feels.
---

# Feature development

A feature is done when it is **correct to Nen, feels good to play, looks and sounds finished, and is proven by tests**. Follow these steps in order.

## 1. Ground it in the rule

- State the Nen principle in one or two sentences, e.g. "Ken is Ren held evenly: a wall that costs stamina-like fatigue, not a flare."
- Decide what a skilled versus a novice user experiences differently: mastery, fatigue, AP cost, type affinity, vows.
- Check existing systems before inventing new ones: `AuraState`, `NenProgress` (techniques, qualities, per-move mastery), `DamageModel`, `HatsuParts`, `WorldTime`, `TrainingSpots`.
- Use original names and content only (see CLAUDE.md).

## 2. Design the contract

- Write down the public API first: the class, signals, the methods other systems call, and the data it reads and writes.
- Name the files you will own. If other systems need a hook, add the smallest one: a signal or a single method.
- Multiplayer: does it need mirroring? Player-owned state is sent by its owner; world state is host-authoritative (`scripts/net/`). Bump the network version when a packet changes.
- Graphics budget: give it a Low path through `Settings.quality_level(...)`.

## 3. Test first

- Unit-test the rules: numbers, state transitions, edge cases (zero AP, exhausted, interrupted, story stopped mid-way).
- Sketch the suite steps that will show it in game, with `PASS`/`FAIL` checks and screenshot labels. See the `game-tdd` skill.

## 4. Implement

- Typed GDScript, `##` comments that explain why.
- Inputs go through actions defined in `InputSetup`. Add the control hint (`control_hints.gd`), a Settings binding and a controller default.
- For slow-motion, use `TimeScaleCoordinator`. In story code, use the director's waits.
- Keep tuning numbers as named constants or data at the top of the file.

## 5. Polish (not optional)

- **Animation:** procedural pose layers (`procedural_pose.gd`) and blend weights; no snapping.
- **Aura:** how the white smoke responds: intensity, shape, flow to a body part. Keep it smooth and continuous.
- **Sound:** `Sfx` or the Nen audio buses. Every action gets a sound, and the mix should stay quiet.
- **HUD feedback:** use `UiStyle`, fade in and out, keep text at or above `UiStyle.MIN_SIZE`, and check it is readable at Retina scale.
- **Teaching:** a one-line hint or a mentor remark when the player first meets it.

## 6. Verify

- Run the unit tests and the new and related suites, and confirm they are clean.
- Review the screenshots (`visual-check` skill). Compare before and after for visual changes.
- For balance-relevant changes, run the duel sim or a damage table check.
- Launch the game once and play it (`godot --path .`), and watch the console for errors.

## 7. Wrap up

- Report to the user in chat: what changed for the player, how it was verified, and anything left open. Don't write summary files.
- Commit if the user wants per-feature commits; otherwise it goes into the round's commit.
