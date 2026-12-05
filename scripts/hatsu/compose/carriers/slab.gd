extends EcCarrier
## Slab (Conjuration): aura pressed together until it is a thing. Held, a
## ghost of the slab shows where the aim falls (a step on the ground, a shelf
## on a wall, a wall in open air) while the hands work the shape and streams
## of aura run into it; released, it condenses out of smoke into a solid you
## can stand on or hide behind (ConjuredSlab, through ConjurationShaper:
## the classic Condensed Slab's hands and placement).
##
## Whoever leans on it, stands on it or is shoved by it as it forms is
## reached, with dwell, for as long as they touch it. Property: the speed it
## condenses at, its look (dress / detail on the slab itself).

## Metres around a slab that count as touching it.
const TOUCH_MARGIN := 0.14
## AP a composed shape condenses for (ConjurationShaper.cost; make_cost adds
## the form's share: a pillar ×1.25, a rampart ×0.45 a panel). Balance pass:
## composed shapes paid the classic Condensed Slab's 12 (15 a pillar, 21.6 a
## four-panel rampart) while the duel sim priced them 8 / 9 / 10, so they
## played far dearer than balanced; now 8 / 10 / 14.4, as the sim
## (sim_duel.gd SHAPER_COST) runs them. The classic slab keeps its 12.
const DESIGNED_COST := 8.0

var _shaper: ConjurationShaper
var _held_frames := 0
var _used := false
var _done := false
var _fade_clock := 0.0


static func part_params() -> Array[Dictionary]:
	return [
		{"id": &"durability", "label": "Durability", "description": "How long a slab holds before it dissolves.", "cost": 12.0, "default": 0.5},
		{"id": &"size", "label": "Size", "description": "How large it is made.", "cost": 10.0, "default": 0.5},
		{"id": &"count", "label": "Count", "description": "How many can stand at once.", "cost": 10.0, "default": 0.4},
	]


## The shaper's min_shape_time / set_time as written (scaled per use by windup()).
var _base_shape_time := 0.18
var _base_set_time := 0.45


func _ready() -> void:
	_shaper = ConjurationShaper.new()
	_shaper.name = "Shaper"
	_shaper.player = player
	_shaper.nen = nen
	_shaper.designed = true
	_shaper.deliver = _on_reached
	_shaper.cost = DESIGNED_COST
	_shaper.manifested.connect(refresh_visibility)
	_shaper.property = property
	_shaper.tint = aura_tint()
	_shaper.rise_scale = HatsuProperty.speed_scale(property)
	_shaper.push_scale = HatsuProperty.impact_scale(property)
	add_child(_shaper)
	_configure(_shaper)
	_shaper.potency = potency
	_base_shape_time = _shaper.min_shape_time
	_base_set_time = _shaper.set_time


## Override: the form and its tuning.
func _configure(s: ConjurationShaper) -> void:
	s.form = &"slab"
	s.life_scale = lerpf(0.6, 1.4, param(&"durability"))
	s.size_scale = lerpf(0.8, 1.2, param(&"size"))
	s.count = int(lerpf(1.0, 3.99, param(&"count")))


## Override: standing constructs reach whoever touches them.
func _touches() -> bool:
	return true


func begin(_charge: float) -> void:
	_used = true
	_held_frames = 0
	_shaper.potency = potency
	# The shape clears and sets at this use's tempo (windup()): a master's sooner.
	_shaper.min_shape_time = windup(_base_shape_time)
	_shaper.set_time = windup(_base_set_time)
	_shaper.press()
	# The tell: the hands flash in the construct's colour as shaping starts.
	if player:
		var forward: Vector3 = player.visual.global_basis.z if player.get(&"visual") is Node3D else -player.global_basis.z
		cast_flash(player.global_position + Vector3.UP * 1.15 + forward * 0.4, 0.5)


func hold(delta: float) -> void:
	_held_frames += 1
	_shaper.hold(delta)


func release() -> void:
	if _held_frames == 0 and _shaper.is_shaping():
		# Fired by a trigger, not a held input: shape it at once.
		_shaper.hold(_shaper.min_shape_time)
	_shaper.potency = potency
	_shaper.release()


func tick(delta: float) -> void:
	_shaper.tick(delta)
	keep_faded(delta)
	if _touches() and pulse_due(delta):
		for slab in _shaper.slabs():
			_touch_slab(slab)
		end_pulse()
	_fade_clock -= delta
	if _fade_clock <= 0.0 and visibility() < 0.999:
		_fade_clock = 0.25
		refresh_visibility()
	if _used and not _done and not _shaper.busy():
		_done = true
		finished.emit()


func _touch_slab(slab: ConjuredSlab) -> void:
	if slab.is_dissolving() or slab.phase == ConjuredSlab.Phase.CONDENSING and slab.kind == ConjuredSlab.Kind.WALL:
		return
	var box := BoxShape3D.new()
	box.size = slab.size + Vector3.ONE * TOUCH_MARGIN * 2.0
	for found in overlaps(box, slab.global_transform):
		var target: Node3D = found.target
		var at := aim_point_of(target)
		var local := slab.global_transform.affine_inverse() * at
		var half := slab.size * 0.5
		var nearest := slab.global_transform * local.clamp(-half, half)
		var out := (at - nearest)
		var normal := out.normalized() if out.length_squared() > 0.0001 else Vector3.UP
		touch(target, nearest, normal, normal, 0.6, found.collider, found.shape)


func _on_reached(target: Node3D, point: Vector3, normal: Vector3, direction: Vector3, arrived: float,
		collider: Object, shape_index: int) -> void:
	if is_instance_valid(target):
		reach_full(target, point, normal, direction, arrived, collider, shape_index)


func _is_own(node: Node) -> bool:
	return node is ConjuredSlab


func cancel() -> void:
	if _shaper:
		_shaper.cancel()


func is_active() -> bool:
	return _shaper != null and _shaper.is_active()


func drain_per_second() -> float:
	return _shaper.drain_per_second() if _shaper else 0.0


func status_text() -> String:
	return _shaper.status_text() if _shaper else ""


func _concealable() -> Array[Node]:
	return _shaper.concealable() if _shaper else []


## The slabs standing now (tests).
func slabs() -> Array[ConjuredSlab]:
	return _shaper.slabs()
