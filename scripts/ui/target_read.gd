class_name TargetRead
extends CanvasLayer
## What you know of whoever you face, drawn over them (HatsuKnowledge):
##
## - The read: over the locked-on target (PlayerCombat.lock_target), once
##   anything of their Hatsu is known, a compact two-line card: the ability's
##   name and colour mark, then the move that matters now ("Tether · binds ·
##   on press"): the one they are winding up if you know it, else the one you
##   know best. Unknown parts stay "???".
## - The tell glyph: when a sparring partner, wanderer or Oboro winds up a
##   move you know well enough (HatsuKnowledge.tell_shown) and you can see it
##   (a cast under In only through Gyo), a small diamond in the move's colour
##   fills above their head with its counter ("step off the line"). An
##   unknown move gets nothing: it lands at full surprise.
## - Other players (multiplayer): their casts and contacts on you teach the
##   same record kind ("peer:<name>"), kept for the session only.
## - Oboro's one-off remark the first time an opponent answers a move of
##   yours it has seen (mentor_remark_once), never again (Book flag).
##
## One instance under the root (ensure()), made by the first sparring partner.
## Everything fades (UiStyle.FADE_TIME); text at or above UiStyle.MIN_SIZE.

const CARD_W := 260.0
const HEAD := 2.3
const GLYPH := 15.0
const REMARK_TIME := 7.5
const REMARK_FLAG := "read_remark"
const GROUPS: Array[StringName] = [&"sparring_partner", &"wanderer", &"mentor_fighter"]

static var _instance: TargetRead

var book: HatsuKnowledge.Book
var _canvas: Control
var _font: Font
var _kanji: SystemFont
var _read_a := 0.0
var _read_target: Node3D
var _remark := ""
var _remark_t := 99.0
var _glyph_a := {}
## Remote players watched: technique instance id -> [player, technique].
var _peers := {}


## The one TargetRead (made under the root on first call).
static func ensure(tree: SceneTree) -> TargetRead:
	if _instance and is_instance_valid(_instance):
		return _instance
	if tree == null or tree.root == null:
		return null
	_instance = TargetRead.new()
	_instance.name = "TargetRead"
	tree.root.call_deferred(&"add_child", _instance)
	return _instance


## Oboro's word on being read, the first time only (persisted in the book).
static func mentor_remark_once(text: String) -> void:
	if _instance == null or not is_instance_valid(_instance):
		return
	var b := _instance.book if _instance.book else HatsuKnowledge.Book.shared()
	if b.flag(REMARK_FLAG):
		return
	b.set_flag(REMARK_FLAG)
	_instance._remark = text
	_instance._remark_t = 0.0


func _ready() -> void:
	layer = 7
	process_mode = Node.PROCESS_MODE_PAUSABLE
	if book == null:
		book = HatsuKnowledge.Book.shared()
	_kanji = UiStyle.kanji_font()
	_canvas = Control.new()
	_canvas.name = "Canvas"
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw)
	add_child(_canvas)
	_font = _canvas.get_theme_default_font()


func _exit_tree() -> void:
	if _instance == self:
		_instance = null


func _process(delta: float) -> void:
	_remark_t += delta
	var player := _local_player()
	_watch_peers(player, delta)
	var target: Node3D = null
	if player and player.combat:
		target = player.combat.lock_target()
	var rec := record_of(target)
	var want := 1.0 if rec != null and rec.known_any() else 0.0
	if target != _read_target and want > 0.0 and _read_a > 0.05:
		want = 0.0 # Fade out before switching to someone else.
	elif want > 0.0:
		_read_target = target
	_read_a = move_toward(_read_a, want, delta / UiStyle.FADE_TIME)
	for node: Node in _fighters():
		var u := float(node.call(&"hatsu_tell_progress")) if node.has_method(&"hatsu_tell_progress") else -1.0
		var show := u >= 0.0 and _tell_known(node)
		var id := node.get_instance_id()
		_glyph_a[id] = move_toward(float(_glyph_a.get(id, 0.0)), 1.0 if show else 0.0, delta / (UiStyle.FADE_TIME * 0.6))
	_canvas.queue_redraw()


func _local_player() -> Player:
	for node in get_tree().get_nodes_in_group(&"player"):
		if node is Player and not (node as Player).remote:
			return node
	return null


func _fighters() -> Array[Node]:
	var out: Array[Node] = []
	for group: StringName in GROUPS:
		for node in get_tree().get_nodes_in_group(group):
			if not node in out:
				out.append(node)
	return out


## What you know of `node` (null: nobody you have a record of).
func record_of(node: Node) -> HatsuKnowledge:
	if node == null or not is_instance_valid(node):
		return null
	if node.has_method(&"knowledge_id"):
		return book.find(HatsuKnowledge.Book.YOU, String(node.call(&"knowledge_id")))
	if node is Player and (node as Player).remote:
		return book.find(HatsuKnowledge.Book.YOU, _peer_id(node))
	return null


static func _peer_id(p: Node) -> String:
	var net := p.get_node_or_null(^"Net")
	var label: String = String(net.get(&"display_name")) if net and net.get(&"display_name") != null else String(p.name)
	return "peer:%s" % label


