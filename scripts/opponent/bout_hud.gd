class_name BoutHud
extends CanvasLayer
## The bout's HUD: both health bars across the top (yours on the left, the
## partner's on the right, each with a trail that catches up after a hit), a
## brush-stroke banner for the calls (礼 bow, 始め begin, 参った yields), and
## under the partner's bar a reading of its aura that only shows while you
## look with Gyo: its mode and reserve and a small figure whose regions glow
## with where its aura sits (Ryu), even through In, and its Hatsu.
## With a round clock (SparringPartner.round_seconds) the time left shows
## under 対. After a bout, a card: how it ended, how long it took, what she
## noticed about your fighting, and her tier-up (and any Hatsu move it brings).

const KANJI_FONTS := ["Hiragino Mincho ProN", "Hiragino Sans", "Yu Mincho", "Noto Serif CJK JP", "MS Mincho"]
const BAR_W := 360.0
const BAR_H := 10.0
## Below the control hints (one compact row at the top-left).
const TOP := 84.0
const INK := Color(0.94, 0.93, 0.9)
const DIM := Color(0.55, 0.53, 0.5)
const BANNER_TIME := 1.8
## Seconds the post-bout card stays up.
const CARD_TIME := 11.0
const CARD_W := 600.0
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
var _card := {}
var _card_age := 99.0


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


## The post-bout card (SparringPartner.make_card + tier-up keys).
func show_card(card: Dictionary) -> void:
	_card = card
	_card_age = -0.9 # After the bow-out has had a moment.
	visible = true


func hide_card() -> void:
	_card_age = 99.0


var card_showing: bool:
	get: return not _card.is_empty() and _card_age < CARD_TIME


func _process(delta: float) -> void:
	_shown = move_toward(_shown, 1.0 if _on else 0.0, delta * 3.0)
	_banner_age += delta
	_card_age += delta
	if _shown <= 0.0 and _banner_age > BANNER_TIME and not card_showing:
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


## The bars' line: TOP, or under Fudajima's register strip (top centre,
## taller with loose slips), which the bars used to run through.
func _top() -> float:
	var island_hud := get_tree().get_first_node_in_group(&"island_hud") if is_inside_tree() else null
	if island_hud and island_hud.has_method(&"strip_rect"):
		var strip: Rect2 = island_hud.call(&"strip_rect")
		if strip.size.y > 0.0:
			return maxf(TOP, strip.end.y + 26.0)
	return TOP


func _draw_canvas() -> void:
	var view := _canvas.get_viewport_rect().size
	var a := _shown * _shown * (3.0 - 2.0 * _shown)
	var font := ThemeDB.fallback_font
	var top := _top()
	if a > 0.01 and partner:
		var ratios := _ratios()
		var mid := view.x * 0.5
		_bar(Vector2(mid - 40.0 - BAR_W, top), ratios[0], _trail[0], _flash[0], a, false)
		_bar(Vector2(mid + 40.0, top), ratios[1], _trail[1], _flash[1], a, true)
		_canvas.draw_string(font, Vector2(mid - 40.0 - BAR_W, top - 8.0), "YOU", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(INK, a))
		var label := "%s  ·  %s" % [partner.display_name.to_upper(), OpponentTier.NAMES[partner.level].to_upper()]
		_canvas.draw_string(font, Vector2(mid + 40.0, top - 8.0), label, HORIZONTAL_ALIGNMENT_RIGHT, BAR_W, 14, Color(INK, a))
		_canvas.draw_string(_kanji, Vector2(mid - 14.0, top + 12.0), "対", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color(INK, a * 0.8))
		if partner.round_seconds > 0.0:
			var left := maxf(partner.round_left, 0.0)
			var clock := "%d:%02d" % [floori(left / 60.0), floori(fmod(left, 60.0))]
			var low := left < 10.0
			_canvas.draw_string(_serif, Vector2(mid - 40.0, top + 36.0), clock, HORIZONTAL_ALIGNMENT_CENTER, 80.0, 16,
				Color(Color(1.0, 0.78, 0.6) if low else INK, a * 0.85))
		_reading(Vector2(mid + 40.0, top + 26.0), a)
	_draw_banner(view)
	_draw_card(view)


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
	var line_y := 52.0
	if flow.gyo:
		_canvas.draw_string(font, at + Vector2(0, line_y), "looking with Gyo", HORIZONTAL_ALIGNMENT_RIGHT, BAR_W - 46.0, 12, Color(DIM, g))
		line_y += 18.0
	var hatsu := partner.hatsu
	if hatsu and hatsu.has_moves():
		var state := "Hatsu: %s" % hatsu.ability_name()
		if hatsu.is_armed(OpponentHatsu.COCOON):
			state += "  ·  %s lies in wait" % hatsu.move_name(OpponentHatsu.COCOON)
		elif hatsu.line_latched():
			state += "  ·  the line holds"
		_canvas.draw_string(font, at + Vector2(0, line_y), state, HORIZONTAL_ALIGNMENT_RIGHT, BAR_W - 46.0, 12, Color(INK, 0.8 * g))


