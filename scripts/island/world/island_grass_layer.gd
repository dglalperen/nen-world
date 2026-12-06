class_name IslandGrassLayer
extends GrassLayer
## A ring of GPU grass on the island: the valley's GrassLayer, with each
## chunk's bounds taken from the island's heights (the valley's would cull
## grass on the island's hills, which sit where the valley is flat).


func _chunk_aabb(corner: Vector2) -> AABB:
	var lo := INF
	var hi := -INF
	for sz in 3:
		for sx in 3:
			var h := IslandLayout.land_height(corner.x + sx * chunk_size * 0.5, corner.y + sz * chunk_size * 0.5)
			lo = minf(lo, h)
			hi = maxf(hi, h)
	return AABB(Vector3(-1.0, lo - 1.5, -1.0), Vector3(chunk_size + 2.0, hi - lo + 4.5, chunk_size + 2.0))
