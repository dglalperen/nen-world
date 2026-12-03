class_name WorldAudioLog
## A record of the world sounds played (footsteps, foley, props, ambience,
## UI), for scripted tests: they can't listen, so they read this. Off unless
## a test turns it on.

static var enabled := false
## Each entry: {t: seconds, kind, name, surface, db, pos}.
static var entries: Array[Dictionary] = []


static func add(kind: String, name: String, surface := "", db := 0.0, pos := Vector3.INF) -> void:
	if not enabled:
		return
	entries.append({"t": Time.get_ticks_msec() * 0.001, "kind": kind, "name": name, "surface": surface, "db": db, "pos": pos})


static func clear() -> void:
	entries.clear()


static func count(kind: String) -> int:
	var n := 0
	for e in entries:
		if e.kind == kind:
			n += 1
	return n
