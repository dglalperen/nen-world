class_name WandererLog
extends RefCounted
## Who you have met in the valley: per wanderer (by seed) their name and
## look of the encounter, what Gyo showed you (their type, hints of their
## moves), and how your bouts went. The journal's Encountered page reads it;
## the spawner brings people you met back now and then. Saved to
## user://wanderers.cfg (never under autotest). `WandererLog.shared()` is the
## one the game uses; tests make their own.

signal changed

const PATH := "user://wanderers.cfg"

## seed (int) -> entry Dictionary:
##   name, full_name, kanji, archetype, pronoun, background, level,
##   type (int, -1 unknown), type_name, ability, hints (Array[String]),
##   met (times), wins, losses, draws, last (String), seen_at (unix s), order (int)
var entries := {}
var persist := false
var _order := 0

static var _shared: WandererLog


static func shared() -> WandererLog:
	if _shared == null:
		_shared = WandererLog.new()
		var autotest := false
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--autotest="):
				autotest = true
		_shared.persist = not autotest
		if _shared.persist:
			_shared.load_file()
	return _shared


func entry(seed_: int) -> Dictionary:
	return entries.get(seed_, {})


func knows(seed_: int) -> bool:
	return entries.has(seed_)


## Seeds of everyone met, most recent first.
func known_seeds() -> Array[int]:
	var out: Array[int] = []
	for s: int in entries:
		out.append(s)
	out.sort_custom(func(a: int, b: int) -> bool: return int(entries[a].get("order", 0)) > int(entries[b].get("order", 0)))
	return out


## Entries, most recent first.
func list() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for s in known_seeds():
		out.append(entries[s])
	return out


func _touch(id: WandererIdentity) -> Dictionary:
	var e: Dictionary = entries.get(id.seed, {})
	if e.is_empty():
		e = {"seed": id.seed, "type": -1, "hints": [], "met": 0, "wins": 0, "losses": 0, "draws": 0, "last": ""}
		entries[id.seed] = e
	e["name"] = id.given
	e["full_name"] = id.full_name
	e["kanji"] = id.kanji
	e["archetype"] = id.archetype_name
	e["pronoun"] = id.pronoun
	e["background"] = id.background
	e["level"] = id.level
	e["fights"] = id.fights
	e["seen_at"] = int(Time.get_unix_time_from_system())
	_order += 1
	e["order"] = _order
	return e


## Greeted (or fought) them.
func met(id: WandererIdentity) -> void:
	var e := _touch(id)
	e["met"] = int(e.met) + 1
	_save()


## Gyo showed you their type.
func read_type(id: WandererIdentity) -> void:
	var e := _touch(id)
	e["type"] = id.nen_type
	e["type_name"] = id.type_name
	_save()


## Gyo showed you a hint of one of their moves.
func read_hint(id: WandererIdentity, hint: String) -> void:
	var e := _touch(id)
	var hints: Array = e.get("hints", [])
	if not hint in hints:
		hints.append(hint)
	e["hints"] = hints
	_save()


## Saw them use their Hatsu: its name is known.
func saw_ability(id: WandererIdentity) -> void:
	var e := _touch(id)
	e["ability"] = id.design.ability_name if id.design else ""
	_save()


## A bout ended: "yielded" (you won), "stopped" (they stopped it), "time", "abandoned".
func bout(id: WandererIdentity, outcome: String) -> void:
	var e := _touch(id)
	match outcome:
		"yielded":
			e["wins"] = int(e.wins) + 1
			e["last"] = "won"
		"stopped":
			e["losses"] = int(e.losses) + 1
			e["last"] = "lost"
		"time":
			e["draws"] = int(e.draws) + 1
			e["last"] = "time"
		_:
			e["last"] = "broken off"
	_save()


func _save() -> void:
	changed.emit()
	if not persist:
		return
	var file := ConfigFile.new()
	var plain := {}
	for s: int in entries:
		plain[str(s)] = entries[s]
	file.set_value("wanderers", "entries", plain)
	file.set_value("wanderers", "order", _order)
	file.save(PATH)


func load_file() -> void:
	var file := ConfigFile.new()
	if file.load(PATH) != OK:
		return
	var plain: Dictionary = file.get_value("wanderers", "entries", {})
	for key: String in plain:
		entries[int(key)] = plain[key]
	_order = int(file.get_value("wanderers", "order", entries.size()))


## Forgets everyone (tests; a new apprenticeship keeps them: they are the valley's).
func clear() -> void:
	entries.clear()
	_order = 0
	_save()
