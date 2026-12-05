class_name ProgressUi
extends CanvasLayer
## Progression moments over the game: the unlock scroll (ProgressUnlockReveal)
## when a technique is learned or the nodes open, and growth toasts
## (ProgressToast) when a quality grows, a technique reaches a milestone or
## a move of the user's own Hatsu crosses a mastery milestone
## (NenProgress.move_milestone: a 発 slip with the move's name, its grade
## and the milestones ticked along its bar, as the journal draws them).
## Created once under the root by the player's NenController; follows the
## player's NenController and whatever NenProgress it uses.

## Proficiency milestones worth a toast, and what they are called.
const MILESTONES := [[0.25, "steady"], [0.5, "adept"], [0.75, "skilled"], [0.95, "mastered"]]
## Slip key prefix for a move's mastery. NenController's own milestone note
## uses the same key, so the two land on one slip (ProgressToast refreshes a
## slip by key) instead of stacking.
const MOVE_KEY_PREFIX := "hatsu_move_"
const MOVE_KANJI := "発"
## Longest "name + refinement" title that fits the slip beside its grade.
const MOVE_TITLE_MAX := 28

var reveal: ProgressUnlockReveal
var toast: ProgressToast
var _nen: NenController
var _progress: NenProgress
## Proficiency last seen per technique (milestones fire when crossed).
var _last_skill := {}


func _ready() -> void:
	layer = 60
	reveal = ProgressUnlockReveal.new()
	reveal.name = "UnlockReveal"
	add_child(reveal)
	toast = ProgressToast.new()
	toast.name = "Toasts"
	toast.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(toast)


func _process(_delta: float) -> void:
	if _nen == null or not is_instance_valid(_nen):
		var player := get_tree().get_first_node_in_group("player") as Player
		if player == null or player.nen == null or player.nen.progress == null:
			return
		_nen = player.nen
		_nen.progress_changed.connect(_bind)
		_nen.awakened.connect(_on_awakened)
		_bind(_nen.progress)
	var view := get_viewport().get_visible_rect().size
	# The scroll hangs right of centre, clear of the player.
	if not reveal.is_playing():
		reveal.place(Vector2(view.x * 0.64 - ProgressUnlockReveal.SCROLL_SIZE.x * 0.5, view.y * 0.5 - 300.0))


func _bind(progress: NenProgress) -> void:
	if _progress:
		_progress.technique_unlocked.disconnect(_on_unlocked)
		_progress.quality_grew.disconnect(_on_quality_grew)
		_progress.proficiency_changed.disconnect(_on_proficiency_changed)
		_progress.move_milestone.disconnect(_on_move_milestone)
	_progress = progress
	_last_skill = progress.proficiency.duplicate()
	_progress.technique_unlocked.connect(_on_unlocked)
	_progress.quality_grew.connect(_on_quality_grew)
	_progress.proficiency_changed.connect(_on_proficiency_changed)
	_progress.move_milestone.connect(_on_move_milestone)


func _on_unlocked(technique: int) -> void:
	reveal.play(technique)


func _on_awakened(path: int) -> void:
	reveal.play(ProgressUnlockReveal.AWAKENED_FORCED if path == NenProgress.Awakening.FORCED
		else ProgressUnlockReveal.AWAKENED_SLOW)


func _on_quality_grew(quality: int, value: float) -> void:
	toast.notify("q%d" % quality, NenProgress.QUALITY_KANJI[quality],
		"%s grows" % NenProgress.QUALITY_NAMES[quality], "%d" % floori(value * 100.0 + 0.0001), value)


func _on_proficiency_changed(technique: int, value: float) -> void:
	# Only crossing a milestone is worth a note.
	var before: float = _last_skill.get(technique, 0.0)
	_last_skill[technique] = value
	for milestone: Array in MILESTONES:
		if value >= milestone[0] and before < milestone[0]:
			toast.notify("t%d" % technique, NenProgress.TECHNIQUE_KANJI[technique],
				NenProgress.TECHNIQUE_NAMES[technique], milestone[1], value)
			return


func _on_move_milestone(key: String, milestone: int) -> void:
	var note := move_note(_design_moves(), key, milestone, _progress)
	if not note.is_empty():
		toast.notify(note.key, note.kanji, note.title, note.detail, note.level, note.ticks)


## The moves of the Hatsu in use: the controller's live design, else the
## one saved with the progress (the same design, before the body has it).
func _design_moves() -> Array:
	if _nen and is_instance_valid(_nen) and _nen.design:
		return _nen.design.moves
	if _progress and not _progress.hatsu_design.is_empty():
		var design := HatsuDesign.from_dict(_progress.hatsu_design)
		if design:
			return design.moves
	return []


## What the slip for `key` crossing `milestone` (index into
## HatsuParts.MASTERY_MILESTONES) says: {key, kanji, title, detail, level,
## ticks}; empty if no move in `moves` has that key. The title names the
## move and, when it fits, what grew ("Rubber Snare reels faster"); the
## detail is the grade; the bar fills to the move's mastery with every
## milestone ticked.
static func move_note(moves: Array, key: String, milestone: int, progress: NenProgress) -> Dictionary:
	if milestone < 0 or milestone >= HatsuParts.MASTERY_GRADES.size():
		return {}
	for move: Dictionary in moves:
		if NenProgress.move_key(move) != key:
			continue
		var name := HatsuParts.move_name(move)
		var line := HatsuParts.milestone_line(move, milestone)
		var title := "%s %s" % [name, line.trim_suffix(" now").trim_suffix(": mastered")]
		if title.length() > MOVE_TITLE_MAX:
			title = name
		var level: float = progress.move_mastery(move) if progress else HatsuParts.MASTERY_MILESTONES[milestone]
		return {"key": MOVE_KEY_PREFIX + key, "kanji": MOVE_KANJI, "title": title,
			"detail": HatsuParts.MASTERY_GRADES[milestone], "level": level,
			"ticks": Array(HatsuParts.MASTERY_MILESTONES)}
	return {}
