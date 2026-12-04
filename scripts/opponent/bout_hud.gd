class_name BoutHud
extends CanvasLayer
## The bout's HUD: both health bars across the top (yours on the left, the
## partner's on the right, each with a trail that catches up after a hit), a
## brush-stroke banner for the calls (礼 bow, 始め begin, 参った yields), and
## under the partner's bar a reading of its aura that only shows while you
## look with Gyo: its mode and reserve and a small figure whose regions glow
## with where its aura sits (Ryu), even through In.

const KANJI_FONTS := ["Hiragino Mincho ProN", "Hiragino Sans", "Yu Mincho", "Noto Serif CJK JP", "MS Mincho"]
const BAR_W := 360.0
const BAR_H := 10.0
## Below the free-training control hints.
const TOP := 118.0
const INK := Color(0.94, 0.93, 0.9)
const DIM := Color(0.55, 0.53, 0.5)
const BANNER_TIME := 1.8
const R := AuraFlow.Region

var partner: SparringPartner
var _canvas: Control
var _kanji := SystemFont.new()
var _serif := SystemFont.new()
var _shown := 0.0
var _on := false
var _trail := [1.0, 1.0]
var _flash := [0.0, 0.0]
var _last := [1.0, 1.0]
var _gyo := 0.0
var _banner_kanji := ""
var _banner_text := ""
var _banner_age := 99.0


func _ready() -> void:
	layer = 6
	_kanji.font_names = PackedStringArray(KANJI_FONTS)
	_kanji.multichannel_signed_distance_field = true
	_serif.font_names = PackedStringArray(["Baskerville", "Palatino", "Georgia", "Times New Roman"])
	_canvas = Control.new()
	_canvas.name = "Canvas"
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_canvas)
	add_child(_canvas)
	visible = false


func show_bout(on: bool) -> void:
	_on = on
	if on:
		visible = true
		_trail = [1.0, 1.0]
		_last = [1.0, 1.0]


## A call across the mat: big kanji, a small line under it.
func banner(kanji: String, text: String) -> void:
	_banner_kanji = kanji
	_banner_text = text
	_banner_age = 0.0
	visible = true


func _process(delta: float) -> void:
	_shown = move_toward(_shown, 1.0 if _on else 0.0, delta * 3.0)
	_banner_age += delta
	if _shown <= 0.0 and _banner_age > BANNER_TIME:
		visible = false
		return
	var ratios := _ratios()
	for i in 2:
		if ratios[i] < _last[i] - 0.001:
			_flash[i] = 1.0
		_last[i] = ratios[i]
		_flash[i] = maxf(0.0, _flash[i] - delta * 3.0)
		# The trail waits a beat, then catches up.
		if _trail[i] > ratios[i]:
			_trail[i] = move_toward(_trail[i], ratios[i], delta * (0.35 if _flash[i] > 0.4 else 0.8))
		else:
			_trail[i] = ratios[i]
	_gyo = move_toward(_gyo, _player_gyo(), delta * 4.0)
	_canvas.queue_redraw()


func _ratios() -> Array:
	var you := 1.0
	var player := _player()
	if player and player.combat:
		you = player.combat.health / maxf(player.combat.max_health, 1.0)
	var them := 1.0
	if partner:
		them = partner.health / maxf(partner.max_health, 1.0)
	return [clampf(you, 0.0, 1.0), clampf(them, 0.0, 1.0)]


func _player() -> Player:
	return get_tree().get_first_node_in_group("player") as Player


## How much the player sees through Gyo right now (strength × clarity).
func _player_gyo() -> float:
	var player := _player()
	if player == null or player.nen == null:
		return 0.0
	var flow := player.nen.flow
	return smoothstep(0.15, 0.6, flow.gyo_strength) * player.nen.aura.stats.gyo_clarity


func _draw_canvas() -> void:
	var view := _canvas.get_viewport_rect().size
	var a := _shown * _shown * (3.0 - 2.0 * _shown)
	var font := ThemeDB.fallback_font
	if a > 0.01 and partner:
		var ratios := _ratios()
		var mid := view.x * 0.5
		_bar(Vector2(mid - 40.0 - BAR_W, TOP), ratios[0], _trail[0], _flash[0], a, false)
		_bar(Vector2(mid + 40.0, TOP), ratios[1], _trail[1], _flash[1], a, true)
		_canvas.draw_string(font, Vector2(mid - 40.0 - BAR_W, TOP - 8.0), "YOU", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(INK, a))
		var label := "%s  ·  %s" % [SparringPartner.NAME.to_upper(), OpponentTier.NAMES[partner.level].to_upper()]
		_canvas.draw_string(font, Vector2(mid + 40.0, TOP - 8.0), label, HORIZONTAL_ALIGNMENT_RIGHT, BAR_W, 14, Color(INK, a))
		_canvas.draw_string(_kanji, Vector2(mid - 14.0, TOP + 12.0), "対", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color(INK, a * 0.8))
		_reading(Vector2(mid + 40.0, TOP + 26.0), a)
	_draw_banner(view)


