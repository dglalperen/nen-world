---
name: hatsu-part
description: Add or rebalance a composed Hatsu part in Nen World (carrier, property, effect, trigger) or a preset. Use when the user wants more Hatsu variety, a new ability idea, or a balance change to Hatsu.
---

# Composed Hatsu parts

A composed Hatsu combines a **carrier** (how aura travels or manifests, e.g. beam, cling, field, mine, relay), **properties** (what the aura is like, e.g. elastic, barbed), **effects** (what it does on contact, e.g. bind, drain, seal, pact) and **triggers** (when it fires, e.g. echo). Presets are named combinations.

Code lives in:
- `scripts/hatsu/compose/hatsu_parts.gd`: the part catalogue (ids, type affinity, capacity cost, text).
- `scripts/hatsu/compose/carriers/`: carrier behaviour and visuals.
- `hatsu_property.gd`, `hatsu_effects.gd`, `nen_effects.gd` and `effects/`: behaviour and visuals.
- `hatsu_presets.gd`: presets and `random_design`.
- `ui/hatsu_swatch.gd`: the builder's ink swatch for each part.
- `scripts/net/net_hatsu.gd`: mirroring.

## Steps

1. **Concept.** Name the Nen type, the idea in one sentence, and its weakness or counterplay. Every part needs a cost or a limit. Original names only.
2. **Catalogue entry** in `hatsu_parts.gd`: type affinity (distance penalties apply), capacity cost and description. Check `test_hatsu_compose.gd` for constraints that must keep holding.
3. **Behaviour.** Implement it in the matching place. Control effects respect diminishing returns (hold ≤ 3.5 s, seal ≤ 4.5 s per window). Effects applied for mirroring run with `NenEffects.mirroring = true` and must not re-broadcast.
4. **Mastery.** The per-move key and the effect of mastery on the move (`NenProgress.move_key`, `train_move`).
5. **Visuals and sound.** Its own visual language, in white-smoke aura style with a type tint where the system uses one. Add a swatch in `hatsu_swatch.gd` and a sound in `nen_audio.gd`, and keep it quiet in the mix.
6. **AI and net.** Make sure Tsumugi, Oboro and the wanderers can use it or counter it where sensible, and that it mirrors to clients.
7. **Tests.**
   - Add unit checks (`test_hatsu_compose.gd` / `test_hatsu_effects.gd`) for its rules.
   - Add a suite step with a screenshot (`hatsu_compose` / `carriers_*` / `hatsu_effects`).
8. **Balance.**
   ```sh
   godot --headless --path . -s scripts/hatsu/sim/duel_sim.gd -- --random=40 --seeds=2
   godot --headless --path . -s scripts/hatsu/sim/duel_sim.gd -- --only=<preset> --experiments
   ```
   Read the part's **lift** and the **worst chain-lock**. No part should be a must-pick, and no opponent should be helpless for long stretches. Compare against the previous run's numbers in the report.
