extends RefCounted
## Playtest for what composed abilities do to things: every effect applied
## through HatsuEffects.apply with hand-built HatsuContacts, on the training
## dummies, on Tsumugi (the sparring partner), on loose props and on the
## player, each screenshotted while it holds; and each property's living
## detail on a stand-in carrier. Logs what the targets do about it (speed,
## counters, aura mode, health, reserve).
##
## HFX_ONLY=<parts> (comma list) limits it: dummy, partner, player, props,
## properties, reveal, swap.

var t
var player: Player
var nen: NenController
var rig: CameraRig
var partner: SparringPartner
var dummies: Array[TrainingDummy] = []


func run(t_) -> void:
	t = t_
	player = t.player
	nen = player.nen
	rig = player.camera_rig
	partner = t.get_tree().get_first_node_in_group("sparring_partner") as SparringPartner
	for i in 3:
		var d := t.get_tree().current_scene.find_child("Dummy%d" % (i + 1), true, false) as TrainingDummy
		if d:
			dummies.append(d)
	if dummies.is_empty():
		push_error("[hatsu_effects] no dummies")
		return
	var only := OS.get_environment("HFX_ONLY").to_lower()
	if only == "" or "dummy" in only:
		await _dummy_effects()
	if only == "" or "properties" in only:
		await _properties()
	if only == "" or "reveal" in only:
		await _reveal()
	if only == "" or "swap" in only:
		await _swap()
	if only == "" or "props" in only:
		await _props()
	if (only == "" or "partner" in only) and partner:
		await _partner_effects()
	if only == "" or "player" in only:
		await _player_effects()
	t.log_line("fps=%d" % Engine.get_frames_per_second())


# --- Helpers -----------------------------------------------------------------------

func _move(effects: Array, property := &"plain", params := {}) -> Dictionary:
	var list: Array = []
	for e: Variant in effects:
		list.append(e if e is Dictionary else {"id": e, "level": HatsuParts.DEFAULT_LEVEL})
	return {"name": "Test", "carrier": &"shot", "property": property, "effects": list, "trigger": &"press", "params": params}


func _contact(target: Node3D, move: Dictionary, caster: Node3D = null) -> HatsuContact:
	var c := HatsuContact.new()
	c.caster = caster if caster else player
	c.target = target
	var center := NenTarget.center(target)
	var dir := center - c.caster.global_position
	dir.y = 0.0
	dir = dir.normalized() if dir.length_squared() > 1e-4 else Vector3.FORWARD
	c.direction = dir
	c.point = center - dir * NenTarget.radius_of(target)
	c.normal = -dir
	c.move = move
	return c


func _hit(target: Node3D, effects: Array, property := &"plain", caster: Node3D = null, params := {}) -> HatsuContact:
	var c := _contact(target, _move(effects, property, params), caster)
	HatsuEffects.apply(c, {})
	return c


## Player at `gap` from the dummy, facing it; camera from the side.
func _face(target: Node3D, gap := 2.4, side_deg := 28.0, distance := 3.8, pitch := -12.0) -> void:
	var out := target.global_basis.z
	if target is SparringPartner:
		out = Vector3(sin(partner.facing), 0, cos(partner.facing))
	out.y = 0.0
	out = out.normalized()
	var spot := target.global_position + out * gap
	player.teleport(spot, atan2(-out.x, -out.z))
	rig.set_view(atan2(-out.x, -out.z) + PI + deg_to_rad(side_deg), deg_to_rad(pitch))
	rig.distance = distance
	rig.snap_to_target()


func _fx_line(label: String, node: Node) -> void:
	var fx := NenEffects.find(node)
	var parts := []
	if fx:
		for e: StringName in fx.active:
			parts.append("%s %.2f/%.1fs" % [e, fx.strength_of(e), fx.time_left(e)])
	var aura := NenTarget.aura_state(node)
	var h := NenTarget.health_of(node)
	t.log_line("%s: [%s] speed=%.2f act=%s aura=%s AP=%.0f hp=%.0f" % [label, ", ".join(parts),
		fx.speed_scale() if fx else 1.0, fx.can_act() if fx else true,
		AuraState.MODE_NAMES[aura.mode] if aura else "-", aura.reserve if aura else 0.0, h.x])


func _clear(node: Node) -> void:
	var fx := NenEffects.find(node)
	if fx:
		fx.clear_all()


# --- Dummies ---------------------------------------------------------------------