## A partner's tell you would recognise, and can see.
func _tell_known(node: Node) -> bool:
	var rec := record_of(node)
	if rec == null or not node.has_method(&"telling_move"):
		return false
	var move: Dictionary = node.call(&"telling_move")
	if move.is_empty() or not rec.tell_shown(move):
		return false
	var hatsu: Variant = node.get(&"hatsu")
	if hatsu is OpponentHatsu and (hatsu as OpponentHatsu).shown_through_cloak() < HatsuKnowledge.HIDDEN_BELOW:
		return false
	return true


## The move worth showing in the read: the one wound up now if known, else the best read.
static func move_to_show(rec: HatsuKnowledge, telling: Dictionary) -> Dictionary:
	if not telling.is_empty() and rec.read(telling) > 0.0:
		return telling
	var best := ""
	var top := 0.0
	for key in rec.move_keys():
		var r := rec.read(key)
		if r > top:
			top = r
			best = key
	return rec.move_of(best) if best != "" else {}


# --- Drawing --------------------------------------------------------------------------

func _draw() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera:
		if _read_a > 0.01 and is_instance_valid(_read_target):
			_draw_read(camera, _read_target, UiStyle.smooth(_read_a))
		for node: Node in _fighters():
			var a := float(_glyph_a.get(node.get_instance_id(), 0.0))
			if a > 0.01 and node is Node3D:
				_draw_glyph(camera, node as Node3D, UiStyle.smooth(a))
	_draw_remark()


func _screen_point(camera: Camera3D, node: Node3D, lift: float) -> Vector2:
	var at := node.global_position + Vector3.UP * lift
	if camera.is_position_behind(at):
		return Vector2.INF
	return camera.unproject_position(at)


func _draw_read(camera: Camera3D, target: Node3D, a: float) -> void:
	var rec := record_of(target)
	if rec == null:
		return
	var p := _screen_point(camera, target, HEAD + 0.25)
	if p == Vector2.INF:
		return
	var telling: Dictionary = target.call(&"telling_move") if target.has_method(&"telling_move") else {}
	var move := move_to_show(rec, telling)
	var title := rec.ability if rec.ability != "" else "Hatsu"
	if rec.overall() < 0.15 and rec.ability != "":
		title = "???"
	var line := rec.summary(move) if not move.is_empty() else ""
	var name_line := ("%s  —  %s" % [title, HatsuParts.move_name(move)]) if not move.is_empty() else title
	var w := CARD_W
	var rect := Rect2(p + Vector2(-w * 0.5, -54.0), Vector2(w, 44.0))
	var view := _canvas.get_viewport_rect().size
	rect.position.x = clampf(rect.position.x, 8.0, view.x - w - 8.0)
	rect.position.y = clampf(rect.position.y, 8.0, view.y - 60.0)
	_canvas.draw_style_box(UiStyle.panel(Color(UiStyle.COLOR_PANEL, UiStyle.COLOR_PANEL.a * a), 6,
		Color(UiStyle.COLOR_BORDER, UiStyle.COLOR_BORDER.a * a)), rect)
	var tint := rec.color if rec.color.a > 0.0 else UiStyle.COLOR_AURA
	_canvas.draw_rect(Rect2(rect.position + Vector2(7, 9), Vector2(3, 26)), Color(tint, 0.85 * a))
	_canvas.draw_string(_font, rect.position + Vector2(16, 18), UiStyle.fit(_font, name_line, UiStyle.SIZE_SMALL, w - 24.0),
		HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_SMALL, Color(UiStyle.COLOR_TEXT, a))
	if line != "":
		_canvas.draw_string(_font, rect.position + Vector2(16, 35), UiStyle.fit(_font, line, UiStyle.SIZE_LABEL, w - 24.0),
			HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_LABEL, Color(UiStyle.COLOR_DIM, a))


## A diamond filling with the tell, in the move's colour, and its counter under it.
func _draw_glyph(camera: Camera3D, node: Node3D, a: float) -> void:
	var p := _screen_point(camera, node, HEAD + 0.05)
	if p == Vector2.INF:
		return
	var u := clampf(float(node.call(&"hatsu_tell_progress")), 0.0, 1.0)
	var move: Dictionary = node.call(&"telling_move")
	var tint := HatsuTint.of(move) if not move.is_empty() else UiStyle.COLOR_AURA
	var s := GLYPH
	var diamond := PackedVector2Array([p + Vector2(0, -s), p + Vector2(s, 0), p + Vector2(0, s), p + Vector2(-s, 0), p + Vector2(0, -s)])
	var fill := s * u
	if fill > 1.0:
		_canvas.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -fill), p + Vector2(fill, 0), p + Vector2(0, fill), p + Vector2(-fill, 0)]),
			Color(tint, 0.35 * a))
	_canvas.draw_polyline(diamond, Color(0, 0, 0, 0.45 * a), 4.0, true)
	_canvas.draw_polyline(diamond, Color(tint, 0.95 * a), 2.0, true)
	_canvas.draw_string(_font, p + Vector2(-6, 5), "!", HORIZONTAL_ALIGNMENT_CENTER, 12, UiStyle.SIZE_BODY, Color(UiStyle.COLOR_TEXT, a))
	var rec := record_of(node)
	var hint := rec.counter_hint(move) if rec else ""
	if hint != "":
		var hw := _font.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_LABEL).x
		_canvas.draw_string(_font, p + Vector2(-hw * 0.5 + 1, s + 17), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_LABEL, Color(0, 0, 0, 0.6 * a))
		_canvas.draw_string(_font, p + Vector2(-hw * 0.5, s + 16), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_LABEL, Color(UiStyle.COLOR_TEXT, a))


