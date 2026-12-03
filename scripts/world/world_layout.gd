class_name WorldLayout
## The shape of the training valley, shared by everything that builds or
## dresses the world (ground, vegetation, architecture), so they agree on
## where the land is and what must stay clear.
##
## The valley floor is exactly flat at y = 0 out to VALLEY_RADIUS: every
## gameplay structure and every test route lives there. Past it the land
## rises through foothills into a ring of mountains, which closes the view.
## Top view, -Z is "north":
##   north (z < -20)   ledge walls, then the climb into the high side
##   east  (x > 6)     ramps; training ground (dojo) to the south-east
##   west  (x < -5)    jump platforms, props yard
##   south (z ≈ 22)    the long wall with the hidden message
##   centre            spawn; the divination glass at (-3.5, 0, 4)

## Flat valley floor (y = 0) within this distance of the origin.
const VALLEY_RADIUS := 52.0
## Foothills from the valley edge up to here...
const FOOTHILL_RADIUS := 110.0
## ...then mountains out to the edge of the world.
const WORLD_RADIUS := 320.0
const FOOTHILL_HEIGHT := 14.0
const MOUNTAIN_HEIGHT := 120.0

## Gameplay footprints on the XZ plane (Rect2 of x, z), each with the
## structures on it. Nothing solid may be added inside these, and scatter
## (grass, stones, trees) keeps off them.
const FOOTPRINTS := {
	"spawn": Rect2(-3.0, -3.0, 6.0, 6.0),
	"stairs": Rect2(-2.6, -15.6, 8.2, 8.0),
	"ramps": Rect2(7.0, -16.0, 14.5, 12.5),
	"platforms": Rect2(-8.6, -17.4, 3.2, 16.0),
	"props": Rect2(-21.0, -11.5, 11.5, 16.5),
	"ledge_walls": Rect2(-6.8, -24.5, 14.1, 3.0),
	"training_ground": Rect2(7.5, 4.5, 11.0, 11.0),
	"divination": Rect2(-5.0, 2.5, 3.0, 3.0),
	"south_wall": Rect2(-10.5, 21.0, 21.0, 2.0),
	"secret_trail": Rect2(-11.5, 6.5, 8.0, 7.5),
	# The dojo pavilion's paving and drip edge, and the gateway to the south.
	"dojo": Rect2(5.0, 2.0, 16.0, 16.0),
	"gateway": Rect2(-2.5, 26.5, 5.0, 3.0),
}
## Distance of the ring of twelve landmark pillars from the origin.
const LANDMARK_RING := 45.0
## Open ground: no trees inside this radius (the arena stays readable).
const TREE_FREE_RADIUS := 34.0

static var _noise: FastNoiseLite
static var _crag_noise: FastNoiseLite
static var _range_noise: FastNoiseLite

## Beyond the foothills the ring of mountains is lower towards the west-south-
## west, where the late sun shines in through a pass: its direction on the XZ
## plane (radians, atan2(z, x)) and angular half-width.
const _PASS_ANGLE := 2.62
const _PASS_WIDTH := 0.5
## The far range, out past the world's edge: tall hazy peaks seen from the
## valley above and behind the nearer mountains. Visual only.
const _RANGE_START := 330.0
const _RANGE_FULL := 900.0
const _RANGE_HEIGHT := 360.0


