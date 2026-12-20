class_name MeshBuilder
extends RefCounted
## Builds one merged, flat, upward-facing mesh from many axis-aligned rectangles.
## Merging keeps lane markings to a single draw call per material instead of
## one node per painted stripe.


## rects: Array of Rect2 where position = (x, z) corner and size = (x_len, z_len), in metres.
static func flat_quads(rects: Array[Rect2], y_m: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	for r: Rect2 in rects:
		var x0: float = r.position.x
		var z0: float = r.position.y
		var x1: float = r.end.x
		var z1: float = r.end.y
		var a := Vector3(x0, y_m, z0)
		var b := Vector3(x1, y_m, z0)
		var c := Vector3(x1, y_m, z1)
		var d := Vector3(x0, y_m, z1)
		# Godot treats clockwise winding (seen from above) as the front face.
		for v: Vector3 in [a, b, c, a, c, d]:
			st.add_vertex(v)
	return st.commit()


## Flat ribbons (constant width, upward facing) along polylines. Each path is an
## array of ground points (Vector2: x = X, y = Z) in metres; all ribbons are merged
## into one mesh. Use a material with culling disabled.
static func ribbons(paths: Array[PackedVector2Array], width_m: float, y_m: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	for path: PackedVector2Array in paths:
		var n: int = path.size()
		if n < 2:
			continue
		var left_pts: Array[Vector3] = []
		var right_pts: Array[Vector3] = []
		for i: int in n:
			var prev: Vector2 = path[maxi(i - 1, 0)]
			var next: Vector2 = path[mini(i + 1, n - 1)]
			var tangent: Vector2 = (next - prev).normalized()
			var normal := Vector2(-tangent.y, tangent.x) * (width_m * 0.5)
			left_pts.append(Vector3(path[i].x + normal.x, y_m, path[i].y + normal.y))
			right_pts.append(Vector3(path[i].x - normal.x, y_m, path[i].y - normal.y))
		for i: int in range(n - 1):
			for v: Vector3 in [left_pts[i], right_pts[i], right_pts[i + 1], left_pts[i], right_pts[i + 1], left_pts[i + 1]]:
				st.add_vertex(v)
	return st.commit()
