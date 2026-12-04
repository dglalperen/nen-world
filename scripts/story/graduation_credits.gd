class_name GraduationCredits
extends CanvasLayer
## The card after the graduation: the screen goes dark and a few lines come
## up and go, like a film's last titles, then the valley comes back. Frees
## itself; `finished` fires as the dark lifts.
##
##   var c := GraduationCredits.roll(parent, player_name, pace)
##   await c.finished

signal finished

## [kanji, line, small line] per card.
const CARDS := [
	["明鏡止水", "The Valley of Still Water", "an apprenticeship"],
	["朧", "Oboro", "who taught the thing nobody can see"],
	["紬", "Tsumugi", "who hit you, kindly, a great many times"],
	["", "%s", "who came through the gate and stayed"],
	["", "The valley stays open.", "Train. Wander. Bow in with whoever walks through."],
]
const CARD_TIME := 3.4

var player_name := "you"
var pace := 1.0
var _t := 0.0
var _canvas: Control
var _kanji := SystemFont.new()
var _serif := SystemFont.new()
var _done := false


static func roll(parent: Node, who: String, pace_ := 1.0) -> GraduationCredits:
	var c := GraduationCredits.new()
	c.name = "GraduationCredits"
	c.player_name = who if not who.is_empty() else "you"
	c.pace = maxf(pace_, 0.05)
	parent.add_child(c)
	return c


func _ready() -> void:
	layer = 70
	_kanji.font_names = PackedStringArray(StoryUI.KANJI_FONTS)
	_kanji.multichannel_signed_distance_field = true
	_serif.font_names = PackedStringArray(["Baskerville", "Palatino", "Georgia", "Times New Roman"])
	_serif.multichannel_signed_distance_field = true
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw)
	add_child(_canvas)
	StorySounds.play(&"bell", -8.0)


func total() -> float:
	return (1.2 + CARDS.size() * CARD_TIME + 1.4) * pace


func _process(delta: float) -> void:
	_t += delta / pace
	_canvas.queue_redraw()
	if not _done and _t * pace >= total() - 1.0 * pace:
		_done = true
		finished.emit()
	if _t * pace >= total():
		queue_free()


func _draw() -> void:
	var view := _canvas.get_viewport_rect().size
	var end := 1.2 + CARDS.size() * CARD_TIME
	var dark := clampf(_t / 1.0, 0.0, 1.0) * clampf((end + 1.4 - _t) / 1.2, 0.0, 1.0)
	_canvas.draw_rect(Rect2(Vector2.ZERO, view), Color(0.02, 0.02, 0.03, 0.92 * dark))
	var i := int(floor((_t - 1.2) / CARD_TIME))
	if i < 0 or i >= CARDS.size():
		return
	var u := (_t - 1.2 - i * CARD_TIME) / CARD_TIME
	var a := smoothstep(0.0, 0.25, u) * (1.0 - smoothstep(0.75, 1.0, u))
	var card: Array = CARDS[i]
	var line := String(card[1])
	if line.contains("%s"):
		line = line % player_name
	var y := view.y * 0.45 - 12.0 * u
	if not String(card[0]).is_empty():
		_canvas.draw_string(_kanji, Vector2(0, y - 54.0), card[0], HORIZONTAL_ALIGNMENT_CENTER, view.x, 52, Color(0.95, 0.94, 0.9, 0.9 * a))
	_canvas.draw_string(_serif, Vector2(0, y + 18.0), line, HORIZONTAL_ALIGNMENT_CENTER, view.x, 34, Color(0.96, 0.95, 0.91, a))
	_canvas.draw_string(_serif, Vector2(0, y + 52.0), String(card[2]), HORIZONTAL_ALIGNMENT_CENTER, view.x, 17, Color(0.7, 0.72, 0.78, a))
