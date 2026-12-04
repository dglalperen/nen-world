---
name: visual-check
description: See what the game actually looks like: screenshots of the world, aura, HUD, menus or a moment in play, before/after comparisons, and readability at Retina scale. Use whenever a change is visual or the user reports something looks off.
---

# Visual check

`screencapture` fails here: the terminal has no screen-recording permission. Take screenshots from inside the game with AutoTest.

## Existing suites

Most screens already have a suite that photographs them:
- `settings_menu`: every settings page
- `aura_look`: aura close-ups
- `creator`: character creator
- `gyo_hud`, `flow_smoke`
- `world_*`: terrain, vegetation, architecture, life
- `hatsu_*` and `carriers_*`: Hatsu parts

```sh
D=$(mktemp -d); godot --path . -- --autotest=$D --suite=settings_menu > $D/log 2>&1
sips -Z 1400 $D/<shot>.png --out $D/<shot>_s.png   # shrink before viewing
```

Then open the PNG with the Read tool and look at it.

## A one-off moment

Write a scratch suite, `scripts/debug/suites/zz_<topic>.gd`:

```gdscript
extends RefCounted

func run(t) -> void:
	t.player.teleport(Vector3(0, 0, 6), PI)
	t.player.camera_rig.set_view(deg_to_rad(160), deg_to_rad(-8))
	await t.wait(1.0)
	await t.shot("z01_moment")
```

Claude can't `rm`, so ask the user to delete it and its `.uid` afterwards. You can also add the shot to the real suite if it is worth keeping.

## Retina scale

AutoTest forces UI scale 1. To see the real MacBook scale in a scratch suite, apply the real scale like this:

```gdscript
Settings.autotest = false; Settings.apply_all(); Settings.autotest = true
```

Then reset `get_tree().root.content_scale_factor = 1.0` and the window size at the end.

## What to look for

- **Aura:** smooth, continuous white smoke that hugs the body, with no popping, banding or confetti particles.
- **Animation:** no limbs through the body, no snapping between poses, feet planted.
- **Lighting:** characters readable at dusk and night; lanterns and the moon carry the scene.
- **UI:** text readable (≥ `UiStyle.MIN_SIZE` logical px), nothing clipped or overflowing at 1280×720 and at Retina, consistent `UiStyle` panels.
- Compare before and after by running the same suite on the old commit (`git stash`) and on the new code.

Delete the PNGs after review: `find $D -name '*.png' -delete`.
