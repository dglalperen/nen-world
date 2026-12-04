class_name GuardMeter
extends Control
## The player's guard meter (GuardState.meter): a slim white bar low under
## the centre of the screen, shown only while the guard is worn, so a full
## guard leaves the screen clean. It drains as blocked blows wear it, refills
## as the guard rests, and when the guard breaks it flashes and greys out for
## the broken time. Subtle on purpose: a glance, not a health bar.

const WIDTH := 132.0
const HEIGHT := 4.0
## Fraction of the screen height of the bar's centre.
const HEIGHT_AT := 0.66

var _combat: PlayerCombat
var _alpha := 0.0
var _shown := 1.0
var _flash := 0.0


static func create(player: Player, combat: PlayerCombat) -> GuardMeter:
	var layer := CanvasLayer.new()
	layer.name = "GuardMeter"
	layer.layer = 3
	var meter := GuardMeter.new()
	meter._combat = combat
	layer.add_child(meter)
	player.add_child(layer)
	combat.guard_broken.connect(meter._on_broken)
	return meter


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _on_broken() -> void:
	_flash = 1.0


func _process(delta: float) -> void:
	if _combat == null or not is_instance_valid(_combat):
		return
	var g := _combat.guard
	var broken := _combat.guard_is_broken()
	var want := g.meter < 0.995 or broken
	_alpha = move_toward(_alpha, 1.0 if want else 0.0, delta / UiStyle.FADE_TIME)
	_shown = lerpf(_shown, g.meter, 1.0 - exp(-14.0 * delta))
	_flash = maxf(0.0, _flash - delta * 2.5)
	if _alpha > 0.0 or _flash > 0.0:
		queue_redraw()


func _draw() -> void:
	if _alpha <= 0.001 and _flash <= 0.001:
		return
	var scale_: float = Settings.hud_scale
	var w := WIDTH * scale_
	var h := HEIGHT * scale_
	var room := get_viewport().get_visible_rect().size
	var rect := Rect2(room.x * 0.5 - w * 0.5, room.y * HEIGHT_AT, w, h)
	var a := UiStyle.smooth(_alpha)
	var broken := _combat.guard_is_broken()
	draw_rect(rect.grow(1.0 * scale_), Color(0.02, 0.03, 0.05, 0.45 * a))
	var fill := Color(0.96, 0.97, 1.0, 0.85 * a)
	if broken:
		fill = Color(0.6, 0.62, 0.66, 0.55 * a)
	elif _shown < 0.3:
		fill = fill.lerp(Color(1.0, 0.78, 0.7, 0.9 * a), 0.6)
	draw_rect(Rect2(rect.position, Vector2(w * clampf(_shown, 0.0, 1.0), h)), fill)
	if _flash > 0.0:
		var glow := rect.grow(3.0 * scale_ * _flash)
		draw_rect(glow, Color(1, 1, 1, 0.5 * _flash), false, 1.5 * scale_)
	var font := get_theme_default_font()
	var size_ := int(round(UiStyle.MIN_SIZE * scale_))
	var label := "GUARD BROKEN" if broken else "GUARD"
	draw_string(font, Vector2(rect.position.x, rect.position.y - 5.0 * scale_), label, HORIZONTAL_ALIGNMENT_CENTER,
		w, size_, Color(UiStyle.COLOR_DIM, 0.8 * a))
