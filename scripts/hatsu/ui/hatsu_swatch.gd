class_name HatsuSwatch
extends RefCounted
## A tiny living sample of what each aura property (HatsuParts.PROPERTIES)
## looks like, for the builder: a round inkstone window with a wisp of white
## aura in it, behaving as the property makes it behave. Plain drifts as
## soft smoke; elastic stretches and snaps back; adhesive sags and drips;
## edged is honed to a turning blade with a glint; electric crackles;
## heavy sinks, dense, and lands; mist thins to a drifting haze; barbed
## turns slowly, bristling with hooked thorns that catch and bead.
## Drawn with plain canvas calls so it costs nothing to show seven at once.
## The wisp takes the ability's colour (`aura`, from HatsuTint) so the
## builder shows each property as it will look; glints stay white-hot.

const STONE := Color(0.06, 0.065, 0.085)
const RIM := Color(0.3, 0.28, 0.26)
const AURA := Color(0.88, 0.94, 1.0)

## The colour of the swatch being drawn (draw() sets it for the helpers).
static var _aura := AURA


## Draws the swatch of `property` in a circle of `radius` round `centre`;
## `t` is the time in seconds, `seed` keeps neighbours out of step, `aura`
## the wisp's colour (the house white by default).
static func draw(ci: CanvasItem, centre: Vector2, radius: float, property: StringName, t: float, seed := 0.0,
		aura := AURA) -> void:
	_aura = Color(aura.r, aura.g, aura.b, 1.0) if aura.a > 0.0 else AURA
	ci.draw_circle(centre, radius, STONE, true, -1.0, true)
	var r := radius * 0.92
	match property:
		&"elastic": _elastic(ci, centre, r, t + seed)
		&"adhesive": _adhesive(ci, centre, r, t + seed)
		&"edged": _edged(ci, centre, r, t + seed)
		&"electric": _electric(ci, centre, r, t + seed)
		&"heavy": _heavy(ci, centre, r, t + seed)
		&"mist": _mist(ci, centre, r, t + seed)
		&"barbed": _barbed(ci, centre, r, t + seed)
		_: _plain(ci, centre, r, t + seed)
	ci.draw_arc(centre, radius, 0.0, TAU, 40, Color(RIM, 0.9), maxf(1.2, radius * 0.07), true)
	# A sheen on the stone.
	ci.draw_arc(centre, radius * 0.82, deg_to_rad(200), deg_to_rad(250), 10, Color(1, 1, 1, 0.08), maxf(1.0, radius * 0.06), true)


static func _blob(ci: CanvasItem, centre: Vector2, size: Vector2, alpha: float, wobble: float, t: float, points := 20) -> void:
	if size.x < 0.75 or size.y < 0.75 or alpha <= 0.004:
		return
	var poly := PackedVector2Array()
	for i in points:
		var a := TAU * i / points
		var w := 1.0 + sin(a * 3.0 + t * 2.3) * wobble + sin(a * 5.0 - t * 1.7) * wobble * 0.5
		poly.append(centre + Vector2(cos(a) * size.x, sin(a) * size.y) * w)
	ci.draw_colored_polygon(poly, Color(_aura, alpha))


static func _plain(ci: CanvasItem, c: Vector2, r: float, t: float) -> void:
	# Soft smoke breathing round a brighter core.
	for i in 5:
		var a := t * 0.5 + i * 1.3
		var at := c + Vector2(cos(a), sin(a * 1.3)) * r * 0.18
		_blob(ci, at, Vector2.ONE * r * (0.52 - i * 0.06), 0.14, 0.08, t + i)
	_blob(ci, c, Vector2.ONE * r * 0.26, 0.5, 0.05, t)
	# A wisp leaving the top.
	var k := fmod(t * 0.45, 1.0)
	_blob(ci, c + Vector2(sin(t * 1.7) * r * 0.15, -r * (0.25 + k * 0.5)), Vector2.ONE * r * 0.14 * (1.0 - k), 0.3 * (1.0 - k), 0.1, t)


