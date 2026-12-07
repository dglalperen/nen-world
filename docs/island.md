# Fudajima, the Isle of Slips

An island apart from the valley, reached by ferry. Everything of worth on it is sealed into paper slips (*fuda*). The first visitor to hold one of every slip in the **register** wins the island. Death there is final: the island never takes you back.

The fiction is that the island is itself a Hatsu. A long-dead Nen master conjured it and bound it with conditions. Those conditions are the rules every visitor lives under, and they are why the island is so strong: a Hatsu grows with its limits.

Everything here is original: the slips, names and rules come from no existing work.

## The rules

All numbers live in `IslandRules` (`scripts/island/island_rules.gd`).

| Rule | |
|---|---|
| **One island, one world** | Each island is a separate world with its own save (`user://islands/<id>.cfg`). Multiplayer will later make one server one island |
| **Finite slips** | Each slip exists in at most `copies` copies on the whole island at once: 6 / 4 / 2 / 1 by rarity. A slip that dissolves or is spent frees its copy |
| **The case** | 32 pockets. A slip just taken is **loose**: it dissolves after 120 s unless pocketed, and at most 6 can be loose (the oldest goes first) |
| **Winning** | The first visitor whose *pockets* hold the whole register wins. The island closes: no new slips are made, but visitors may stay |
| **Yielding** | Beaten at 0 health by an ordinary blow: every loose slip dissolves, pocketed ones are kept |
| **Death** | At 0 health, a clean, unblocked, damaging Ko blow, heavy, KO move or Hatsu impact (or a moveless blow of 14+) kills. The case dissolves and the visitor is **barred** from that island for good. Walls never kill. The ban is saved at once, so quitting doesn't undo it |
| **Arrival grace** | 20 s after arriving: nothing can be lifted from you, and a would-be death becomes a yield that costs nothing |
| **Leaving** | By the pier ferry. The island keeps your case for the next visit |

Off the island, nothing about combat changes: bouts still end in a yield.

## Getting there

- **From the valley:** a landing stage east of the dojo, beside the stepping-stone trail (`ValleyPier`). The ferryman takes you across. If you are barred from the current island, he says so and offers a fresh one. Offered in free training, offline, with no story running.
- **From the start screen:** *Fudajima · the Isle of Slips* starts free training and crosses at once.
- **Back:** the ferryman on the island pier (two steps: "ferry to the valley", then "cast off"). You land at the valley stage and he greets you by how it went: won, died, yielded or simply left.

## The island

`scenes/island.tscn`, built in code under `scripts/island/world/`. The shape is in `IslandLayout`, which every system uses for heights, walkable ground and places.

| Place | Where | |
|---|---|---|
| The Pier | south | Where every visitor arrives; a sealed torii stands in the shallows |
| Town Square, The Market, The Inn | south | A quay, a square with a notice board, market stalls, an inn and houses |
| The Meadows | centre | A road north through low hills |
| Forest Edge, The Forest Shrine | north | Dense, dark forest; a shrine in a clearing |
| The Old Watchtower | east | A ruin on the cliffs; open inside |
| The Reed Marsh, Fishing Hut | west | Reeds, pools and a hut |

A faint seam of aura shows on the horizon at night. Lanterns light at dusk. The town has life without people (`IslandTownLife`): noren with each trade's kanji, paper lanterns, washing lines swaying, crates, barrels and fish baskets, a handcart, chimney smoke and sparrows by day. In the forest at dusk and night, `IslandForestLight` lifts the ambient and adds a soft cool fill and fireflies (Medium and up), so it reads as dim but navigable. Vegetation is cached like the valley's and scales with graphics quality.

## Slips