func _dummy_effects() -> void:
	var d := dummies[0]
	_face(d)
	await t.wait(0.6)

	_hit(d, [&"bind"])
	await t.wait(0.12)
	await t.shot("fx01_bind_forming")
	await t.wait(0.5)
	_fx_line("dummy bound", d)
	await t.shot("fx02_bound")
	# A bound dummy can't swing its counters.
	d.start_sparring(player)
	d._spar_timer = 0.05
	await t.wait(0.5)
	t.log_line("bound dummy sparring state=%s (expect not WINDUP/SWING)" % d.Spar.keys()[d._spar])
	d.stop_sparring()
	rig.set_view(rig.yaw + deg_to_rad(50), deg_to_rad(-25))
	await t.wait(0.2)
	await t.shot("fx03_bound_high")
	_clear(d)
	await t.wait(0.6)
	await t.shot("fx04_bind_released")

	_face(d)
	_hit(d, [&"slow"])
	await t.wait(0.7)
	_fx_line("dummy slowed", d)
	await t.shot("fx05_slowed")
	_clear(d)

	_hit(d, [&"stun"], &"electric")
	await t.wait(0.15)
	_fx_line("dummy stunned", d)
	await t.shot("fx06_stunned")
	await t.wait(0.25)
	await t.shot("fx06b_stunned_later")
	_clear(d)

	await t.wait(0.4)
	await t.shot("fx07_before_seal")
	_hit(d, [&"seal"])
	await t.wait(0.2)
	await t.shot("fx08_seal_collapse")
	await t.wait(0.8)
	_fx_line("dummy sealed", d)
	await t.shot("fx09_sealed_dark")
	_clear(d)
	await t.wait(0.2)

	_hit(d, [&"shield"])
	await t.wait(0.5)
	await t.shot("fx10_shield")
	var hp := d.health
	_hit(d, [&"impact"])
	await t.wait(0.05)
	await t.shot("fx11_shield_struck")
	t.log_line("shielded dummy took %.1f (defence x%.2f)" % [hp - d.health, NenEffects.find(d).defence_scale()])
	_clear(d)
	await t.wait(0.6)
	hp = d.health
	_hit(d, [&"impact"])
	t.log_line("unshielded dummy took %.1f" % [hp - d.health])
	await t.wait(0.6)

	_hit(d, [&"drain"])
	await t.wait(0.8)
	_fx_line("dummy drained", d)
	await t.shot("fx12_drain")
	rig.set_view(rig.yaw - deg_to_rad(40), deg_to_rad(-8))
	await t.wait(0.8)
	_fx_line("dummy drained more", d)
	await t.shot("fx13_drain_side")
	_clear(d)

	_hit(d, [&"mark"])
	await t.wait(0.4)
	await t.shot("fx14_marked_no_gyo")
	nen.flow.gyo = true
	await t.wait(1.0)
	t.log_line("dummy marked by player: %s" % NenEffects.find(d).is_marked_by(player))
	await t.shot("fx15_marked_gyo")
	nen.flow.gyo = false
	_clear(d)

	_hit(d, [&"compel"])
	for i in 40:
		NenEffects.find(d).set_compel(d.global_basis.x, 1.0, player)
		await t.get_tree().physics_frame
	await t.shot("fx16_compel_lean")
	_clear(d)
	await t.wait(0.5)

	# Knockback and pull on a bolted post: it rocks and leans.
	_hit(d, [&"knockback"], &"heavy")
	await t.wait(0.08)
	await t.shot("fx17_knockback_heavy")
	await t.wait(0.8)
	_face(d, 4.0)
	await t.wait(0.3)
	_hit(d, [&"pull"], &"elastic")
	await t.wait(0.1)
	await t.shot("fx18_pull")
	await t.wait(0.8)
	_face(d)
	for property: StringName in [&"plain", &"edged", &"electric"]:
		_hit(d, [&"impact"], property)
		await t.wait(0.06)
		await t.shot("fx19_impact_%s" % property)
		await t.wait(0.5)
	_hit(d, [&"impact", &"bind", &"drain"], &"adhesive")
	await t.wait(0.5)
	await t.shot("fx20_combo")
	_clear(d)
	await t.wait(0.4)


# --- Properties --------------------------------------------------------------------