static func _elastic(ci: CanvasItem, c: Vector2, r: float, t: float) -> void:
	# Pulled out sideways, then it snaps back past round and settles.
	var cycle := fmod(t, 2.2) / 2.2
	var stretch := 0.0
	if cycle < 0.45:
		stretch = smoothstep(0.0, 0.45, cycle)
	else:
		var k := (cycle - 0.45) / 0.55
		stretch = cos(k * 14.0) * exp(-k * 5.0)
	var sx := 0.42 + 0.34 * stretch
	var sy := 0.42 - 0.16 * stretch
	_blob(ci, c, Vector2(sx, sy) * r, 0.28, 0.03, t)
	_blob(ci, c, Vector2(sx, sy) * r * 0.6, 0.6, 0.02, t)
	# The two ends where it is held.
	for side: float in [-1.0, 1.0]:
		ci.draw_circle(c + Vector2(side * sx * r, 0.0), r * 0.06, Color(_aura, 0.8 * maxf(stretch, 0.0)), true, -1.0, true)


static func _adhesive(ci: CanvasItem, c: Vector2, r: float, t: float) -> void:
	# A sagging lump with strings of resin drawn down off it.
	var top := c + Vector2(0, -r * 0.22)
	_blob(ci, top, Vector2(0.46, 0.3) * r, 0.5, 0.06, t * 0.6)
	for i in 3:
		var x := (i - 1) * r * 0.26
		var k := fmod(t * 0.42 + i * 0.37, 1.0)
		var length := r * (0.18 + 0.55 * smoothstep(0.0, 0.85, k))
		var from := top + Vector2(x, r * 0.18)
		var neck := maxf(0.8, r * 0.07 * (1.0 - k * 0.7))
		ci.draw_line(from, from + Vector2(0, length), Color(_aura, 0.55), neck, true)
		var drop := r * 0.08 * (0.7 + 0.5 * k)
		ci.draw_circle(from + Vector2(0, length), drop, Color(_aura, 0.75 * (1.0 - smoothstep(0.85, 1.0, k))), true, -1.0, true)


static func _edged(ci: CanvasItem, c: Vector2, r: float, t: float) -> void:
	# A thin crescent blade turning slowly; a glint runs along its edge.
	var spin := t * 0.8
	var outer := PackedVector2Array()
	var inner := PackedVector2Array()
	for i in 17:
		var a := spin + PI * 0.15 + PI * 0.7 * i / 16.0
		var dir := Vector2(cos(a), sin(a))
		outer.append(c + dir * r * 0.62)
		# The inner edge bows inward (radially, so the outline never crosses
		# itself); the tips are shared with the outer edge, not repeated.
		if i > 0 and i < 16:
			inner.append(c + dir * r * (0.62 - 0.22 * sin(PI * i / 16.0)))
	var poly := outer.duplicate()
	inner.reverse()
	poly.append_array(inner)
	ci.draw_colored_polygon(poly, Color(_aura, 0.55))
	ci.draw_polyline(outer, Color(_aura, 0.95), maxf(1.0, r * 0.05), true)
	var g := fmod(t * 0.9, 1.0)
	var ga := spin + PI * 0.15 + PI * 0.7 * g
	ci.draw_circle(c + Vector2(cos(ga), sin(ga)) * r * 0.62, r * 0.09, Color(1, 1, 1, 0.9 * sin(g * PI)), true, -1.0, true)


static func _electric(ci: CanvasItem, c: Vector2, r: float, t: float) -> void:
	_blob(ci, c, Vector2.ONE * r * 0.22, 0.55, 0.12, t * 3.0)
	# Arcs re-struck a dozen times a second.
	var frame := int(t * 12.0)
	var rng := RandomNumberGenerator.new()
	for arc in 3:
		rng.seed = frame * 7 + arc * 131
		var a := rng.randf() * TAU
		var to := c + Vector2(cos(a), sin(a)) * r * (0.6 + rng.randf() * 0.3)
		var points := PackedVector2Array([c])
		for i in range(1, 6):
			var k := i / 5.0
			var side := Vector2(-sin(a), cos(a)) * (rng.randf() - 0.5) * r * 0.3 * (1.0 - absf(k - 0.5))
			points.append(c.lerp(to, k) + side)
		ci.draw_polyline(points, Color(_aura, 0.35), maxf(2.0, r * 0.12), true)
		ci.draw_polyline(points, Color(1, 1, 1, 0.95), maxf(1.0, r * 0.04), true)


