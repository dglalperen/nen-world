class_name ProgressUi
extends CanvasLayer
## Progression moments over the game: the unlock scroll (ProgressUnlockReveal)
## when a technique is learned or the nodes open, and growth toasts
## (ProgressToast) when a quality grows or a technique reaches a milestone.
## Created once under the root by the player's NenController; follows the
## player's NenController and whatever NenProgress it uses.

## Proficiency milestones worth a toast, and what they are called.
const MILESTONES := [[0.25, "steady"], [0.5, "adept"], [0.75, "skilled"], [0.95, "mastered"]]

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
	_progress = progress
	_last_skill = progress.proficiency.duplicate()
	_progress.technique_unlocked.connect(_on_unlocked)
	_progress.quality_grew.connect(_on_quality_grew)
	_progress.proficiency_changed.connect(_on_proficiency_changed)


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
