# Hatsu catalog

Every Hatsu currently in the game: the **19 presets** you can pick in the builder or wear in the F3 test range, and the **story characters' Hatsu**. Each one is original.

For how Hatsu work in general (parts, triggers, capacity, vows, mastery), see [hatsu.md](hatsu.md). The source of truth is `scripts/hatsu/compose/hatsu_presets.gd`. Tsumugi's and Oboro's Hatsu are in `scripts/opponent/opponent_hatsu.gd` and `scripts/story/oboro_hatsu.gd`.

## How to read this

**Casting:**
- Keyboard: keys **1 / 2 / 3** cast moves 1–3, and **V** repeats the last move.
- Controller: **hold d-pad left + X / Y / B**.
- **Guard + a cast key** feints the move: you show its tell without casting it.

**Triggers** (when a move goes off):

| Trigger | What you do |
|---|---|
| **On Press** | Cast it. Carriers that are held (a shot gathering, a chain staying latched, a beam) last as long as you hold the key |
| **Charged** | Hold to gather, release to fire. Longer gathers are stronger. A quick tap snaps out with a little charge |
| **Follow-through** | Tap to arm it. Your next blow that lands sets it off |
| **Riposte** | Tap to arm it. The next blow *you take* sets it off |
| **Lying in Wait** | Tap to set it. It waits and goes off when someone comes close |
| **Fuse** | Tap to set it. It goes off by itself after a fixed time |
| **Echo** | It goes off, then a fainter copy follows a moment later |

Tapping again while a move is armed, set or burning stands it down.

**Effect levels** are Light, Firm (the default) and Deep. Each preset is listed under the type it was written for. As another type it's weaker and takes more memory capacity (see [hatsu.md](hatsu.md#memory-capacity)).

**Try them:** in free training, press **F3**, pick the preset (its *How it plays* sheet explains it in the game) and choose *Go to the range*.

**Lying in Wait on a field, pillar, slab, bulwark or tether** leaves a faint ring of aura where you aim (round your feet for a close field or a bulwark). It goes off when someone else comes near it. It thins away after about 30 s, comes undone if you wander out of its reach, and only one can be set per move. Like every trap, it's partly hidden: Gyo shows it, En feels it, and In hides it fully.

---

## Enhancement

### Mending Knuckle
*Every blow that lands knits your own wounds; struck back, the skin turns to plate.*

| Key | Move | How to use | What it does |
|---|---|---|---|
| 1 | **Knit**: Laden Blows | Tap. Your fists light up, and your next few landed blows each spend a charge | Impact + Mending: each blow hurts them and heals you |
| 2 | **Plate**: Whole Body, Riposte | Tap to arm. The next blow you take sets it off | Hardening: your skin turns to plate for a while |

**Plan:** brawl. Light your fists, trade blows, and keep Plate armed so getting hit pays you back. It wins long fights on sustain.

### Anvil Fall
*All the aura sunk into one fist and made as heavy as wet stone, gathered slowly and brought down.*

| Key | Move | How to use | What it does |
|---|---|---|---|
| 1 | **Anvil**: One Point, Heavy, Charged | Hold to pool all your aura into the right fist (the rest of you thins), release, then land a right | Deep Impact + Repulsion: one crushing blow that throws them |

**Plan:** one move, one huge hit, and the cheapest way to deal a single big blow. While you gather you're thin everywhere else, so gather out of reach, then close in.

### Second Thunder
*A heavy shot thrown from the shoulder, and a breath later its echo, thinner and harder to see, along the same line.*

| Key | Move | How to use | What it does |
|---|---|---|---|
| 1 | **Thunderclap**: Aura Shot, Heavy, Echo | Tap or hold to gather, release to throw. A fainter copy follows 0.25 s later | Deep Impact + Repulsion, twice |
| 2 | **Afterglow**: Whole Body, Charged | Hold to gather, release | Mending on yourself |

**Plan:** a fast finisher. Someone who blocks or stands their ground eats both halves. Heal between exchanges.