func _draw_banner(view: Vector2) -> void:
	if _banner_age > BANNER_TIME or _banner_kanji == "":
		return
	var t := _banner_age / BANNER_TIME
	var a := smoothstep(0.0, 0.12, t) * (1.0 - smoothstep(0.65, 1.0, t))
	# Under the bars and a combat tip's plate when the island strip pushes
	# them down (the 死 / 襲 calls landed on the plate).
	var y := maxf(view.y * 0.24, _top() + 190.0) if _top() > TOP else view.y * 0.24
	var size := 64
	var w := _kanji.get_string_size(_banner_kanji, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	_canvas.draw_string(_kanji, Vector2(view.x * 0.5 - w * 0.5 + 2.0, y + 2.0), _banner_kanji, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(0, 0, 0, 0.5 * a))
	_canvas.draw_string(_kanji, Vector2(view.x * 0.5 - w * 0.5, y), _banner_kanji, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(INK, a))
	var text := _banner_text.to_upper()
	var tw := _serif.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	_canvas.draw_string(_serif, Vector2(view.x * 0.5 - tw * 0.5, y + 30.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(DIM.lerp(INK, 0.5), a))


## The post-bout card, low in the middle: a big kanji for how it ended and
## the line under it, the time, what she noticed (her words), and her
## tier-up with the Hatsu move it brings.
func _draw_card(view: Vector2) -> void:
	if not card_showing or _card_age < 0.0:
		return
	var a := smoothstep(0.0, 0.35, _card_age) * (1.0 - smoothstep(CARD_TIME - 0.8, CARD_TIME, _card_age))
	if a <= 0.01:
		return
	var font := ThemeDB.fallback_font
	var notes: Array = _card.get("notes", [])
	var tier: Array = _card.get("tier", [])
	var unlocked: Array = _card.get("unlocked", [])
	var height := 112.0 + 40.0 * notes.size() + (58.0 if not tier.is_empty() else 0.0) \
		+ (36.0 if not unlocked.is_empty() and int(tier[0]) == OpponentTier.Level.NOVICE else 0.0)
	# Above the HUD's bottom panels.
	var top := view.y - height - 250.0 + 10.0 * (1.0 - smoothstep(0.0, 0.35, _card_age))
	var left := view.x * 0.5 - CARD_W * 0.5
	var rect := Rect2(left, top, CARD_W, height)
	# Washi-dark paper with a thin ink frame.
	_canvas.draw_rect(rect.grow(3.0), Color(0, 0, 0, 0.35 * a))
	_canvas.draw_rect(rect, Color(0.07, 0.07, 0.075, 0.86 * a))
	_canvas.draw_rect(rect.grow(-6.0), Color(INK, 0.12 * a), false, 1.0)
	var kanji: String = _card.get("kanji", "")
	_canvas.draw_string(_kanji, Vector2(left + 22.0, top + 66.0), kanji, HORIZONTAL_ALIGNMENT_LEFT, -1, 54, Color(INK, 0.92 * a))
	var title: String = _card.get("title", "")
	_canvas.draw_string(_serif, Vector2(left + 96.0, top + 40.0), title.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, CARD_W - 120.0, 19, Color(INK, a))
	var secs := float(_card.get("time", 0.0))
	var sub := "%s  ·  %s  ·  %d:%02d" % [String(_card.get("name", SparringPartner.NAME)), OpponentTier.NAMES[int(_card.get("level", 0))],
		floori(secs / 60.0), floori(fmod(secs, 60.0))]
	var ability: String = _card.get("ability", "")
	if ability != "":
		sub += "  ·  Hatsu: " + ability
		_canvas.draw_string(_kanji, Vector2(left + CARD_W - 74.0, top + 44.0), String(_card.get("ability_kanji", OpponentHatsu.KANJI)), HORIZONTAL_ALIGNMENT_LEFT, -1, 26,
			Color(INK, 0.35 * a))
	_canvas.draw_string(font, Vector2(left + 96.0, top + 62.0), sub, HORIZONTAL_ALIGNMENT_LEFT, CARD_W - 120.0, 13, Color(DIM, a))
	var y := top + 96.0
	_canvas.draw_string(font, Vector2(left + 24.0, y), "WHAT %s NOTICED" % String(_card.get("pronoun", "she")).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(DIM, 0.9 * a))
	y += 8.0
	for i in notes.size():
		var appear := smoothstep(0.25 + 0.25 * i, 0.55 + 0.25 * i, _card_age)
		_canvas.draw_string(_serif, Vector2(left + 24.0, y + 24.0), "—", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(INK, 0.6 * a * appear))
		_canvas.draw_multiline_string(_serif, Vector2(left + 46.0, y + 24.0), "“%s”" % notes[i], HORIZONTAL_ALIGNMENT_LEFT,
			CARD_W - 70.0, 15, 2, Color(INK, 0.95 * a * appear))
		y += 40.0
	if not tier.is_empty():
		y += 6.0
		_canvas.draw_line(Vector2(left + 24.0, y), Vector2(left + CARD_W - 24.0, y), Color(INK, 0.15 * a), 1.0)
		var up := "%s trained up:  %s  →  %s" % [String(_card.get("name", SparringPartner.NAME)), OpponentTier.NAMES[int(tier[0])], OpponentTier.NAMES[int(tier[1])]]
		_canvas.draw_string(_serif, Vector2(left + 24.0, y + 26.0), up, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1.0, 0.9, 0.78, a))
		if not unlocked.is_empty():
			var learnt := "Her Hatsu, %s, now has: %s" % [OpponentHatsu.ABILITY, ", ".join(unlocked)]
			_canvas.draw_string(font, Vector2(left + 24.0, y + 48.0), learnt, HORIZONTAL_ALIGNMENT_LEFT, CARD_W - 48.0, 13, Color(INK, 0.85 * a))
			if int(tier[0]) == OpponentTier.Level.NOVICE:
				_canvas.draw_multiline_string(font, Vector2(left + 24.0, y + 70.0), OpponentHatsu.REASON, HORIZONTAL_ALIGNMENT_LEFT,
					CARD_W - 48.0, 12, 2, Color(DIM, a))