func _bar(at: Vector2, fill: float, trail: float, flash: float, a: float, right: bool) -> void:
	var back := Rect2(at, Vector2(BAR_W, BAR_H))
	_canvas.draw_rect(back.grow(2.0), Color(0, 0, 0, 0.45 * a))
	_canvas.draw_rect(back, Color(0.12, 0.12, 0.13, 0.7 * a))
	var trail_w := BAR_W * trail
	var fill_w := BAR_W * fill
	var tx := at.x + (BAR_W - trail_w if right else 0.0)
	var fx := at.x + (BAR_W - fill_w if right else 0.0)
	_canvas.draw_rect(Rect2(Vector2(tx, at.y), Vector2(trail_w, BAR_H)), Color(0.72, 0.42, 0.3, 0.85 * a))
	var ink := INK.lerp(Color(1.0, 0.85, 0.7), flash)
	_canvas.draw_rect(Rect2(Vector2(fx, at.y), Vector2(fill_w, BAR_H)), Color(ink, 0.95 * a))


## The partner's aura as Gyo shows it: mode, reserve, and a figure of regions.
func _reading(at: Vector2, a: float) -> void:
	var font := ThemeDB.fallback_font
	var g := _gyo * a
	if g < 0.02:
		var hint := "%s  Gyo reads its aura" % Settings.hint(&"gyo")
		_canvas.draw_string(font, at + Vector2(0, 14), hint, HORIZONTAL_ALIGNMENT_RIGHT, BAR_W, 12, Color(DIM, 0.6 * a))
		return
	var aura := partner.aura
	var flow := partner.flow
	var mode: String = AuraState.MODE_NAMES[aura.mode]
	if flow.ko_charge > 0.05:
		mode = "Ko %d%%" % roundi(flow.ko_charge * 100.0)
	var line := "%s   ·   reserve %d%%" % [mode.to_upper(), roundi(aura.reserve_ratio * 100.0)]
	if partner.profile.uses_in:
		line = "IN   ·   " + line
	_canvas.draw_string(font, at + Vector2(0, 14), line, HORIZONTAL_ALIGNMENT_RIGHT, BAR_W - 46.0, 12, Color(INK, g))
	# A small standing figure, right of the lines; each region glows with its density.
	var c := at + Vector2(BAR_W - 18.0, 36.0)
	var regions := {
		R.HEAD: [Rect2(c + Vector2(-5, -30), Vector2(10, 10))],
		R.TORSO: [Rect2(c + Vector2(-7, -18), Vector2(14, 22))],
		R.LEFT_ARM: [Rect2(c + Vector2(9, -17), Vector2(5, 20))],
		R.RIGHT_ARM: [Rect2(c + Vector2(-14, -17), Vector2(5, 20))],
		R.LEFT_LEG: [Rect2(c + Vector2(1, 6), Vector2(6, 24))],
		R.RIGHT_LEG: [Rect2(c + Vector2(-7, 6), Vector2(6, 24))],
	}
	for region: int in regions:
		var density := flow.density(region)
		var glow := clampf(density / 3.0, 0.0, 1.0)
		var color := Color(0.25, 0.27, 0.3).lerp(Color(0.92, 0.96, 1.0), glow)
		if density < DamageModel.WEAK_BELOW:
			color = Color(0.45, 0.3, 0.24)
		for rect: Rect2 in regions[region]:
			_canvas.draw_rect(rect, Color(color, g))
			if glow > 0.6:
				_canvas.draw_rect(rect.grow(2.0 + 3.0 * glow), Color(0.92, 0.96, 1.0, 0.18 * g * glow))
	var ryu := flow.ryu_region
	var note := "even Ten"
	if flow.ko_charge > 0.05:
		note = "everything in the %s" % AuraFlow.REGION_NAMES[flow.ko_region].to_lower()
	elif ryu >= 0:
		note = "Ryu: %s" % AuraFlow.REGION_NAMES[ryu].to_lower()
	_canvas.draw_string(font, at + Vector2(0, 34), note, HORIZONTAL_ALIGNMENT_RIGHT, BAR_W - 46.0, 12, Color(INK, 0.85 * g))
	if flow.gyo:
		_canvas.draw_string(font, at + Vector2(0, 52), "looking with Gyo", HORIZONTAL_ALIGNMENT_RIGHT, BAR_W - 46.0, 12, Color(DIM, g))


func _draw_banner(view: Vector2) -> void:
	if _banner_age > BANNER_TIME or _banner_kanji == "":
		return
	var t := _banner_age / BANNER_TIME
	var a := smoothstep(0.0, 0.12, t) * (1.0 - smoothstep(0.65, 1.0, t))
	var y := view.y * 0.24
	var size := 64
	var w := _kanji.get_string_size(_banner_kanji, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	_canvas.draw_string(_kanji, Vector2(view.x * 0.5 - w * 0.5 + 2.0, y + 2.0), _banner_kanji, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(0, 0, 0, 0.5 * a))
	_canvas.draw_string(_kanji, Vector2(view.x * 0.5 - w * 0.5, y), _banner_kanji, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(INK, a))
	var text := _banner_text.to_upper()
	var tw := _serif.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	_canvas.draw_string(_serif, Vector2(view.x * 0.5 - tw * 0.5, y + 30.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(DIM.lerp(INK, 0.5), a))
