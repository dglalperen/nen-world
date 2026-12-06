class_name SlipBeast
extends CharacterBody3D
## A conjured beast carrying a slip: one of the island master's guardians,
## a thing of aura with no body under it. A low, long shape of white aura
## smoke (SlipFx body shell, swelling and streaming) wearing a pale mask with
## an ink glyph; the slip it carries shows faintly inside it.
##
## Alive but simple: it prowls its zone, notices a visitor who comes close
## (stops, mask turns, flares), crouches into a tell, lunges, and recoils
## after a lunge or a blow. Conjured things answer to the hour: by day it is
## thin and slow, at dusk and night (WorldTime) dense, quick and watchful.
##
## Hittable by everything that hits: in "strike_target" with take_strike()
## (fists, kicks, held objects, thrown props, Hatsu through NenTarget) and
## `in_windup()` (a blow into its tell is a counter-hit). Lockable (LockOn
## group "slip_beast"). AI rivals call `hit(damage, by_visitor)`.
## On defeat it unravels into smoke and its slip flies to whoever beat it,
## granted through Island.request_grant (source &"beast").

signal defeated(by_visitor: String)

enum Mode { PROWL, NOTICE, TELL, LUNGE, RECOIL, GONE }

const BASE_HEALTH := 55.0
const HEALTH_PER_RARITY := 25.0
const NOTICE_RANGE := 9.0
const LUNGE_RANGE := 4.5
const TELL_TIME := 0.55
const LUNGE_SPEED := 9.0
const LUNGE_TIME := 0.38
const RECOIL_TIME := 1.1
const HOVER := 0.25
const BITE_DAMAGE := 7.0

var carried: StringName = &""
var health := BASE_HEALTH
var max_health := BASE_HEALTH
var mode := Mode.PROWL
## Zone centre and radius it keeps to.
var home := Vector3.ZERO
var radius := 12.0
## Session and catalog stand-ins for tests (null / invalid = the real ones).
var session: Object
var catalog: Callable
var rarity := 0

var _mode_time := 0.0
var _goal := Vector3.ZERO
var _target: Node3D
var _lunge_dir := Vector3.FORWARD
var _bit := false
var _knock := Vector3.ZERO
var _flash := 0.0
var _fade := 0.0
var _time := 0.0
var _rng := RandomNumberGenerator.new()
var _visual: Node3D
var _body_mats: Array[ShaderMaterial] = []
var _mask: Node3D
var _glyph: Label3D
var _fuda: SlipFuda
var _wisps: GPUParticles3D


func _ready() -> void:
	add_to_group(&"slip_beast")
	add_to_group(&"strike_target")
	_rng.seed = hash(global_position.snapped(Vector3.ONE * 0.5)) ^ hash(carried)
	if home == Vector3.ZERO:
		home = global_position
	var e := _entry(carried)
	rarity = int(e.get("rarity", 0))
	max_health = BASE_HEALTH + HEALTH_PER_RARITY * rarity
	health = max_health
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.42
	capsule.height = 1.3
	shape.shape = capsule
	shape.rotation.x = PI * 0.5
	shape.position = Vector3(0, 0.55, 0)
	add_child(shape)
	_build_visual(str(e.get("kanji", "札")))
	_goal = _wander_point()


