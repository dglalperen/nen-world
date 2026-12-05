# Multiplayer

Playing together in the same valley over a LAN or the internet, on Godot's high-level multiplayer over **ENet**. It's a co-op and sparring sandbox, not a competitive game: little is validated beyond the protocol version and the bounds of lag compensation.

**Free training only.** The apprenticeship is single-player. Starting one ends the session, and the entry points refuse to open while you're in story mode.

| Class | File | Role |
|---|---|---|
| `Net` (autoload) | `scripts/net/net.gd` | Session, handshake, roster, events, snapshot routing |
| `NetDiscovery` | `net_discovery.gd` | Finds games on the LAN |
| `NetSnapshot`, `SnapshotBuffer` | `net_snapshot.gd`, `snapshot_buffer.gd` | A player's state, packed as keys and deltas, played back slightly in the past |
| `RemotePlayer` | `remote_player.gd` | Drives another player's avatar: a real `Player` in puppet mode |
| `NetPvp`, `NetHit`, `NetHurtbox`, `NetYield` | | Blows between players |
| `NetHatsu`, `NetEffect` | | Hatsu between players |
| `NetWorld`, `NetWorldState`, `NetPartners` | | The host's shared world |
| `NetPanel`, `NetHud`, `NetEmote` | | UI: host and join, toasts, chat, emotes (bows) |
| `NetSimPeer` | `net_sim_peer.gd` | Wraps the ENet peer. Optional simulated lag and loss |

Tests: `tests/test_net.gd`, `test_net_sync.gd`, `test_net_session.gd`, and the two-process suites (see [development.md](development.md)).

## Sessions

- **Hosting:** one player hosts on a port (default **24680**) with a player cap (default **4**). The others join from the LAN list or by address.
- **Handshake:** runs in `SceneMultiplayer`'s authentication step, before any RPC. The client sends `{game, protocol, name, token}`. The host answers `{ok}` or `{refuse: reason}`: full, other version, or removed. A version mismatch always gets a clear message on both sides.
- **Protocol version:** `Net.PROTOCOL` (currently **5**). Bump it whenever a packet format changes.
- **Reconnects:** a client that loses its connection reconnects on its own for **20 s** with its token, and gets its name back. Goodbyes (`_bye` from the host, `_leaving` from a client) tell a clean leave apart from a lost connection.
- **The host can** remove a player and set the rules (`pvp`, sparring between players, on by default).
- **Name and address:** your name and the last address are kept in `user://net.cfg`.

## Players: snapshots and events

- **Ownership:** every player keeps full control of their own body.
- **Snapshots (30 Hz):**
  - They carry position, velocity, pose state, aura mode and intensity, regional densities, the Ryu bias, Ko and so on (`NetSnapshot.FORMAT`).
  - They travel as **raw packets**: reliable keys (channel 4) and unreliable deltas (channel 1).
  - The host forwards each player's snapshots to the others at a rate set by distance: every frame within 25 m, every 2nd within 60 m, every 3rd beyond that (`RATE_TIERS`). Fighting raises the rate.
- **Events:** reliable and time-stamped, e.g. a Ren burst, a strike, a Ko release, Ken giving out, a Hatsu use, emotes, training spots.
- **Playback:** each remote player is a puppet (`RemotePlayer`) played back a little in the past from a `SnapshotBuffer`, so motion is smooth.

**RPC channels:**

| Channel | Use |
|---|---|
| 1 | Unreliable world state |
| 2 | Reliable |
| 3 | Steering |
| 4 | Snapshot keys |
| 5 | Time sync |

## Sparring between players (`NetPvp`)

1. **The attacker's machine finds the hit:** its sweep, shot or thrown object reaches a puppet's `NetHurtbox`.
2. **The defender's machine resolves it** (`_hit`) against that player's real aura, guard, Ryu, Ken and shields, through `PlayerCombat.receive_strike`. The hit is rewound to what the attacker saw, within **600 ms**. **Defence is always decided by the defender:** the parry window, guard wear and break, and grab escapes.
3. **The defender tells everyone the result** (`_hit_result`), for damage numbers and sparks.
4. **The attacker** feels the hit at once (hit-stop, shake, spark), predicted from the puppet's copied aura.

At zero health a player **yields** (`NetYield`): they kneel, bow, and get up with some health back. Nothing lands on a yielding player. Ren flares reach other players through `PlayerCombat.remote_flare_hook`.

## Hatsu between players (`NetHatsu`)

- **Designs** travel in the player's profile (`HatsuDesign.to_dict()`, including its colour). A puppet re-applies the design when its `design_key` changes.
- **Uses** are replayed on the puppet: press, release, go and feint, with the move index. Everyone sees the carrier and the tell. A cast under In is cloaked on other screens by the snapshot's In strength, and only Gyo reveals it.
- **Contacts:**
  - The caster decides what a contact reached.
  - The machine that owns the target applies the effect (`NetEffect`, `_effect`).
  - Compel steering streams on its own channel (`_compel`).
- **Lasting effects** are mirrored for everyone (`_fx`).
- **Knowledge of other players** (what you've seen of their Hatsu) is recorded per session as `peer:<name>` and never saved.

## The shared world (`NetWorld`)

The host owns the world, and clients show it:
- **Training dummies, loose props, the wanderers and Tsumugi** are the host's. Clients get a 10 Hz world state (`_world`, `_wanderers`, `_partners`) and send pushes and hits back to the host.
- **The time of day and the weather** follow the host's (`_env`).
- **Graduates** show Oboro's cord on their profile.

## Testing a bad link

The net panel's debug toggle (`Net.set_simulation(true)`) adds **100 ms** latency and **5 %** loss to this machine's incoming traffic.

**Offline costs nothing:** `Net` does no processing until a session starts.