## Ground height at (x, z). Exactly 0 on the valley floor.
static func height_at(x: float, z: float) -> float:
	var r := Vector2(x, z).length()
	if r <= VALLEY_RADIUS:
		return 0.0
	var n := _get_noise()
	# Foothills: a smooth rise with rolling noise, faded in from the edge.
	var t := clampf((r - VALLEY_RADIUS) / (FOOTHILL_RADIUS - VALLEY_RADIUS), 0.0, 1.0)
	var rise := smoothstep(0.0, 1.0, t)
	var rolling := 0.5 + 0.5 * n.get_noise_2d(x * 0.6, z * 0.6)
	var h := FOOTHILL_HEIGHT * rise * (0.55 + 0.9 * rolling)
	if r <= FOOTHILL_RADIUS * 0.8:
		return h
	# Mountains beyond the foothills: ridged peaks, varying around the ring.
	var m := clampf((r - FOOTHILL_RADIUS * 0.8) / (WORLD_RADIUS * 0.6 - FOOTHILL_RADIUS * 0.8), 0.0, 1.0)
	var ridge := 1.0 - absf(n.get_noise_2d(x * 0.25 + 400.0, z * 0.25 - 200.0))
	ridge *= ridge
	var angle := atan2(z, x)
	var around := 0.6 + 0.4 * n.get_noise_1d(angle * 40.0)
	var massif := MOUNTAIN_HEIGHT * smoothstep(0.0, 1.0, m) * ridge * around
	if r <= FOOTHILL_RADIUS:
		return h + massif
	# Past the foothills (nothing below changes the land within them): the
	# pass, craggy ridges and gullies, and the far range.
	var beyond := smoothstep(FOOTHILL_RADIUS, FOOTHILL_RADIUS + 60.0, r)
	var off := absf(wrapf(angle - _PASS_ANGLE, -PI, PI)) / _PASS_WIDTH
	var pass_mask := exp(-off * off)
	massif *= (1.0 - 0.7 * pass_mask * beyond) * (1.0 - 0.3 * smoothstep(FOOTHILL_RADIUS, 200.0, r))
	var crags := _crag_noise.get_noise_2d(x, z)
	h += massif * (1.0 + 0.35 * crags * beyond) + 16.0 * beyond * (crags + 0.3) * (0.3 + 0.7 * ridge)
	if r > _RANGE_START:
		var far := smoothstep(_RANGE_START, _RANGE_FULL, r)
		var peaks := 1.0 - absf(_range_noise.get_noise_2d(x, z))
		peaks = peaks * peaks * (3.0 - 2.0 * peaks)
		var range_h := _RANGE_HEIGHT * far * (0.25 + 0.75 * peaks) * (1.0 - 0.65 * pass_mask)
		h += range_h * (1.0 + 0.1 * _crag_noise.get_noise_2d(x * 0.3 + 900.0, z * 0.3))
	return h


## Ground normal at (x, z), from the height field.
static func normal_at(x: float, z: float, step := 0.5) -> Vector3:
	var dx := height_at(x + step, z) - height_at(x - step, z)
	var dz := height_at(x, z + step) - height_at(x, z - step)
	return Vector3(-dx, 2.0 * step, -dz).normalized()


## True if (x, z) is within `margin` metres of a gameplay footprint, a
## landmark pillar or the long south wall: keep scatter and new solids off it.
static func blocked(x: float, z: float, margin := 0.0) -> bool:
	for rect: Rect2 in FOOTPRINTS.values():
		if rect.grow(margin).has_point(Vector2(x, z)):
			return true
	var r := Vector2(x, z).length()
	if absf(r - LANDMARK_RING) < 1.2 + margin:
		var angle := atan2(z, x)
		var nearest := roundf(angle / (TAU / 12.0)) * (TAU / 12.0)
		if Vector2(cos(nearest), sin(nearest)).distance_to(Vector2(x, z) / r) * r < 1.2 + margin:
			return true
	return false


## 0..1 how "trodden" the ground is at (x, z): 1 on the paths between the
## spawn and each area, fading out over a couple of metres. Use it for worn
## earth in the ground material and to thin grass.
static func path_amount(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var best := INF
	for target: Vector2 in PATH_ENDS:
		best = minf(best, _segment_distance(p, Vector2.ZERO, target))
	return 1.0 - smoothstep(0.8, 2.6, best)


## Paths run from the spawn to these points (x, z).
const PATH_ENDS := [
	Vector2(1.0, -8.0), Vector2(12.0, -4.0), Vector2(-7.0, -2.0), Vector2(-14.0, -2.0),
	Vector2(0.0, -21.0), Vector2(10.0, 6.0), Vector2(-3.5, 2.5), Vector2(0.0, 20.0),
]


static func _segment_distance(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	return p.distance_to(a + ab * t)


static func _get_noise() -> FastNoiseLite:
	if _noise == null:
		_noise = FastNoiseLite.new()
		_noise.seed = 1987
		_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		_noise.frequency = 0.012
		_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
		_noise.fractal_octaves = 4
		# Sharp ridges and gullies on the mountains.
		_crag_noise = FastNoiseLite.new()
		_crag_noise.seed = 2311
		_crag_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		_crag_noise.frequency = 0.011
		_crag_noise.fractal_type = FastNoiseLite.FRACTAL_RIDGED
		_crag_noise.fractal_octaves = 5
		_crag_noise.fractal_gain = 0.45
		# The far range's peaks.
		_range_noise = FastNoiseLite.new()
		_range_noise.seed = 77
		_range_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		_range_noise.frequency = 0.0019
		_range_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
		_range_noise.fractal_octaves = 4
		_range_noise.fractal_gain = 0.42
	return _noise