func _build_visual(kanji: String) -> void:
	_visual = Node3D.new()
	add_child(_visual)
	var detail := SlipFx.detail()
	var seed_value := _rng.randf()
	# Body, chest and head: three swelling shells of aura, long and low.
	for part: Array in [[Vector3(0, 0.55, -0.15), Vector3(1.0, 0.8, 1.5), 0.45], [Vector3(0, 0.7, 0.45), Vector3(0.9, 0.9, 0.9), 0.36],
			[Vector3(0, 0.85, 0.85), Vector3(0.8, 0.75, 0.9), 0.26]]:
		var mat := SlipFx.material(&"body")
		mat.set_shader_parameter(&"seed", seed_value + _body_mats.size())
		mat.set_shader_parameter(&"swell", 0.06 + 0.03 * _body_mats.size())
		var sphere := SphereMesh.new()
		sphere.radius = part[2]
		sphere.height = part[2] * 2.0
		sphere.radial_segments = 20 if detail >= GraphicsQuality.MEDIUM else 12
		sphere.rings = 12 if detail >= GraphicsQuality.MEDIUM else 7
		var mi := MeshInstance3D.new()
		mi.mesh = sphere
		mi.material_override = mat
		mi.position = part[0]
		mi.scale = part[1]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_visual.add_child(mi)
		_body_mats.append(mat)
	# A trailing plume of smoke behind it (one billboard on Low).
	var plume_mat := SlipFx.material(&"smoke")
	plume_mat.set_shader_parameter(&"strength", 0.45)
	plume_mat.set_shader_parameter(&"speed", 0.6)
	plume_mat.set_shader_parameter(&"seed", seed_value)
	var plume := SlipFx.billboard(plume_mat, Vector2(1.1, 1.5))
	plume.position = Vector3(0, 0.9, -0.8)
	_visual.add_child(plume)
	_body_mats.append(plume_mat)
	if detail >= GraphicsQuality.HIGH:
		_wisps = SlipFx.wisps(_visual, Vector3(0.35, 0.25, 0.6), 10, 0.3)
		_wisps.position = Vector3(0, 0.6, 0)
	# The mask: a pale oval with an ink glyph and two eye slits.
	_mask = Node3D.new()
	_mask.position = Vector3(0, 0.9, 1.1)
	_visual.add_child(_mask)
	var face := MeshInstance3D.new()
	var oval := SphereMesh.new()
	oval.radius = 0.17
	oval.height = 0.34
	face.mesh = oval
	face.scale = Vector3(1.0, 1.25, 0.28)
	var face_mat := StandardMaterial3D.new()
	face_mat.albedo_color = Color(0.93, 0.9, 0.84)
	face_mat.roughness = 0.6
	face_mat.emission_enabled = true
	face_mat.emission = Color(0.9, 0.93, 1.0)
	face_mat.emission_energy_multiplier = 0.25
	face.material_override = face_mat
	face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mask.add_child(face)
	_glyph = Label3D.new()
	_glyph.text = "獣"
	_glyph.font = UiStyle.kanji_font()
	_glyph.font_size = 96
	_glyph.pixel_size = 0.0018
	_glyph.modulate = SlipFx.SEAL_RED
	_glyph.outline_size = 0
	_glyph.shaded = false
	_glyph.double_sided = false
	_glyph.render_priority = 2
	_glyph.position = Vector3(0, -0.04, 0.05)
	_mask.add_child(_glyph)
	for x: float in [-0.06, 0.06]:
		var slit := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.05, 0.012, 0.01)
		slit.mesh = box
		slit.material_override = SlipFx.prop_material(SlipFx.INK)
		slit.position = Vector3(x, 0.08, 0.05)
		slit.rotation.z = -0.25 * signf(x)
		_mask.add_child(slit)
	# Its slip, faint inside the smoke.
	if carried != &"":
		_fuda = SlipFuda.make(kanji, rarity)
		_fuda.position = Vector3(0, 0.6, 0.1)
		_fuda.presence = 0.5
		_visual.add_child(_fuda)


# --- Life ------------------------------------------------------------------------------

## 0.55 by day .. 1 at dusk and night: how awake a conjured thing is.
static func activity() -> float:
	var h := WorldTime.now()
	return 0.55 + 0.45 * clampf(maxf(WorldTime.twilight_amount(h), WorldTime.night_amount(h) * 0.8), 0.0, 1.0)


func _physics_process(delta: float) -> void:
	_time += delta
	_mode_time += delta
	var act := activity()
	var planar := Vector3.ZERO
	match mode:
		Mode.PROWL:
			var to := _goal - global_position
			to.y = 0.0
			if to.length() < 0.8 or _mode_time > 12.0:
				_goal = _wander_point()
				_mode_time = 0.0
			planar = to.normalized() * (1.1 + 0.9 * act)
			_target = _pick_target(NOTICE_RANGE * act)
			if _target:
				_set_mode(Mode.NOTICE)
		Mode.NOTICE:
			if not _valid(_target) or _flat_dist(_target) > NOTICE_RANGE * act * 1.4:
				_set_mode(Mode.PROWL)
			elif _flat_dist(_target) <= LUNGE_RANGE and _mode_time > 0.6 / act:
				_set_mode(Mode.TELL)
			else:
				var to := _target.global_position - global_position
				to.y = 0.0
				# Circles in, sidling: never a straight beeline.
				var side := to.normalized().cross(Vector3.UP) * sin(_time * 0.8) * 0.6
				planar = (to.normalized() + side).normalized() * (1.6 + 1.4 * act) * (0.0 if _mode_time < 0.5 else 1.0)
		Mode.TELL:
			if _valid(_target):
				_lunge_dir = (_target.global_position - global_position) * Vector3(1, 0, 1)
				_lunge_dir = _lunge_dir.normalized() if _lunge_dir.length() > 0.01 else _forward()
			if _mode_time >= TELL_TIME / maxf(act, 0.6):
				_bit = false
				_set_mode(Mode.LUNGE)
				NenSfx.play(&"ryu_whoosh", global_position + Vector3.UP * 0.6, -6.0, 0.7)
		Mode.LUNGE:
			planar = _lunge_dir * LUNGE_SPEED * (0.8 + 0.3 * act)
			if not _bit and _valid(_target) and global_position.distance_to(_target.global_position) < 1.3:
				_bite(_target)
			if _mode_time >= LUNGE_TIME:
				_set_mode(Mode.RECOIL)
		Mode.RECOIL:
			planar = -_lunge_dir * 1.5 * maxf(0.0, 1.0 - _mode_time / RECOIL_TIME)
			if _mode_time >= RECOIL_TIME / act:
				_set_mode(Mode.NOTICE if _valid(_target) else Mode.PROWL)
		Mode.GONE:
			planar = Vector3.ZERO
	# Stay in its zone (a leash), float over the ground.
	var off_home := global_position - home
	off_home.y = 0.0
	if off_home.length() > radius and mode != Mode.LUNGE:
		planar = planar.lerp(-off_home.normalized() * 2.0, 0.6)
	_knock = _knock.move_toward(Vector3.ZERO, delta * 10.0)
	var ground := IslandLayout.height_at(global_position.x, global_position.z) + HOVER + sin(_time * 1.7) * 0.06
	velocity = planar + _knock
	velocity.y = (ground - global_position.y) * 8.0
	move_and_slide()
	_face(planar if planar.length() > 0.2 else (_target.global_position - global_position if _valid(_target) else _forward()), delta)
	_animate(delta, act)


