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