`SlipCatalog` holds every slip as data: 20 register treasures, 8 workings and 4 trade treasures. The full table is in [the catalog section](#the-catalog) below.

### Where slips come from

The world places 50 `slip_site` markers and 6 `beast_zone` markers. `SlipSpawner` fills them with `SlipSource`s, choosing slips by source, rarity and copies left, seeded by the island so a resumed island looks the same. A taken source refills later, rarer slips more slowly. The player and AI rivals take through the same `SlipSource` API, so a slip is never taken twice.

| Source | The Nen it asks for | What you see |
|---|---|---|
| **hidden** | **Gyo** | A slip under In: invisible until Gyo, then it condenses out of the air |
| **felt** | **En** | Turned earth. When your En covers it a faint ring pulses; interact while the reading is fresh (12 s) to dig it up |
| **sealed** | **Ko** | A chest with a red paper seal. A plain blow rings off ("SEALED · KO"); a Ko blow with enough charge (0.2 + 0.1 × rarity) burns the seal and the lid jumps open. The seal re-forms after 45 s |
| **market** | trade | A stall with the slip on a line. Swap one spare slip for it: a working, a trade treasure, or a second copy of a register treasure. The slip you give is spent |
| **task** | errands | The notice board and the inn post six original tasks (hold Zetsu at the shrine, show an En slip, visit four places, Ren on the pier...). Reading one also teaches three rumours for the guide. The Key of the Ebb asks for three finished errands |
| **trial** | a technique | A girded stone with a circle that fills: hold Ren, a 70/30 Ryu lean, a Shu-coated stave strike, or three Hatsu uses. Progress drains when you stop |
| **drift** | eyes | A slip on the wind that settles somewhere; blown away after 4 minutes |
| **beast** | a fight | Conjured aura beasts carry a slip each (below) |

Every slip is a small washi fuda with its kanji in ink, a vermilion border, a curl of white smoke and a soft glow by rarity. When taken it flies into your hand. Low quality keeps the paper, ink and one smoke wreath; higher presets add the glow, peeling wisps and a light on rare slips.

### Beasts

Low, long bodies of white aura smoke with a pale mask, their slip faintly visible inside (`SlipBeast`). They prowl, notice you, sidle in, crouch into a tell, lunge and recoil. By day they are thin and slow; at dusk and night dense and quick. They can be locked on, and every strike, held object, thrown prop and Hatsu reaches them; a blow into the tell is a counter-hit. Beaten, the body unravels and the slip flies to whoever won. A beast's bite makes you yield, never die.

### Workings

One-use slips, spent through the case panel (`IslandState.use_working`). A refused working is not spent.

| Working | Slip | Does |
|---|---|---|
| ferry | Ferryman's Fold 渡 | Travel at once to a place you have walked to |
| trace | Red Thread 縁糸 | A marker on a chosen visitor for 90 s |
| glance | Paper Eye 覗 | Read a visitor's pockets (reach 20 m) |
| lift | Light Fingers 掏 | Take a random pocketed slip from a visitor in reach (6 m) |
| latch | Iron Clasp 錠 | Lifts against you fail for 180 s |
| mirror | Turning Water 返水 | The next trace, glance or lift aimed at you turns back on its user (within 300 s) |
| census | Island Tally 数 | How many copies of a slip exist and how many are held |
| recall | Homeward Tide 帰潮 | Back to the pier at once, even out of a fight |

## Interface

`IslandHud`, built in code with `UiStyle`.

- **Strip (top centre):** 札 and the register count with a tick per treasure; under it, loose slips with timers (warning under 30 s, pulsing under 10 s), the pocket hint, and the current task.
- **Toasts (right):** slips gained, lost, dissolved, lifted, traded, and workings used on you.
- **The case** (**I**; pad: Share / touchpad). A tap pockets the loose slip closest to dissolving; a hold (or a tap with nothing loose) opens the case. It pauses in single player.
  - Pockets page: the 8 × 4 grid, the loose row and a detail pane. Enter pockets or uses, X / Y takes a slip out, Q / E or LB / RB turns the page. Mouse works too.
  - Register page: found slips show their text; missing ones show how they are found, once you have learned it (rumours from tasks; saved per island).
  - Using a working opens a chooser: visited places for ferry, any visitor for trace, the locked or nearest visitor in reach for glance and lift, a slip for census.
- **Results:** a trace marker (or an edge arrow with distance), glance and census cards (the census goes to two columns when long), a white smoke wash for ferry and recall. Cards sit under the strip and clear of the bout bars and tip plates.
- **Prompts and voices** (`IslandPrompt`): every island prompt (slips, the notice board, the ferrymen) and the ferrymen's lines are screen-space plates at the combat tips' size, with the key on a cap. They stay on screen however close the camera is and step below the strip. Identical toasts within a second show once. Floating slips fade out as the camera comes close.
- **Win:** the winner gets a banner (return to the valley, or stay). Everyone else learns who completed the register and that the island is closed.
- **Death:** "The island will not take you back." Three seconds later you are in the valley.

## AI rivals

Three hunters land with you (`RivalSpawner`, ids `rival:0`..). They step off one after another from spots ahead of you and to the sides on the pier (`RivalSpawner.LANDING`), never between the camera and you. They are visitors exactly like the player: they arrive through `Island`, take slips through the same `SlipSource` API, pocket what they take, and live under the same rules. A rival that dies is barred for good and a new one takes its place on a later visit; survivors of a resumed island come back with their cases.

Each island picks three of five temperaments, all different. A rival's tier is the player's level ±1 (capped at Adept), with a type, look and composed Hatsu generated like a wanderer's (`RivalIdentity`).

| Temperament | Epithet | Yields at | Pace | Plays |
|---|---|---|---|---|
| greedy | the Magpie | 20% | ×0.86 | Sometimes holds a slip loose a little too long |
| cautious | the Lantern | 32% | ×1.10 | Keeps out of the forest at dusk and night |
| ruthless | the Hook | 8% | ×0.95 | Challenges most; the only one who can kill another rival off-screen |
| scholar | the Ledger | 25% | ×1.15 | Explores new places, uses census |
| sly | the Fox | 18% | ×1.00 | Lifts and glances most |

- **Hunting** (`RivalBrain`, deterministic per seed): it picks a place by the register slips it still lacks, the sources it can work, danger and the hour, walks there and reports the visit. At the place it really uses the technique a source asks for, visibly: Gyo (eye glow, head sweep), En (the sphere), a Ko heavy into a seal, Zetsu or a Ren flare for tasks and trials. Novices know Gyo, Ren and Zetsu; Steady adds En and Ko; Adept adds In.
- **Workings:** trace and glance on whoever leads, lift when close to full pockets, latch when carrying a lot, recall when losing badly, ferry for long trips.
- **Meeting you** (within about 9 m), when not hostile: a nod and a bow, a bargain line, or a challenge. A challenger walks up and waits; stay close to fight, walk away to drop it. No rival challenges or lifts from anyone in arrival grace.
- **Ambushes** (`RivalBrain.should_ambush`, deterministic): some rivals turn on you inside their near range (12–15 m, halved if you hold Zetsu) when they can see you. The Hook attacks on sight; the Magpie when you carry more register slips, are weak, or it is 3+ behind the leader; the Fox when you are weak, or richer or ahead and not clearly stronger; the Lantern and Ledger only when you are weak and they are stronger. "Weak" is under 40% health or 25% AP.
  - **The tell** (1.0 s for a Novice, down to 0.6 s for an Adept): it stops, barks, squares up and flares Ren. An Adept Hook, Magpie or Fox instead goes dark in Zetsu and comes in unseen, so only En catches it. Gyo on a hostile rival reads "Their aura leans toward you, bristling."
  - **Then a bout with no bow**, under a 襲 banner and an "Ambush" toast, opening with a heavy (with Ko if it has it). The ambusher keeps its current health and AP.
  - **Getting away:** run past 25 m and it gives up after a few seconds (the Hook chases longest); recall or ferry ends it at once.
  - **Limits:** never in arrival grace, never on someone at 25% health or less, never while it is under half health itself, and not again for 3 minutes after any fight with you (90 s after you escape, 45 s after anyone yields). A rival that wins tries Light Fingers on you.
- **Stakes:** a rival yields at its temperament's threshold (losing its loose slips) and dies from a lethal blow at 0 health (`Island.is_lethal_blow`): it falls, its aura goes out and it fades with paper wisps. One blow gets one verdict: a killing blow shows no yield first. A yield ends the fight at once: a yielded rival can't be killed until that bout is over (the yield, the card, the beat after), and the player can't be killed for `Island.YIELD_BEAT` seconds after yielding (3 s). After that, a fresh attack follows the ordinary lethal rule. A rival that beats you stops the bout and you yield; no rival finishes off a downed player.
- **Reading them:** Gyo on a rival shows its type and how heavy its case is ("A few sealed slips hum in their aura…"); a glance working reads it exactly.
- **Pace:** about 64–86 minutes to complete the register when nobody interferes (`PACE_MINUTES` 75 in `rival_brain.gd`, scaled by temperament). Fights, contested slips, tasks and trials stretch it.
- **Cost:** brains run at 6 Hz, staggered. Far from the player (beyond 55–70 m) a rival's body is hidden and frozen and a simulated point moves instead; two far rivals settle a fight off-screen, and near you they fight a real bout.

## Architecture

The island is host-authoritative from the start, so multiplayer can take it over without changing the rules.

| Class | Role |
|---|---|
| `IslandRules` | The fixed rules and numbers |
| `SlipCatalog` | Every slip as data (cached) |
| `SlipCase` | One visitor's pockets and loose slips. Pure logic |
| `IslandState` | The whole island as its host keeps it: visitors, cases, copies, bans, the winner, the clock. Pure logic, no nodes, unit-tested headless |
| `Island` (autoload, `island_session.gd`) | The one door: the world, UI and rivals call `request_*` and listen to signals; nothing else touches `IslandState`. Saves, scene travel, autosave every 30 s, the lethal check (`local_struck`, called from `PlayerCombat`) |
| `IslandLayout` | The island's shape: heights, walkable ground, places |
| `SlipSource`, `SlipSpawner`, `SlipBeast`, `IslandSkills` | Where slips come from; the skills dict (`gyo`, `en`, `ko`, `ren`, `zetsu`, `in`, `power`...) is the same for the player and rivals |
| `IslandHud`, `IslandCasePanel`, `IslandGuide` | The interface and the learned "found" hints |
| `RivalSpawner`, `RivalHunter`, `RivalBrain`, `RivalBody`, `RivalIdentity` | The AI hunters: spawning and level of detail, the planner (pure logic), the visible body (a `Wanderer`), the generated identity |

Visitors are keyed by a stable id: `"you"` in single player (a profile token in multiplayer later), `"rival:<n>"` for AI hunters. Bans are kept by that id. In autotest and unit tests no island save is read or written.

Tests: `test_island_core` (rules, case, state, workings, trades, lethal blows, session), `test_island_slips` (sources, spawner, beasts, HUD), `test_island_world` (layout, markers, the scene), `test_island_rivals`.

## The catalog

Copies follow rarity: 6 / 4 / 2 / 1.

**The register (20)**

| Slip | | Source | Rarity |
|---|---|---|---|
| Lantern Moth | 灯蛾 | drift | 0 |
| Salt Needle | 塩針 | market | 0 |
| Rain Ledger | 雨帳 | task | 0 |
| Listening Pot | 聴壺 | hidden | 0 |
| Ember Seed | 熾種 | beast | 0 |
| Knotted Road | 結道 | felt | 0 |
| Quilt of Short Naps | 仮寝 | task | 0 |
| Glass Carp | 玻鯉 | felt | 1 |
| Crow's Wage | 鴉銭 | market | 1 |
| Weather Comb | 晴櫛 | hidden | 1 |
| Stone Tea | 石茶 | trial | 1 |
| Thornback Hare | 棘兎 | beast | 1 |
| Twin Ink | 双墨 | drift | 1 |
| Hollow Mask | 虚面 | sealed | 2 |
| Marrow Flute | 髄笛 | trial | 2 |
| Star-Catching Net | 星網 | felt | 2 |
| Moon-Horned Ox | 月角 | beast | 2 |
| The Founder's Brush | 祖筆 | sealed | 3 |
| Key of the Ebb | 潮鍵 | task | 3 |
| The Unsetting Lantern | 不落 | trial | 3 |

**Trade treasures (not in the register):** River Pearl 川珠 (market), Cedar Charm 杉守 (drift), Fishwife's Chart 漁図 (task), Amber Bee 琥蜂 (beast).