func _set_mode(m: Mode) -> void:
	mode = m
	_mode_time = 0.0


func _bite(node: Node3D) -> void:
	_bit = true
	var strike := Strike.new()
	strike.attacker = self
	strike.base_damage = BITE_DAMAGE + 2.0 * rarity
	strike.attacker_density = 1.0 + 0.3 * rarity
	strike.strength = 1.0
	strike.direction = (_lunge_dir + Vector3.UP * 0.15).normalized()
	strike.point = node.global_position + Vector3.UP * 1.0
	strike.impulse = 140.0
	# A bite, not a Hatsu impact: Island.is_lethal_blow counts every
	# &"hatsu" blow as lethal at zero health, and a guardian's nip should
	# beat a visitor (they yield, loose slips lost), not bar them for good.
	strike.kind = &"punch"
	strike.caption = ""
	NenTarget.receive(node, strike)


func _pick_target(reach: float) -> Node3D:
	var best: Node3D = null
	var best_d := reach
	for body in _visitor_bodies():
		var d := _flat_dist(body)
		if d < best_d:
			best_d = d
			best = body
	return best


## Everyone it could go for: every registered visitor body and the player,
## minus anyone still in their arrival grace.
func _visitor_bodies() -> Array[Node3D]:
	var out: Array[Node3D] = []
	var island := _island()
	if island and island.get(&"bodies") is Dictionary:
		var bodies: Dictionary = island.get(&"bodies")
		for id: String in bodies:
			var b: Variant = bodies[id]
			if b is Node3D and is_instance_valid(b) and not out.has(b):
				if island.has_method(&"in_grace") and island.in_grace(id):
					continue
				out.append(b)
	if is_inside_tree():
		var player := get_tree().get_first_node_in_group(&"player") as Node3D
		if player and not out.has(player):
			var id := IslandSkills.visitor_of(player)
			if not (island and island.has_method(&"in_grace") and island.in_grace(id)):
				out.append(player)
	return out


func _wander_point() -> Vector3:
	var rng := RandomNumberGenerator.new()
	rng.seed = _rng.randi()
	return IslandLayout.random_walkable(rng, home, radius * 0.85)


func _valid(node: Node3D) -> bool:
	return node != null and is_instance_valid(node) and node.is_inside_tree()


func _flat_dist(node: Node3D) -> float:
	var d := node.global_position - global_position
	return Vector2(d.x, d.z).length()


func _forward() -> Vector3:
	return global_basis.z


func _face(dir: Vector3, delta: float) -> void:
	dir.y = 0.0
	if dir.length_squared() < 0.0001:
		return
	var want := atan2(dir.x, dir.z)
	rotation.y = lerp_angle(rotation.y, want, 1.0 - exp(-6.0 * delta))