func _properties() -> void:
	var d := dummies[1]
	_face(d, 2.6, 0.0, 3.0, -6.0)
	await t.wait(0.4)
	var camera := player.get_viewport().get_camera_3d()
	var root: Node = t.get_tree().current_scene
	var x := 0
	for property: StringName in HatsuParts.PROPERTIES:
		if property == &"plain":
			continue
		var holder := Node3D.new()
		root.add_child(holder)
		# In front of the camera, beside the player, against the dark of the hall.
		holder.global_position = camera.global_position - camera.global_basis.z * 2.0 + camera.global_basis.x * 0.7 - camera.global_basis.y * 0.1
		var orb := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 0.22
		sphere.height = 0.44
		orb.mesh = sphere
		var mat := NenFx.material(&"shell", NenFx.AURA_WHITE, {&"alpha": 0.9, &"face": 0.25, &"energy": 1.8})
		HatsuProperty.dress(mat, property)
		orb.material_override = mat
		holder.add_child(orb)
		HatsuProperty.make_detail(holder, property, 0.24)
		await t.wait(0.5)
		await t.shot("fx3%d_detail_%s" % [x, property])
		holder.queue_free()
		x += 1
	await t.wait(0.2)


# --- Reveal and swap ---------------------------------------------------------------

func _reveal() -> void:
	var needle := t.get_tree().current_scene.find_child("NeedleCrate", true, false) as Node3D
	if needle == null:
		t.log_line("reveal: no hidden needle crate")
		return
	var spot := needle.global_position + Vector3(3.2, 0, 1.5)
	player.teleport(spot, atan2(needle.global_position.x - spot.x, needle.global_position.z - spot.z))
	var d := needle.global_position - spot
	rig.set_view(atan2(-d.x, -d.z) + PI, deg_to_rad(-14))
	rig.distance = 3.2
	rig.snap_to_target()
	await t.wait(0.6)
	await t.shot("fx40_reveal_before")
	var c := _contact(player, _move([&"reveal"]))
	c.point = player.global_position
	HatsuEffects.apply(c, {})
	await t.wait(0.3)
	await t.shot("fx41_reveal_pulse")
	await t.wait(0.9)
	t.log_line("needle reveal=%.2f" % float(needle.get(&"reveal")))
	await t.shot("fx42_revealed")


func _swap() -> void:
	var d := dummies[2]
	_face(d, 3.5, 50.0, 4.6, -14.0)
	await t.wait(0.5)
	var before := player.global_position
	await t.shot("fx50_swap_before")
	_hit(d, [&"swap"])
	await t.wait(0.06)
	await t.shot("fx51_swap_flash")
	await t.wait(0.5)
	t.log_line("swap: player %s -> %s, dummy now %s" % [before, player.global_position, d.global_position])
	await t.shot("fx52_swap_after")
	# And back, so the dummies stay where the other suites expect them.
	_hit(d, [&"swap"])
	await t.wait(0.4)
	_clear(d)


# --- Props ---------------------------------------------------------------------------

func _props() -> void:
	var crates: Array[RigidBody3D] = []
	for node in t.get_tree().current_scene.find_children("*", "RigidBody3D", true, false):
		var body := node as RigidBody3D
		if body.mass > 30.0 and body.mass < 60.0:
			crates.append(body)
	if crates.is_empty():
		t.log_line("props: no crate")
		return
	var crate := crates[0]
	var spot := crate.global_position + Vector3(0, 0, 3.0)
	spot.y = 0.0
	player.teleport(spot, PI)
	rig.set_view(deg_to_rad(30), deg_to_rad(-12))
	rig.distance = 4.0
	rig.snap_to_target()
	await t.wait(0.6)
	var at := crate.global_position
	_hit(crate, [&"knockback"])
	await t.wait(0.15)
	await t.shot("fx60_crate_knockback")
	await t.wait(1.0)
	t.log_line("crate moved %.2f m" % at.distance_to(crate.global_position))
	_hit(crate, [&"bind", &"mark"])
	await t.wait(0.5)
	await t.shot("fx61_crate_bound")
	at = crate.global_position
	_hit(crate, [&"knockback"])
	await t.wait(0.8)
	t.log_line("bound crate moved %.2f m" % at.distance_to(crate.global_position))
	_clear(crate)


# --- Partner ------------------------------------------------------------------------