func _draw_remark() -> void:
	if _remark == "" or _remark_t > REMARK_TIME:
		return
	var a := UiStyle.smooth(minf(_remark_t / (UiStyle.FADE_TIME * 2.0), (REMARK_TIME - _remark_t) / (UiStyle.FADE_TIME * 2.0)))
	if a < 0.01:
		return
	var view := _canvas.get_viewport_rect().size
	var width := minf(560.0, view.x - 40.0)
	var lines := UiStyle.wrap(_font, _remark, UiStyle.SIZE_BODY, width - 90.0, 3)
	var h := 20.0 + 19.0 * lines.size()
	var rect := Rect2(Vector2((view.x - width) * 0.5, view.y * 0.7), Vector2(width, h))
	_canvas.draw_style_box(UiStyle.panel(Color(UiStyle.COLOR_PANEL, UiStyle.COLOR_PANEL.a * a), 8,
		Color(UiStyle.COLOR_BORDER, UiStyle.COLOR_BORDER.a * a)), rect)
	_canvas.draw_string(_font, rect.position + Vector2(14, 24), "OBORO", HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_LABEL, Color(UiStyle.COLOR_DIM, a))
	for i in lines.size():
		_canvas.draw_string(_font, rect.position + Vector2(80, 24 + 19 * i), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_BODY,
			Color(UiStyle.COLOR_TEXT, a))


# --- Other players ----------------------------------------------------------------------

## Watches every other player's Hatsu: their casts in view and their contacts
## on you teach your record of them (In and your Gyo as for anyone).
func _watch_peers(me: Player, delta: float) -> void:
	if me == null:
		return
	for node in get_tree().get_nodes_in_group(&"player"):
		var p := node as Player
		if p == null or not p.remote or p.nen == null:
			continue
		var tech: Object = p.nen.hatsu
		if tech == null or not tech.has_signal(&"move_fired"):
			continue
		var key := tech.get_instance_id()
		if not _peers.has(key):
			_peers[key] = [p, tech]
			tech.connect(&"move_fired", _on_peer_fired.bind(p, tech))
			tech.connect(&"contact_made", _on_peer_contact.bind(p, tech))
		# Gyo on their carriers while they are out.
		var reading := _reading(me, p)
		if reading < 0.05 or not tech.has_method(&"moves"):
			continue
		var list: Array = tech.call(&"moves")
		for i in list.size():
			var c: Variant = tech.call(&"carrier_of_move", i) if tech.has_method(&"carrier_of_move") else null
			if c is HatsuCarrier and (c as HatsuCarrier).is_active():
				_peer_record(p, tech).gyo_read(list[i], delta, reading, _peer_vis(tech, reading))
	for key: int in _peers.keys():
		if not is_instance_valid(_peers[key][1]) or not is_instance_valid(_peers[key][0]):
			_peers.erase(key)


static func _reading(me: Player, other: Node3D) -> float:
	var flow := me.nen.flow
	return GyoReading.at(flow.gyo_strength, me.nen.aura.stats.gyo_clarity, me.global_position.distance_to(other.global_position))


static func _peer_vis(tech: Object, reading: float) -> float:
	var hidden := float(tech.get(&"concealment")) if "concealment" in tech else 0.0
	return InVeil.visibility(hidden, reading)


func _peer_record(p: Player, tech: Object) -> HatsuKnowledge:
	var rec := book.of(HatsuKnowledge.Book.YOU, _peer_id(p))
	if rec.kind == &"":
		var design: HatsuDesign = p.nen.design
		rec.describe(_peer_id(p).trim_prefix("peer:"), "客", &"peer", design, HatsuTint.of(tech))
	return rec


func _on_peer_fired(index: int, p: Player, tech: Object) -> void:
	var me := _local_player()
	if me == null or not is_instance_valid(p) or me.global_position.distance_to(p.global_position) > 40.0:
		return
	var list: Array = tech.call(&"moves")
	if index >= 0 and index < list.size():
		_peer_record(p, tech).observe(list[index], HatsuKnowledge.Seen.USED, _peer_vis(tech, _reading(me, p)))


func _on_peer_contact(contact: HatsuContact, index: int, p: Player, tech: Object) -> void:
	var me := _local_player()
	if me == null or contact == null or contact.target != me or not contact.first:
		return
	var list: Array = tech.call(&"moves")
	if index >= 0 and index < list.size():
		_peer_record(p, tech).observe(list[index], HatsuKnowledge.Seen.HIT, _peer_vis(tech, _reading(me, p)))
