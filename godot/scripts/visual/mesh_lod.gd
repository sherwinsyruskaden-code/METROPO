class_name MeshLod
extends RefCounted
## Makes a simpler copy of a generated mesh for distant instances. Godot's automatic level
## of detail works per MultiMesh, not per instance, so the views switch copies themselves.

## Keeps about `ratio` of the triangles of surface 0; other surfaces are copied unchanged.
static func reduced(mesh: ArrayMesh, ratio: float) -> ArrayMesh:
	var format: int = mesh.surface_get_format(0) & (Mesh.ARRAY_FLAG_USE_2D_VERTICES - 1) & ~Mesh.ARRAY_FORMAT_INDEX
	var tool := SurfaceTool.new()
	tool.create_from(mesh, 0)
	tool.index()
	var arrays: Array = tool.commit_to_arrays()
	var wanted: int = int((arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() * ratio)
	var work := ImporterMesh.new()
	work.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, null, "", format)
	work.generate_lods(60.0, 25.0, [])
	var best: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for i: int in work.get_surface_lod_count(0):
		var lod: PackedInt32Array = work.get_surface_lod_indices(0, i)
		if absi(lod.size() - wanted) < absi(best.size() - wanted):
			best = lod
	arrays[Mesh.ARRAY_INDEX] = best
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, format)
	out.surface_set_material(0, mesh.surface_get_material(0))
	for s: int in range(1, mesh.get_surface_count()):
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, mesh.surface_get_arrays(s), [], {}, mesh.surface_get_format(s) & (Mesh.ARRAY_FLAG_USE_2D_VERTICES - 1))
		out.surface_set_material(s, mesh.surface_get_material(s))
	return out


static func triangles(mesh: Mesh) -> int:
	var n: int = 0
	for s: int in mesh.get_surface_count():
		var a: Array = mesh.surface_get_arrays(s)
		n += (a[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3 if a[Mesh.ARRAY_INDEX] != null else (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	return n
