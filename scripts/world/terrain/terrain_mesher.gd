extends RefCounted
## Builds the visible land from WorldLayout.height_at as a static quadtree of
## square chunks: 32 m chunks at 1 m resolution around the playable valley,
## doubling in size (and halving in resolution) with distance, out to the
## edge of the world. Every chunk has the same 32 x 32 cells, so its vertex
## step is size / 32. Where a chunk borders a coarser one, its edge vertices
## follow the coarser edge so there are no cracks between levels of detail.

## Half the side of the whole terrain square, centred on the origin.
const ROOT_HALF := 1024.0
## Cells along a chunk side.
const CELLS := 32
## Smallest chunk (1 m cells).
const MIN_CHUNK := 32.0
## Distance from the origin the player can roam (plus a margin), from which
## detail falls off.
const PLAY_RADIUS := 40.0
## A node splits while it is closer to the playable area than this many
## times its own size.
const SPLIT_FACTOR := 1.0


## All leaf chunks as Rect2(x, z, size, size).
static func leaves() -> Array[Rect2]:
	var out: Array[Rect2] = []
	_collect(Vector2(-ROOT_HALF, -ROOT_HALF), ROOT_HALF * 2.0, out)
	return out


static func _collect(origin: Vector2, size: float, out: Array[Rect2]) -> void:
	if _should_split(origin, size):
		var half := size * 0.5
		for i in 4:
			_collect(origin + Vector2(i % 2, i / 2) * half, half, out)
	else:
		out.append(Rect2(origin, Vector2(size, size)))


static func _should_split(origin: Vector2, size: float) -> bool:
	if size <= MIN_CHUNK:
		return false
	var nearest := Vector2(clampf(0.0, origin.x, origin.x + size), clampf(0.0, origin.y, origin.y + size))
	return maxf(nearest.length() - PLAY_RADIUS, 0.0) < size * SPLIT_FACTOR


## Size of the leaf chunk containing p (0 outside the terrain).
static func leaf_size_at(p: Vector2) -> float:
	if absf(p.x) >= ROOT_HALF or absf(p.y) >= ROOT_HALF:
		return 0.0
	var origin := Vector2(-ROOT_HALF, -ROOT_HALF)
	var size := ROOT_HALF * 2.0
	while _should_split(origin, size):
		size *= 0.5
		origin += Vector2(floorf((p.x - origin.x) / size), floorf((p.y - origin.y) / size)).clampf(0.0, 1.0) * size
	return size


## Surface arrays (vertices, normals, indices) of one chunk. Safe to call
## from worker threads.
static func build_arrays(rect: Rect2) -> Array:
	var size := rect.size.x
	var step := size / CELLS
	var x0 := rect.position.x
	var z0 := rect.position.y
	# Steps of the neighbours across each edge: west, east, north, south.
	var mid := size * 0.5
	var edge_steps := [
		leaf_size_at(Vector2(x0 - 0.5, z0 + mid)) / CELLS,
		leaf_size_at(Vector2(x0 + size + 0.5, z0 + mid)) / CELLS,
		leaf_size_at(Vector2(x0 + mid, z0 - 0.5)) / CELLS,
		leaf_size_at(Vector2(x0 + mid, z0 + size + 0.5)) / CELLS,
	]
	# Heights on a grid with a one-cell border, for normals.
	var n := CELLS + 3
	var heights := PackedFloat32Array()
	heights.resize(n * n)
	for j in n:
		var z := z0 + (j - 1) * step
		for i in n:
			heights[j * n + i] = WorldLayout.height_at(x0 + (i - 1) * step, z)
	# Stitch edges that border coarser chunks: their vertices in between the
	# coarse ones lie on the straight coarse edge.
	for e in 4:
		var coarse: float = edge_steps[e]
		if coarse <= step * 1.01:
			continue
		var ratio := roundi(coarse / step)
		for k in CELLS + 1:
			var r := k % ratio
			if r == 0:
				continue
			var a := k - r
			var b := a + ratio
			var t := float(r) / ratio
			var ia := _edge_index(e, a, n)
			var ib := _edge_index(e, b, n)
			heights[_edge_index(e, k, n)] = lerpf(heights[ia], heights[ib], t)

	var vcount := (CELLS + 1) * (CELLS + 1)
	var vertices := PackedVector3Array()
	vertices.resize(vcount)
	var normals := PackedVector3Array()
	normals.resize(vcount)
	for j in CELLS + 1:
		for i in CELLS + 1:
			var c := (j + 1) * n + (i + 1)
			var v := j * (CELLS + 1) + i
			vertices[v] = Vector3(x0 + i * step, heights[c], z0 + j * step)
			var dx := heights[c + 1] - heights[c - 1]
			var dz := heights[c + n] - heights[c - n]
			normals[v] = Vector3(-dx, 2.0 * step, -dz).normalized()
	var indices := PackedInt32Array()
	indices.resize(CELLS * CELLS * 6)
	var w := CELLS + 1
	var k := 0
	for j in CELLS:
		for i in CELLS:
			var a := j * w + i
			var b := a + 1
			var c := a + w
			var d := c + 1
			# Split each quad along the diagonal that follows the surface best.
			if absf(vertices[a].y - vertices[d].y) <= absf(vertices[b].y - vertices[c].y):
				indices[k] = a; indices[k + 1] = b; indices[k + 2] = d
				indices[k + 3] = a; indices[k + 4] = d; indices[k + 5] = c
			else:
				indices[k] = a; indices[k + 1] = b; indices[k + 2] = c
				indices[k + 3] = b; indices[k + 4] = d; indices[k + 5] = c
			k += 6
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays


## Index into the bordered height grid of vertex k along edge e.
static func _edge_index(e: int, k: int, n: int) -> int:
	match e:
		0: return (k + 1) * n + 1
		1: return (k + 1) * n + (CELLS + 1)
		2: return n + (k + 1)
		_: return (CELLS + 1) * n + (k + 1)
