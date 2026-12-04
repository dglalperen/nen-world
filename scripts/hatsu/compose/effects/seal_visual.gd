extends NenEffectVisual
## SEALED: the shroud is crushed in onto the body (a shell of smoke collapsing
## inward) and the nodes are stitched shut: small tight rings, each crossed by
## a bar, on the brow, throat, heart, navel and palms. The body's own aura
## goes dark (Zetsu, forced through its AuraState).

const NODES := [Vector3(0, 1.64, 0.1), Vector3(0, 1.42, 0.11), Vector3(0, 1.24, 0.15),
	Vector3(0, 1.0, 0.15), Vector3(0.36, 0.92, 0.1), Vector3(-0.36, 0.92, 0.1)]

var _mesh := ImmediateMesh.new()
var _material: ShaderMaterial
var _shell: MeshInstance3D
var _collapse := 0.0


func _build() -> void:
	fade_in = 0.4
	fade_out = 0.6
	_material = NenFx.material(&"strand", tint, {&"energy": 2.0, &"core_width": 0.35, &"smoke": 0.4})
	NenFx.ribbon_view(self, _mesh)
	var sphere := SphereMesh.new()
	sphere.radius = 0.5
	sphere.height = 1.0
	sphere.radial_segments = 24
	sphere.rings = 12
	_shell = NenFx.shell(self, tint, sphere, {&"alpha": 0.0, &"energy": 2.0, &"rim_power": 1.6, &"face": 0.12, &"scroll": -1.2})
	_shell.position.y = height * 0.6


func refresh(strength_: float) -> void:
	super.refresh(strength_)
	_collapse = 0.0


func _animate(delta: float) -> void:
	# The collapse: wide and bright to tight and gone in half a second.
	_collapse = minf(1.0, _collapse + delta / 0.5)
	var c := ease(_collapse, 0.4)
	var size := lerpf(maxf(height, 0.6) * 1.25, maxf(radius * 2.0, 0.3), c)
	_shell.scale = Vector3(size * 0.75, size, size * 0.75)
	_shell.material_override.set_shader_parameter(&"alpha", (1.0 - c) * 0.9 * minf(shown * 3.0, 1.0))
	_shell.visible = _collapse < 1.0
	_mesh.clear_surfaces()
	if shown < 0.01 or not NenTarget.is_person(target):
		return
	var eye := NenFx.eye(self)
	var b := facing_basis()
	var feet := global_position
	var a := shown * smoothstep(0.3, 0.8, _collapse) * (0.7 + 0.3 * sin(age * 2.0))
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _material)
	for n: Vector3 in NODES:
		var at := feet + b * Vector3(n.x, at_height(n.y), n.z * radius / 0.27)
		var r := 0.04
		var ring := PackedVector3Array()
		for k in 13:
			var ang := k / 12.0 * TAU
			ring.append(at + (b.x * cos(ang) + Vector3.UP * sin(ang)) * r)
		NenFx.ribbon(_mesh, ring, eye, 0.008, a, 0.0, n.y)
		# The stitch across it, turning slowly as if being tightened.
		var turn := age * 0.6 + n.y * 5.0
		var bar := (b.x * cos(turn) + Vector3.UP * sin(turn)) * r * 1.5
		NenFx.ribbon(_mesh, PackedVector3Array([at - bar, at, at + bar]), eye, 0.007, a, 0.0, n.y + 1.0)
	_mesh.surface_end()