static func _heavy(ci: CanvasItem, c: Vector2, r: float, t: float) -> void:
	# Dense and low: it sinks, lands with a squash, and a ring of dust spreads.
	var cycle := fmod(t, 2.0) / 2.0
	var fall := smoothstep(0.0, 0.5, cycle)
	var y := lerpf(-r * 0.35, r * 0.3, fall * fall)
	var squash := 0.0
	if cycle > 0.5:
		var k := (cycle - 0.5) / 0.5
		squash = sin(k * PI) * exp(-k * 2.0) * 0.35
	var size := Vector2(0.3 * (1.0 + squash), 0.3 * (1.0 - squash)) * r
	ci.draw_line(c + Vector2(-r * 0.7, r * 0.62), c + Vector2(r * 0.7, r * 0.62), Color(_aura, 0.18), maxf(1.0, r * 0.04), true)
	_blob(ci, c + Vector2(0, y), size * 1.25, 0.25, 0.02, t)
	_blob(ci, c + Vector2(0, y), size, 0.9, 0.015, t)
	if cycle > 0.5:
		var k := (cycle - 0.5) / 0.5
		ci.draw_arc(c + Vector2(0, r * 0.6), r * (0.2 + k * 0.5), PI, TAU, 16, Color(_aura, 0.35 * (1.0 - k)), maxf(1.0, r * 0.05), true)


static func _mist(ci: CanvasItem, c: Vector2, r: float, t: float) -> void:
	# A haze of faint motes drifting across, hard to make out.
	for i in 18:
		var phase := fmod(t * (0.06 + 0.02 * (i % 4)) + i * 0.137, 1.0)
		var x := lerpf(-0.8, 0.8, phase)
		var y := sin(i * 2.17 + t * 0.4) * 0.45
		var at := c + Vector2(x, y) * r
		if at.distance_to(c) > r * 0.9:
			continue
		var alpha := 0.18 * sin(phase * PI)
		ci.draw_circle(at, r * (0.12 + 0.06 * sin(i + t)), Color(_aura, alpha), true, -1.0, true)


static func _barbed(ci: CanvasItem, c: Vector2, r: float, t: float) -> void:
	# A slow knot of aura with hooked thorns; now and then a thorn beads.
	var spin := t * 0.35
	_blob(ci, c, Vector2.ONE * r * 0.3, 0.22, 0.06, t)
	_blob(ci, c, Vector2.ONE * r * 0.2, 0.7, 0.04, t)
	var width := maxf(1.0, r * 0.045)
	for i in 6:
		var a := spin + TAU * i / 6.0
		var dir := Vector2(cos(a), sin(a))
		var side := Vector2(-dir.y, dir.x)
		var base := c + dir * r * 0.2
		var tip := c + dir * r * 0.62
		# The shaft, then the hook curling back against the turn.
		ci.draw_line(base, tip, Color(_aura, 0.85), width, true)
		var hook := PackedVector2Array()
		for k in 5:
			var u := k / 4.0
			hook.append(tip + (-dir * 0.16 * u + side * 0.11 * sin(u * PI * 0.9)) * r)
		ci.draw_polyline(hook, Color(_aura, 0.85), width, true)
		# A bead of drawn aura gathers on the hook and falls away.
		var k := fmod(t * 0.5 + i * 0.37, 1.0)
		if k > 0.6:
			var drop := hook[4] + Vector2(0, (k - 0.6) * r * 0.5)
			ci.draw_circle(drop, r * 0.05, Color(_aura, 0.8 * (1.0 - k) / 0.4), true, -1.0, true)
