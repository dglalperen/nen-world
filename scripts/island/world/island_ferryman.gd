class_name IslandFerryman
extends Node3D
## The ferryman who works the crossing between the valley and Fudajima: an
## original character on the player's X Bot rig (CharacterDresser: slate
## hakama, a rope belt, sandals, ash-grey hair under a wide straw hat),
## standing at ease (the rig's idle clip), turning to face a visitor and
## nodding when spoken to.
##
## He is how both piers are used. Walk up: "[E]  <prompt>" floats over him
## in the game's interact-prompt style (as Tsumugi's "bow in" does). Press
## interact: `interacted` fires (the pier decides what happens). He speaks
## in lines over his head that fade in and out, held long enough to read.
## Nothing here scales with quality: the Low path is the same man.

signal interacted

const MODEL := preload("res://assets/characters/xbot/xbot.glb")
const REACH := 2.6
const VOICE_Y := 2.25

## What the prompt offers ("" = no prompt, nothing to do).
var prompt := ""
## While false the prompt hides (story running, online, a fade under way).
var available := true
var model: Node3D
var _anim: AnimationPlayer
var _prompt_label: Label3D
var _voice: Label3D
var _voice_age := 99.0
var _voice_hold := 0.0
var _skeleton: Skeleton3D
var _look := 0.0


func _ready() -> void:
	add_to_group(&"island_ferryman")
	model = MODEL.instantiate()
	model.name = "Model"
	add_child(model)
	_skeleton = CharacterDresser.find_skeleton(model)
	CharacterDresser.dress(model, look())
	_hat()
	_anim = model.find_children("*", "AnimationPlayer", true, false)[0]
	if _anim.has_animation("idle"):
		_anim.get_animation("idle").loop_mode = Animation.LOOP_LINEAR
		_anim.play("idle")
		_anim.seek(randf() * 2.0)
	_prompt_label = _label(34, 0.0025)
	_prompt_label.position.y = 2.1
	_voice = _label(30, 0.0021)
	_voice.position.y = VOICE_Y
	_voice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_voice.width = 900.0
	var body := StaticBody3D.new()
	body.name = "Body"
	var shape := CylinderShape3D.new()
	shape.radius = 0.32
	shape.height = 1.8
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position.y = 0.9
	body.add_child(col)
	add_child(body)


## His look: original, weathered, quiet colours.
static func look() -> Appearance:
	var a := Appearance.new()
	a.name = "Ferryman"
	a.height = 0.42
	a.build = 0.55
	a.shoulders = 0.6
	a.skin = 3
	a.head = 3
	a.face = 2
	a.hair = 2
	a.hair_color = 5
	a.outfit = 4
	a.belt = 3
	a.wraps = 0
	a.footwear = 2
	a.primary = 7
	a.secondary = 2
	a.accent = 12
	return a


func _hat() -> void:
	if _skeleton == null:
		return
	var head := BoneAttachment3D.new()
	head.bone_name = "mixamorig_Head"
	_skeleton.add_child(head)
	var straw := StandardMaterial3D.new()
	straw.albedo_color = Color(0.6, 0.5, 0.3)
	straw.roughness = 0.95
	straw.cull_mode = BaseMaterial3D.CULL_DISABLED
	var cone := CylinderMesh.new()
	cone.bottom_radius = 0.36
	cone.top_radius = 0.0
	cone.height = 0.17
	cone.radial_segments = 24
	var brim := CylinderMesh.new()
	brim.bottom_radius = 0.36
	brim.top_radius = 0.35
	brim.height = 0.012
	brim.radial_segments = 24
	for part: Array in [[cone, Vector3(0, 19.5, 0.5)], [brim, Vector3(0, 11.9, 0.5)]]:
		var mi := MeshInstance3D.new()
		mi.mesh = part[0]
		mi.material_override = straw
		mi.scale = Vector3.ONE / 0.01
		mi.position = part[1]
		mi.rotation.x = -0.1
		head.add_child(mi)


func _label(size: int, pixel: float) -> Label3D:
	var l := Label3D.new()
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.font_size = size
	l.pixel_size = pixel
	l.outline_size = 8 if size > 32 else 12
	l.modulate = Color(0.92, 0.95, 1.0, 0.9)
	l.outline_modulate = Color(0.04, 0.04, 0.05, 0.85)
	l.render_priority = 2
	l.visible = false
	add_child(l)
	return l


## Says `text` over his head, held about as long as it takes to read.
func say(text: String) -> void:
	_voice.text = text
	_voice.visible = true
	_voice_age = 0.0
	_voice_hold = clampf(1.6 + text.length() * 0.055, 2.5, 7.5)
	nod()


func is_speaking() -> bool:
	return _voice.visible


## A small bow of the head.
func nod() -> void:
	if _anim and _anim.has_animation("agree"):
		_anim.play("agree", 0.25)
		_anim.queue("idle")


func _player() -> Node3D:
	return get_tree().get_first_node_in_group(&"player") as Node3D


func player_near() -> bool:
	var p := _player()
	if p == null:
		return false
	var d := Vector2(p.global_position.x - global_position.x, p.global_position.z - global_position.z).length()
	return d <= REACH and absf(p.global_position.y - global_position.y) < 2.0


func _process(delta: float) -> void:
	var show := available and not prompt.is_empty() and player_near()
	_prompt_label.visible = show
	if show:
		_prompt_label.text = "%s  %s" % [_hint(), prompt]
	# The voice fades in, holds, fades out; it rises over the prompt.
	_voice_age += delta
	if _voice.visible:
		var a := smoothstep(0.0, 0.2, _voice_age) * (1.0 - smoothstep(_voice_hold, _voice_hold + UiStyle.FADE_TIME, _voice_age))
		_voice.modulate.a = a
		_voice.outline_modulate.a = a * 0.85
		_voice.position.y = VOICE_Y + (0.28 if show else 0.0) + 0.05 * smoothstep(0.0, 0.4, _voice_age)
		if _voice_age > _voice_hold + UiStyle.FADE_TIME:
			_voice.visible = false
	# He turns toward a visitor close by (the whole figure, gently).
	var p := _player()
	var want := 0.0
	if p and global_position.distance_to(p.global_position) < 6.0:
		var local := global_transform.affine_inverse() * p.global_position
		want = clampf(atan2(local.x, local.z), -1.2, 1.2)
	_look = lerp_angle(_look, want, 1.0 - exp(-2.5 * delta))
	model.rotation.y = _look


func _hint() -> String:
	var settings := get_node_or_null(^"/root/Settings")
	return str(settings.call(&"hint", &"interact")) if settings else "E"


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed(&"interact") or event.is_echo():
		return
	if not available or prompt.is_empty() or not player_near():
		return
	get_viewport().set_input_as_handled()
	interacted.emit()