func _partner_effects() -> void:
	partner.reset_to(partner.home, partner.home_yaw)
	await t.wait(0.3)
	_face(partner, 2.6, 30.0, 4.0)
	await t.wait(0.5)
	# Walk it and slow it.
	var target := partner.home + Vector3(-3.0, 0, 0)
	partner.walk_to(target)
	await t.wait(0.8)
	var free_speed := Vector3(partner.velocity.x, 0, partner.velocity.z).length()
	_hit(partner, [&"slow"])
	await t.wait(0.8)
	var slow_speed := Vector3(partner.velocity.x, 0, partner.velocity.z).length()
	t.log_line("partner walk %.2f m/s, slowed %.2f m/s" % [free_speed, slow_speed])
	await t.shot("fx70_partner_slowed")
	_hit(partner, [&"bind"])
	await t.wait(0.6)
	t.log_line("partner bound speed %.2f" % Vector3(partner.velocity.x, 0, partner.velocity.z).length())
	await t.shot("fx71_partner_bound")
	_clear(partner)
	partner.reset_to(partner.home, partner.home_yaw)
	await t.wait(0.4)

	# A drill: stun drops its blow.
	var spot := partner.home + Vector3(sin(partner.home_yaw), 0, cos(partner.home_yaw)) * 1.3
	_face(partner, 1.4, 35.0, 3.6)
	partner.begin_drill(player, partner.global_position, 1.3)
	await t.wait(0.4)
	partner.throw(OpponentBrain.Move.HEAVY, AuraFlow.Region.HEAD, 0.9)
	await t.wait(0.3)
	_hit(partner, [&"stun"])
	await t.wait(0.1)
	t.log_line("partner stunned mid-tell: act=%s" % SparringPartner.ACT_NAMES[partner.act])
	await t.shot("fx72_partner_stunned")
	await t.wait(1.2)
	t.log_line("partner after stun: act=%s" % SparringPartner.ACT_NAMES[partner.act])
	partner.end_drill()
	_clear(partner)
	await t.wait(0.3)

	_face(partner, 2.6, 30.0, 4.0)
	await t.wait(0.3)
	_hit(partner, [&"seal"])
	await t.wait(1.0)
	_fx_line("partner sealed", partner)
	await t.shot("fx73_partner_sealed")
	_clear(partner)
	await t.wait(0.6)
	_fx_line("partner unsealed", partner)

	_hit(partner, [&"drain"])
	await t.wait(1.0)
	_fx_line("partner drained", partner)
	await t.shot("fx74_partner_drain")
	_clear(partner)

	# Compelled: steered sideways for a second.
	var from := partner.global_position
	_hit(partner, [&"compel"])
	for i in 60:
		NenEffects.find(partner).set_compel(Vector3(1, 0, 0), 0.9, player)
		await t.get_tree().physics_frame
	t.log_line("partner compelled %.2f m" % from.distance_to(partner.global_position))
	await t.shot("fx75_partner_compelled")
	NenEffects.find(partner).release_compel()
	_clear(partner)
	partner.reset_to(partner.home, partner.home_yaw)
	await t.wait(0.4)


# --- Player ---------------------------------------------------------------------------

func _player_effects() -> void:
	var d := dummies[0]
	_face(d, 2.6, 160.0, 3.2, -8.0)
	await t.wait(0.4)
	player.combat.health = 40.0
	_hit(player, [&"heal"], &"plain", player)
	await t.wait(0.35)
	await t.shot("fx80_player_heal")
	t.log_line("player healed to %.0f" % player.combat.health)
	_hit(player, [&"shield"], &"plain", player)
	await t.wait(0.5)
	await t.shot("fx81_player_shield")
	_clear(player)
	await t.wait(0.2)
	# The dummy seals the player.
	_hit(player, [&"seal"], &"plain", d)
	await t.wait(0.8)
	_fx_line("player sealed", player)
	await t.shot("fx82_player_sealed")
	_clear(player)
	await t.wait(0.5)
	_fx_line("player unsealed", player)

	# Slowed, the player walks short.
	player.teleport(Vector3(0, 0, 6), PI)
	rig.set_view(deg_to_rad(90), deg_to_rad(-10))
	Input.action_press("move_right")
	await t.wait(0.7)
	var free_speed := player.planar_velocity.length()
	_hit(player, [&"slow"], &"plain", d)
	await t.wait(0.5)
	var slow_speed := player.planar_velocity.length()
	await t.shot("fx83_player_slowed")
	_hit(player, [&"bind"], &"plain", d)
	await t.wait(0.4)
	var bound_speed := player.planar_velocity.length()
	Input.action_release("move_right")
	t.log_line("player run %.2f, slowed %.2f, bound %.2f m/s" % [free_speed, slow_speed, bound_speed])
	await t.shot("fx84_player_bound")
	_clear(player)
	await t.wait(0.3)
	_hit(player, [&"knockback"], &"plain", d)
	var at := player.global_position
	await t.wait(0.6)
	t.log_line("player knocked back %.2f m" % at.distance_to(player.global_position))
	_clear(player)