## Transmutation

### Rubber Snare
*An elastic line that reels its catch in and holds it; fists that answer a blow with a jolt.*

| Key | Move | How to use | What it does |
|---|---|---|---|
| 1 | **Snap Back**: Tether, Elastic | Aim and cast. The chain latches onto the first thing it hits; hold to keep it latched | Reeling + Binding: pulls them in and holds them |
| 2 | **Live Wire**: Current, Riposte | Tap to arm (your fists charge). The next blow you take discharges it | Jolt + Light Impact |

**Plan:** a grappler. Snare them, reel them into your fists, and let Live Wire punish them for hitting back.

### Hook and Thorn
*A lash of burr-hooked aura that drags its catch in and leaves thorns in it, and knuckles grown thorns of their own.*

| Key | Move | How to use | What it does |
|---|---|---|---|
| 1 | **Thorn Lash**: Tether, Barbed | Aim and cast, hold to keep it latched | Reeling + Drag; the hooks keep stinging |
| 2 | **Burr Knuckles**: Laden Blows, Barbed | Tap. Your next landed blows carry it | Impact + Light Jolt, with thorns |

**Plan:** wear them down. The hooks keep stinging and every slow lasts longer, so runners get caught.

### Tar Step
*A pool of sticky aura that drags at every step taken in it, and hands that brand whatever they grip.*

| Key | Move | How to use | What it does |
|---|---|---|---|
| 1 | **Tar Pool**: Expanse, Adhesive, Lying in Wait | Tap to set the field. It blooms when someone comes close | Drag + Light Binding inside it |
| 2 | **Gecko Brand**: Tacky Grip | Hold. Your palms turn sticky, so you can climb walls or hang on someone | Brand + Light Impact on whatever you grip or hit |

**Plan:** control the ground. Lay the pool where they'll come, then grab and brand them while they're stuck.

## Emission

### Lamplighter
*Quick sparks that leave a wick of aura on whatever they touch; then every wick is lit at once, wherever it stands.*

| Key | Move | How to use | What it does |
|---|---|---|---|
| 1 | **Wick**: Aura Shot | Tap for a quick spark, or hold to gather. Short reach | Brand + Light Impact |
| 2 | **Kindle**: Relay Burst | Tap. A spark runs to **every body you've branded**, round corners and behind cover | Impact + Repulsion at each mark |

**Plan:** brand first, burst later. **Kindle does nothing without a mark**, so land Wick first. You can hit people you can't even see.

### Grey Tide
*A bank of stinging mist that drags at everyone caught in it, then a slow orb that a dragging body can't outrun.*

| Key | Move | How to use | What it does |
|---|---|---|---|
| 1 | **Fog Bank**: Expanse, Mist | Cast. It forms around you, or where you aim for a far anchor | Drag + Light Impact inside the mist |
| 2 | **Tide Lamp**: Seeker Orb | Cast. A slow, heavy orb turns after the nearest target | Impact |

**Plan:** slow them, then send an orb they can't step away from.

### Lantern Volley
*Three ways to send aura away: a ray that scorches and shoves, a ball gathered to bursting, a charge left lying on the ground.*

| Key | Move | How to use | What it does |
|---|---|---|---|
| 1 | **Pressing Ray**: Ray | Hold to sustain the beam and sweep it with your aim. Weaker far away | Impact + Repulsion |
| 2 | **Full Lantern**: Aura Shot | Hold to gather, release to throw | Deep Impact |
| 3 | **Sleeping Spark**: Aura Mine, Lying in Wait | Cast to lob it. It sticks, arms, and bursts when someone comes near (or cast again) | Impact + Repulsion |

**Plan:** keep your distance. It out-ranges Tsumugi. Leave a mine where they'd close in.

## Conjuration

### Tally Blade
*A conjured blade that notches whatever it cuts; the debt is collected later by an orb that knows where every notch is.*

