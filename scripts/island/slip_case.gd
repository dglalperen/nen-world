class_name SlipCase
extends RefCounted
## CONTRACT (main agent; implemented by the island-core agent). One
## visitor's slip case: IslandRules.POCKETS pockets plus up to LOOSE_MAX
## loose slips that dissolve after LOOSE_LIFE unless pocketed. Pure logic.
## IslandState owns one per visitor; the UI and the world only read it and
## go through IslandSession to change it (so copy limits stay true).
##
## The case never counts copies itself: every method that destroys a slip
## returns the ids it destroyed, so IslandState (the only caller allowed to
## change a case) frees those copies. That keeps the island's copy count in
## one place and a case usable on its own in tests.

signal changed
## A loose slip ran out (or was pushed out by a newer one).
signal dissolved(slip_id: StringName)

## Pocket index -> slip id (&"" for an empty pocket). Size POCKETS.
var pockets: Array[StringName] = []
## Loose slips: Array of {"id": StringName, "left": float}. Oldest first:
## new and unpocketed slips go to the back, so eviction takes index 0.
var loose: Array[Dictionary] = []


func _init() -> void:
	pockets.resize(IslandRules.POCKETS)
	pockets.fill(&"")


## Adds a newly taken slip as loose. Returns the id of a slip that had to
## dissolve to make room (&"" if none).
func add_loose(slip_id: StringName) -> StringName:
	var evicted: StringName = &""
	if loose.size() >= IslandRules.LOOSE_MAX:
		evicted = loose.pop_front().id
		dissolved.emit(evicted)
	loose.append({"id": slip_id, "left": IslandRules.LOOSE_LIFE})
	changed.emit()
	return evicted


## Moves loose slip `loose_index` into the first free pocket. False if full.
func pocket(loose_index: int) -> bool:
	if loose_index < 0 or loose_index >= loose.size():
		return false
	var slot := pockets.find(&"")
	if slot < 0:
		return false
	pockets[slot] = loose[loose_index].id
	loose.remove_at(loose_index)
	changed.emit()
	return true


## Takes the slip out of pocket `index` (it becomes loose again, fresh timer).
## Refused while LOOSE_MAX slips are already loose: rearranging one's own
## case must never destroy a slip (it would push the oldest loose one out).
func unpocket(index: int) -> bool:
	if index < 0 or index >= pockets.size() or pockets[index] == &"":
		return false
	if loose.size() >= IslandRules.LOOSE_MAX:
		return false
	loose.append({"id": pockets[index], "left": IslandRules.LOOSE_LIFE})
	pockets[index] = &""
	changed.emit()
	return true


## Removes one copy of `slip_id` (pocketed first unless `loose_first`).
## Returns true if one was removed. Used for spending and for being lifted.
func remove(slip_id: StringName, loose_first := false) -> bool:
	var done := _remove_loose(slip_id) if loose_first else _remove_pocketed(slip_id)
	if not done:
		done = _remove_pocketed(slip_id) if loose_first else _remove_loose(slip_id)
	if done:
		changed.emit()
	return done


func _remove_loose(slip_id: StringName) -> bool:
	for i in loose.size():
		if loose[i].id == slip_id:
			loose.remove_at(i)
			return true
	return false


func _remove_pocketed(slip_id: StringName) -> bool:
	var i := pockets.find(slip_id)
	if i < 0:
		return false
	pockets[i] = &""
	return true


## Advances loose timers; returns the ids that dissolved this step.
func tick(delta: float) -> Array[StringName]:
	var gone: Array[StringName] = []
	if loose.is_empty() or delta <= 0.0:
		return gone
	var kept: Array[Dictionary] = []
	for l in loose:
		l.left = float(l.left) - delta
		if l.left <= 0.0:
			gone.append(l.id)
		else:
			kept.append(l)
	if gone.is_empty():
		return gone
	loose = kept
	for id in gone:
		dissolved.emit(id)
	changed.emit()
	return gone


## Every loose slip dissolves (yielding). Returns their ids.
func drop_loose() -> Array[StringName]:
	var gone: Array[StringName] = []
	for l in loose:
		gone.append(l.id)
	loose.clear()
	if not gone.is_empty():
		changed.emit()
	return gone


## Everything dissolves (death). Returns all ids.
func drop_all() -> Array[StringName]:
	var gone := drop_loose()
	for i in pockets.size():
		if pockets[i] != &"":
			gone.append(pockets[i])
			pockets[i] = &""
	changed.emit()
	return gone


func count(slip_id: StringName, pocketed_only := false) -> int:
	var n := pockets.count(slip_id)
	if not pocketed_only:
		for l in loose:
			if l.id == slip_id:
				n += 1
	return n


func free_pockets() -> int:
	return pockets.count(&"")


## Every slip held, pocketed and loose, as id -> count (for glance, census).
func held(pocketed_only := false) -> Dictionary:
	var out := {}
	for id in pockets:
		if id != &"":
			out[id] = int(out.get(id, 0)) + 1
	if not pocketed_only:
		for l in loose:
			out[l.id] = int(out.get(l.id, 0)) + 1
	return out


## Every pocketed slip id, one entry per copy (for a random lift).
func pocketed_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for id in pockets:
		if id != &"":
			out.append(id)
	return out


## Register ids held in pockets, and how many are still missing. Loose slips
## don't count: the register is only won with sealed (pocketed) slips.
func register_progress() -> Dictionary:
	var have: Array[StringName] = []
	var missing: Array[StringName] = []
	for id in SlipCatalog.register():
		if pockets.has(id):
			have.append(id)
		else:
			missing.append(id)
	return {"have": have, "missing": missing}


## Plain data (Strings, floats) so ConfigFile and the network carry it as is.
func to_dict() -> Dictionary:
	var p: Array[String] = []
	for id in pockets:
		p.append(String(id))
	var l: Array = []
	for e in loose:
		l.append({"id": String(e.id), "left": float(e.left)})
	return {"pockets": p, "loose": l}


static func from_dict(data: Dictionary) -> SlipCase:
	var c := SlipCase.new()
	var p: Array = data.get("pockets", [])
	for i in mini(p.size(), c.pockets.size()):
		c.pockets[i] = StringName(str(p[i]))
	for e in data.get("loose", []):
		if c.loose.size() >= IslandRules.LOOSE_MAX:
			break
		if e is Dictionary and str(e.get("id", "")) != "":
			c.loose.append({"id": StringName(str(e.id)),
				"left": clampf(float(e.get("left", IslandRules.LOOSE_LIFE)), 0.001, IslandRules.LOOSE_LIFE)})
	return c