## Squash in the tell, stretch in the lunge, flinch white on a hit, thin out
## by day, unravel when gone.
func _animate(delta: float, act: float) -> void:
	_flash = maxf(0.0, _flash - delta * 3.0)
	var stretch := Vector3.ONE
	match mode:
		Mode.TELL:
			var k := clampf(_mode_time / TELL_TIME, 0.0, 1.0)
			stretch = Vector3(1.0 + 0.12 * k, 1.0 - 0.18 * k, 1.0 - 0.1 * k)
		Mode.LUNGE:
			stretch = Vector3(0.88, 0.92, 1.3)
		Mode.GONE:
			_fade = minf(1.0, _fade + delta / 1.4)
			stretch = Vector3.ONE * (1.0 + 0.6 * _fade)
	_visual.scale = _visual.scale.lerp(stretch, 1.0 - exp(-12.0 * delta))
	var alive := (0.6 + 0.4 * act) * (1.0 - _fade)
	for i in _body_mats.size():
		var mat := _body_mats[i]
		if i < _body_mats.size() - 1:
			mat.set_shader_parameter(&"strength", alive)
			mat.set_shader_parameter(&"flash", _flash)
		else:
			mat.set_shader_parameter(&"strength", 0.45 * alive)
	var flare := 1.0 if mode == Mode.TELL or mode == Mode.LUNGE else (0.6 if mode == Mode.NOTICE else 0.25)
	_glyph.modulate = Color(SlipFx.SEAL_RED.lerp(Color(1.0, 0.45, 0.3), flare), 1.0 - _fade)
	_mask.visible = _fade < 0.95
	if _fuda and is_instance_valid(_fuda) and _fuda.get_parent() == _visual:
		_fuda.presence = (0.35 + 0.25 * act) * (1.0 - _fade)
	if _wisps:
		_wisps.emitting = _fade < 0.5


# --- Hits ---------------------------------------------------------------------------------

## A blow from the player's strikes, held objects, thrown props or Hatsu.
func take_strike(strike: Strike) -> DamageModel.Result:
	var defence := 0.8 + 0.25 * rarity
	var result := DamageModel.resolve(strike.base_damage, strike.attacker_density, defence, strike.strength)
	if mode == Mode.GONE:
		result.damage = 0.0
		return result
	if strike.counter_hit:
		result.damage *= 1.15
	var root := get_tree().current_scene if is_inside_tree() else null
	if root:
		DamageNumber.spawn(root, strike.point, result, strike.caption)
	_knock = Vector3(strike.direction.x, 0.0, strike.direction.z) * clampf(strike.impulse / 40.0, 1.0, 7.0)
	hit(result.damage, IslandSkills.visitor_of(strike.attacker))
	return result


## Damage from anyone (AI rivals call this directly).
func hit(damage: float, by_visitor: String) -> void:
	if mode == Mode.GONE or damage <= 0.0:
		return
	health = maxf(0.0, health - damage)
	_flash = 1.0
	NenSfx.play(&"hit_reinforced", global_position + Vector3.UP * 0.6, -8.0, 0.75)
	if health <= 0.0:
		_defeat(by_visitor)
		return
	if mode != Mode.LUNGE:
		_set_mode(Mode.RECOIL)
		var body := _body_of(by_visitor)
		if body:
			_target = body
			_lunge_dir = ((body.global_position - global_position) * Vector3(1, 0, 1)).normalized()


## The blow lands in its tell (PlayerCombat counter-hits).
func in_windup() -> bool:
	return mode == Mode.TELL


func apply_impulse(impulse: Vector3, _offset := Vector3.ZERO) -> void:
	_knock += Vector3(impulse.x, 0.0, impulse.z) / 60.0


func _defeat(by_visitor: String) -> void:
	_set_mode(Mode.GONE)
	remove_from_group(&"strike_target")
	remove_from_group(&"slip_beast")
	set_deferred(&"collision_layer", 0)
	NenSfx.play(&"slab_dissolve", global_position + Vector3.UP * 0.6, -4.0, 0.8)
	var granted := false
	var island := _island()
	if carried != &"" and island and not by_visitor.is_empty():
		granted = bool(island.request_grant(by_visitor, carried, &"beast"))
	if _fuda and is_instance_valid(_fuda):
		var fuda := _fuda
		_fuda = null
		if is_inside_tree() and get_tree().current_scene:
			fuda.reparent(get_tree().current_scene)
		fuda.presence = 1.0
		if granted:
			fuda.fly_to(_body_of(by_visitor))
		else:
			fuda.dissolve()
	defeated.emit(by_visitor)
	if is_inside_tree():
		get_tree().create_timer(1.6).timeout.connect(queue_free)


# --- Helpers ---------------------------------------------------------------------------

func _island() -> Object:
	if session:
		return session
	var tree := Engine.get_main_loop() as SceneTree
	return tree.root.get_node_or_null(^"Island") if tree else null


func _entry(id: StringName) -> Dictionary:
	if id == &"":
		return {}
	return catalog.call(id) if catalog.is_valid() else SlipCatalog.entry(id)


func _body_of(visitor: String) -> Node3D:
	var island := _island()
	if island and island.get(&"bodies") is Dictionary and (island.get(&"bodies") as Dictionary).has(visitor):
		var b: Variant = island.get(&"bodies")[visitor]
		if b is Node3D and is_instance_valid(b):
			return b
	if is_inside_tree():
		var player := get_tree().get_first_node_in_group(&"player") as Node3D
		if player and IslandSkills.visitor_of(player) == visitor:
			return player
	return null
