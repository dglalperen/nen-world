# Story, characters and world

## Modes

The start screen (`StartScreen`) shows the title over the live valley. It offers:

| Mode | |
|---|---|
| **Apprenticeship** | The story: an unawakened newcomer meets Nen. Techniques open one by one through Oboro's lessons and trials. Saved per beat, so *Continue* picks up where you were. Single-player |
| **Free training** | Sandbox: every technique unlocked at seasoned base stats, Tsumugi and the wanderers about, the Hatsu builder free to rewrite. Multiplayer starts from here |
| **Fudajima** | The Isle of Slips: free training that crosses straight to the island, where you race three AI hunters for the register. Also reached by the ferry at the valley's landing stage, east of the dojo. See [island.md](island.md) |
| **Character** | The character creator (`CreatorUi`): a turntable with categories for name, body, head and hair, outfit and colours. Saved to `user://appearance.cfg` |

## The apprenticeship

`StoryDirector` (`scripts/story/story_director.gd`) runs the story as a chain of beats. Each beat is a coroutine and is saved when it starts.

| Beat | What happens |
|---|---|
| **ARRIVE** | Walk in through the south gate and learn to move |
| **MEET** | The mentor, Oboro. A question; their Ren, felt but not seen; the choice of awakening |
| **AWAKEN** | Slow (meditation) or forced (aura fired into you), then Ten to stop the leak (`LessonAwakening`, `LeakPlume`) |
| **SEE** | Oboro's Ren again, now visible, and your Ten holding against it |
| **ZETSU** | Creep up on sparrows that flee from aura (`LessonZetsu`, `Wildlife`) |
| **REN** | Push back against Oboro's pressure (`LessonRen`) |
| **DIVINATION** | The glass shows your type. Throughout the onboarding, `Temperament` has been leaning it from how you played (see [nen-system.md](nen-system.md#the-six-types)) |
| **GYO** | Read numbers Oboro writes in the air and hides with In (`AuraDigit`) |
| **TRIALS** | Free time. Oboro offers whatever can be learned next |
| **GRADUATION** | Once every technique is learned and a Hatsu is sealed (`StoryChapterGraduation`) |

### Trials (`scripts/story/trial_*.gd`)

| Trial | Setup |
|---|---|
| **Ryu** | Squared up to Tsumugi. Move your aura to where her blows land and where yours go |
| **Ko** | A standing stone as hard as an adept's guard. Ordinary blows bounce off; Ko breaks it (`BreakingSlab`) |
| **Ken** | Oboro sets the sparring dummy swinging. Hold Ken through it |
| **In** | Oboro turns their back. Hide your aura before they turn round |
| **Shu** | A breaking stand of three pine boards on stone pillars. Coat the stave and break them |
| **En** | Eyes closed, Oboro hides three things. Find them by feel |
| **Hatsu** | Oboro talks you through it on the dojo mat. You design your Hatsu in the builder, seal it, and try it on the dummy |

### Graduation

1. **NIGHT:** by the meditation stone after dark. Oboro tells a little of their past, and Tsumugi comes to watch. This plays once.
2. **BOUT:** the next day before sunset, on the meadow. Oboro fights for real (`MentorFighter`, `MentorProfile`) with the Hatsu *Veiled Moon* (`OboroHatsu`). Each phase change is staged: the camera swings wide, the light goes to dusk, and a gust crosses the arena (`DuskGust`).
3. **AFTER:**
   - **Won:** the bow, Oboro's cord tied on (`GraduationCord`, worn from then on and shown in multiplayer profiles), and a credits card.
   - **Lost:** Oboro gives advice built from how the bout went, and you can try again.

Either way the valley stays open, and the journal gains a Graduation page.

### Director rules

Story coroutines must await through the director (`d.say`, `d.wait`, `d.until`, `d.next_frame()`), never a raw `process_frame`. The director's awaits carry the story run's id and stop when the run ends. A raw await would resume inside the next run and take it over.

## Characters

All original, all built on the X Bot rig and dressed procedurally (`CharacterDresser`, `Appearance`).

| Character | Who | Code |
|---|---|---|
| **Oboro** | The mentor. Indigo clothes, a calm, exacting teacher. Hatsu: *Veiled Moon* (Manipulation) | `scripts/story/mentor*.gd`, `oboro_hatsu.gd` |
| **Tsumugi** | Oboro's other apprentice and your sparring partner. A persimmon-dyed training top, white hand wraps, a headband with streaming tails. Hatsu: *Raw Silk* (Transmutation) | `scripts/opponent/` |
| **Wanderers** | Nen users passing through, generated from a seed: name, origin, background, temperament, type, tier, composed Hatsu, voice, look, and how they spend their visit. The same seed is the same person, so someone you met can come back | `scripts/wanderers/` |

## The journal (Tab / View)

An open book of washi (`Journal`) with these spreads:
- techniques and progress
- your Hatsu, move by move with mastery (`JournalHatsuPage`), and the builder entry point
- *Encountered*: everyone you've met in the valley (`WandererJournalPage`)
- *Graduation*, once you've graduated

## The valley

`WorldLayout` is the single source of truth for the land's shape:
- **The floor** is exactly flat (y = 0) within the valley radius. All gameplay structures and test routes are there.
- **Beyond it** the land rises through foothills into a ring of mountains.
- **Gameplay footprints** are reserved, so scatter keeps clear of them.

```
north (z < -20)  ledge walls, the climb to the high side
east  (x > 6)    ramps; training ground and dojo to the south-east
west  (x < -5)   jump platforms, props yard
south (z ≈ 22)   the long wall with the hidden message
centre           spawn; the divination glass at (-3.5, 0, 4)
```

| System | Code | Notes |
|---|---|---|
| Terrain | `scripts/world/terrain/` | A quadtree mesh over `WorldLayout.height_at`, Poly Haven ground textures |
| Vegetation | `scripts/world/vegetation/` | GPU grass rings around the camera, conifers built in code, broadleaf trees, ferns, shrubs, rocks; density from `VegetationField` |
| Architecture | `scripts/world/architecture/`, `sandbox_builder.gd` | The training compound: stairs, ramps, jump posts, ledges, props yard, dojo pavilion with a tiled roof, stone lanterns, weapon racks |
| Water | `scripts/world/water/` | A granite outcrop in the north-west with a waterfall and a stream |
| Time | `scripts/world/time/` | `WorldTime`: a day in `day_minutes` real minutes, or held at dawn, noon, dusk or night (Settings). The sun and moon move, and lanterns light at dusk. Story beats can hold the clock |
| Weather | `scripts/world/weather/` | Clear, overcast, light rain, morning mist, gusts. Rain wets the ground (puddles), which then dries |
| Life | `scripts/world/life/` | Small creatures by the clock and the weather; sparrows that flee from aura |
| Secrets | `scripts/world/secrets.gd`, `in_hidden_*.gd` | Aura hidden with In: a message on the wall, footprints, a needle in a crate, a thread on a pebble |

### Training spots

Walk up and press interact. The spot takes over your body's placement, shows its gauge (`TrainingHud`) and reports *strain* to `NenProgress.train()`. Practising near your limit teaches; easy or hopeless practice doesn't.

| Spot | Practice | Trains |
|---|---|---|
| **Meditation stone** | Sit and breathe with the circle | In Zetsu: rest (fatigue drains). In Ten: Ten and Control |
| **Waterfall** | Hold the shroud against the falls, and meet each surge with just enough Ren | Ten, Control, Quantity |
| **Boulder yard** | Lift stones of 60, 160, 350 and 650 kg with Ren (and Ryu into the arms) | Ren, Output (Ryu, Control) |
| **Candle shrine** | Feed a thread of aura to turn a floating leaf without stirring the flames | Control. With Gyo on, Gyo; with In, In; otherwise Ten |

Wanderers use the spots too (`TrainingSpots.nearest`, `occupy`, `release`).

## Audio

Sound is a first-class part of every mechanic. It's split into buses set up in code (`NenBuses`, `WorldAudioBuses`).

| Area | Code | Assets |
|---|---|---|
| Nen and combat | `scripts/audio/nen/` (`NenAudio`, `NenSfx`, aura loops, shot and slab voices, dummy) | `assets/audio/nen`, `combat`: synthesised |
| Composed Hatsu | `scripts/audio/hatsu/` (`HatsuSfx`, `HatsuLoopBank`) | `assets/audio/hatsu`: synthesised per carrier lifecycle, with property layers and effect onsets and loops |
| World | `scripts/audio/foley/`, `ambience/` | Footsteps by surface (`FootSurface` reads `surface` metadata), props, wind, forest, birds, water, rain, night |
| UI | `scripts/audio/ui/ui_sounds.gd` | Wooden ticks and paper sounds |
| Music | `scripts/audio/music/music_director.gd` | One meditative piece, played rarely with minutes of silence between, ducked under intense moments |

The generators and the recording credits are in [development.md](development.md#asset-pipeline) and the [README](../README.md#audio).