| Key | Move | How to use | What it does |
|---|---|---|---|
| 1 | **Notch**: Conjured Arm, Edged | Cast to draw the blade, then **strike** to swing it, or throw it. It lasts a while | Light Impact + Brand on every cut |
| 2 | **Collection**: Seeker Orb | Cast. The orb hunts | Light Impact |

**Plan:** a quick finisher. Cut to mark, then send the orb.

### Iron Vine
*A heavy chain that pins its catch and shuts its nodes; a crackling rampart that throws back whoever strikes at you.*

| Key | Move | How to use | What it does |
|---|---|---|---|
| 1 | **Vine**: Tether, Heavy | Aim and cast, hold to keep it latched | Binding + Node Seal: held fast, nodes forced shut |
| 2 | **Thorn Wall**: Bulwark, Electric, Riposte | Tap to arm. When you're struck, a rampart rises around you | Repulsion: throws back whoever presses into it |

**Plan:** control. A sealed body has no aura to defend with, so hit it hard while the seal lasts.

### Stone Bell
*A pillar set like a trap: it waits under the ground and rises into whoever steps over it.*

| Key | Move | How to use | What it does |
|---|---|---|---|
| 1 | **Bell Tower**: Rising Pillar, Lying in Wait | Tap to set it where you aim. It erupts under whoever comes close | Impact + Jolt, thrown upward |
| 2 | **Step Stone**: Condensed Slab | Hold to show where it goes, release to make it: a step, shelf or wall | Repulsion + Light Impact on whoever it shoves as it forms |

**Plan:** traps and terrain. Bait them over the bell, and use slabs as cover or to wall them in.

## Manipulation

Manipulation works *through* things. Most of these need a **medium**: a loose object, a mark, or a body you've just struck.

### Hollow Crown
*A shot that brands its target; then the branded body is taken over, its nodes shut while it obeys.*

| Key | Move | How to use | What it does |
|---|---|---|---|
| 1 | **Brand**: Aura Shot | Hold to gather, release to throw | Brand |
| 2 | **Crown**: Possession | Hold. **Works only on a body you've branded, or struck in the last few seconds.** While you hold, your movement keys steer their body and you stand still | Node Seal while they obey |

**Plan:** brand, then take over. Walk them into a wall, off a ledge, or out of their guard.

### Kite Warden
*A loose stone given an order to guard you and ram whatever comes close; a thread to hurl it yourself.*

Both moves need a **loose object** (a crate, stave, stone or ball) **in your crosshair within about 10 m**. With nothing loose in reach, nothing happens.

| Key | Move | How to use | What it does |
|---|---|---|---|
| 1 | **Warden**: Sentinel, Lying in Wait | Aim at a loose object and tap. It's soaked with aura, then floats at your shoulder and **rams anyone who comes close**, until its order runs out. Tap again to call it off | Impact + Repulsion on each ram |
| 2 | **Kite String**: Puppet Line | Aim at a loose object and **hold**: the thread latches and the object follows your aim. **Release** to hurl it | Impact (harder the faster it flies) + Command: the struck body **walks toward you** for a moment |

**Plan:** set the Warden first, then grab a second object and throw it. Command pulls them into your Warden's range. It's strong in the props yard or the F3 range, and weak in an empty meadow.

### Handshake
*Whoever you strike is yours for a moment: the touch is the medium.*

| Key | Move | How to use | What it does |
|---|---|---|---|
| 1 | **Handshake**: Possession, Follow-through | Tap to arm. **Land a blow**, and the body you hit is yours: hold to steer it | Drag while you steer them |

**Plan:** the cheapest hold in the game. Arm it, land a jab, and walk them where you want.

### Oathkeeper
*A summons thrown like a writ: whoever it reaches is bound not to strike you, and the knot snaps shut on whoever does.*

| Key | Move | How to use | What it does |
|---|---|---|---|
| 1 | **Summons**: Aura Shot | Hold to gather, release to throw | Covenant + Brand: for a while they must not strike you. If they do, it strikes back and holds them still |
| 2 | **Clause**: Laden Blows, Riposte | Tap to arm. The next blow you take lights your fists | Impact + Drag on your next blows |

