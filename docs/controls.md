# Controls

Every action and default binding is registered in code by `InputSetup` (`scripts/core/input_setup.gd`, layout version **2**). Keys use physical keycodes, so WASD works on any keyboard layout.

The design rule is that **your right hand stays on the mouse or the right stick**: every combat and Nen input sits under the left hand, on the triggers or on the face buttons. Play with keyboard + mouse or with a controller. The HUD hints and the menu's *Layout* page follow whichever device you used last.

## Keyboard + mouse

| Action | Input |
|---|---|
| Move | W A S D (arrows) |
| Look | Mouse |
| Jump | Space |
| Step (tap) / sprint (hold) | Shift |
| Walk | Ctrl or Alt |
| Interact (talk, train, bow in) | E |
| **Strike** | Left mouse |
| **Guard** (raise just before a blow to parry) | Right mouse |
| **Heavy** (hold to charge) | F, or Mouse 4 |
| **Kick** | Q, or Mouse 5 |
| Lock on | Middle mouse |
| Camera zoom | Mouse wheel |
| **Ren** | R |
| **Ko** (hold to gather) | X |
| **Zetsu** | C |
| **Ten** (toggle) | T |
| **Gyo** | G |
| **En** | B |
| **Cast Hatsu move 1 / 2 / 3** (tap: press · hold: charge, aim, hold) | 1 / 2 / 3 |
| **Hatsu** (the last move used) | V |
| Throw (held object) | K |
| Journal | Tab |
| Slip case, on the island (tap: pocket the loose slip closest to dissolving · hold: open the case) | I |
| Pause / settings | Esc |
| Toggle hints | F1 |
| Cycle Nen type (free training) | F2 |
| Hatsu test range (free training) | F3; then [ / ] next design, Backspace reset numbers |

## Controller

| Action | Input |
|---|---|
| Move / look | Left stick / right stick |
| Jump | A |
| Step (tap) / sprint (hold) | B |
| **Strike** | X |
| **Kick** | Y |
| **Heavy** | RB |
| **Ko** | LB |
| **Guard** | LT |
| **Ren** | RT |
| **Gyo** | D-pad up |
| **En** | D-pad down |
| **Hatsu** (tap: the last move used) | D-pad left |
| **Cast Hatsu move 1 / 2 / 3** | Hold d-pad left + X / Y / B |
| Interact (tap) / **Zetsu** (hold) | D-pad right |
| **Ten** | L3 |
| Lock on | R3 |
| Journal | View |
| Slip case, on the island | Share / touchpad |
| Pause | Menu |

Button glyphs (Xbox, PlayStation, Nintendo) can be chosen in Settings.

## Combinations

These have no button of their own. They're read from context, so both devices get them without extra buttons. Each one is its base principle performed with the guard held.

| Combination | Result |
|---|---|
| Guard + Ren | **Ken** (stays on; tap Ren again, or Zetsu, to drop it) |
| Guard + Zetsu (pad: guard + interact) | **In** (toggle) |
| Guard + Ten | **Shu** (toggle; coats a held object) |
| Guard + mouse wheel (pad: guard + d-pad up / down) | **Ryu split**: lean toward offence or defence |
| Strike + kick together | **Grab** (a connected hold throws) |
| Guard + strike (empty hands) | Heavy |
| Guard + strike (object in hand) | Throw the object |
| Guard + kick | Axe kick |
| Ko held, then any strike, kick, heavy or air move | Ko released into **that** limb |
| Strike or kick in the air | Air strike / stomp |
| Strike out of a step or sprint | Dash-in strike (sprinting kick: flying kick) |
| Jump / step while getting up | Kip-up / roll away |
| Guard + Hatsu (pad: guard + tap d-pad left) | Step to the next Hatsu move without casting |
| Guard + 1 / 2 / 3 (pad: guard + hold d-pad left + X / Y / B) | **Feint** that move: only its tell, for 2 AP |
| D-pad left held (no face button) | Hold or charge the last Hatsu move |

## Rebinding

- **Where:** pause menu → **Controls**. The **Layout** page draws the whole layout for your current device, read from the live bindings.
- **Saving:** only actions you changed are written to `user://settings.cfg`, with the layout version. New actions added in code keep their defaults even for players with an old settings file.
- **Layout changes:** when a default changes, bump `InputSetup.LAYOUT` and move the old table into `LEGACY`. `Settings` migrates old files and keeps the player's own rebinds.
- **Combination actions** (`sprint`, `grab`, `ken`, `in`, `shu`) exist with no default, so they can still be given a key of their own.