**Plan:** punish a brawler. Whoever keeps hitting you pays for the first blow of every exchange.

## Specialization

Specialization is usable by Specialists only.

### Changeling Step
*Leave your mark on something far off; when a blow lands on you, you are already standing where it was, and the striker reels at empty air.*

| Key | Move | How to use | What it does |
|---|---|---|---|
| 1 | **Pin**: Aura Shot, Mist | Hold to gather, release to throw at something or someone far off | Brand + Light Impact |
| 2 | **Changeling**: Whole Body, Riposte | Tap to arm. When you're struck, you swap places with what you pinned | Exchange: the striker is left reeling for up to 1 s |

**Plan:** pin something, arm Changeling, and let them hit you. Every blow turns into a free opening.

### Debt Collector
*A chain that drinks the aura of what it holds and shows what it hid; when it goes wrong, the body winds back.*

| Key | Move | How to use | What it does |
|---|---|---|---|
| 1 | **Collecting Chain**: Tether | Aim and cast, hold to keep it latched | Siphon + Unveiling: drinks their aura into yours and shows anything hidden with In |
| 2 | **Ledger Rewind**: Rewind | Hold to see your recent path, release to be pulled back along it | Mending: the harm taken since then is undone |

**Plan:** wins long fights on sustain. Drain them while you hold them, and rewind when a trade goes badly.

### Sleepwalker
*A haze laid down that strips the hidden bare a few breaths after it is set and drinks the aura of whoever dozes in it, and a waking state that sees the next guard.*

| Key | Move | How to use | What it does |
|---|---|---|---|
| 1 | **Night Haze**: Expanse, Mist, Fuse | Tap to set it. It blooms by itself a few breaths later | Unveiling + Drag + Siphon inside the haze |
| 2 | **Waking Dream**: Foresight | Hold. The world slows, and every Nen user's next guard shows before they raise it | Unveiling on your own eyes |

**Plan:** the long game. Lay the haze where the fight will be, and read their guard to land clean hits.

---

## Story characters

### Tsumugi: *Raw Silk* (生糸, Transmutation)
Her aura takes on the nature of raw silk: fine, strong, and gummy until it dries.
- **Rule (Spoken Name):** a move only answers once its name is spoken in full, while she draws a filament off her hand wraps. That's her tell. Steady speaks it in 1.2 s, Adept in 0.6 s, and the slower chant makes a stronger thread.
- **Spindle Line** (Steady, Adept): a sticky silk tether that latches, reels you in and holds you (pull, bind). A Ryu guard on the forearms, or Ken, takes the gum and weakens the hold.
- **Cocoon** (Adept, Riposte): left lying under the skin. When she's struck, silk bursts out into a sticky pool that drags at whoever stands in it.
- A novice Tsumugi has no Hatsu yet.

### Oboro: *Veiled Moon* (朧月, Manipulation)
Built out of attention: something faint and bright is put where you'll look, and what matters comes from where you won't.
- **Rule:** every move must leave something to be seen. None of it is invisible to Gyo, so all of it can be read by someone who looks.
- **Paper Lantern** (Seeker, Command): a slow, pale orb drifting at you from an angle. If it touches you, your feet are walked a few steps where Oboro steers.
- **Moon in the Well** (Mine, Impact + Brand): lobbed at the ground by your feet and left lying. From the second phase it's hidden with In and only Gyo shows it. Stepping on it marks you, and the lanterns find you after that.
- **Ripple** (Expanse, Riposte, Drag): strike Oboro while it waits, and the ground around them goes thick as dusk water.
- Their tell is two fingers raised to the lips for a breath.

### Wanderers
Every wandering Nen user carries a **composed Hatsu generated from their seed** (`WandererIdentity`), with names like *Crooked Lantern* or *Iron Ledger*. It's built from the same parts as yours and fits their type, tier and temperament. The same seed is the same person with the same Hatsu, so you can read a returning wanderer's ability with Gyo and find it in the journal's Dossier.
