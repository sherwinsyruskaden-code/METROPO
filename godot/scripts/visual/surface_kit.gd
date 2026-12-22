class_name SurfaceKit
extends RefCounted
## Collects flat-shaded quads for static scenery and commits them as one mesh.
## Vertex data: UV in metres (or shader-specific), UV2 = (style, seed), COLOR = tint.

var color: Color = Color.WHITE
var style: Vector2 = Vector2.ZERO

var _pos: PackedVector3Array = PackedVector3Array()
var _nrm: PackedVector3Array = PackedVector3Array()
var _uv: PackedVector2Array = PackedVector2Array()
var _uv2: PackedVector2Array = PackedVector2Array()
var _col: PackedColorArray = PackedColorArray()


func is_empty() -> bool:
	return _pos.is_empty()


## a, b, c, d clockwise seen from the visible side; UVs in the same order.
func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2) -> void:
	var n: Vector3 = (c - a).cross(b - a)
	if n.length_squared() < 1e-12:
		n = (d - a).cross(c - a)
	n = n.normalized()
	_pos.append_array([a, b, c, a, c, d])
	_uv.append_array([ua, ub, uc, ua, uc, ud])
	for i: int in 6:
		_nrm.append(n)
		_uv2.append(style)
		_col.append(color)


func triangle_up(a: Vector3, b: Vector3, c: Vector3, ua: Vector2, ub: Vector2, uc: Vector2) -> void:
	if (c - a).cross(b - a).y < 0.0:
		triangle_up(a, c, b, ua, uc, ub)
		return
	_pos.append_array([a, b, c])
	_uv.append_array([ua, ub, uc])
	for i: int in 3:
		_nrm.append(Vector3.UP)
		_uv2.append(style)
		_col.append(color)


## Horizontal quad facing up. Points are ground coordinates (x, z) in any winding.
func ground(points: PackedVector2Array, y: float, uvs: PackedVector2Array = PackedVector2Array()) -> void:
	if uvs.is_empty():
		uvs = points
	var p: Array[Vector3] = []
	for q: Vector2 in points:
		p.append(Vector3(q.x, y, q.y))
	for i: int in range(1, points.size() - 1):
		triangle_up(p[0], p[i], p[i + 1], uvs[0], uvs[i], uvs[i + 1])


## Upright box on the ground plane rotated by `yaw`. `centre` is the middle of the base.
func box(centre: Vector3, size: Vector3, yaw: float = 0.0, with_top: bool = true, with_bottom: bool = false, plain: bool = false) -> void:
	var basis := Basis(Vector3.UP, yaw)
	var x: Vector3 = basis.x * size.x * 0.5
	var z: Vector3 = basis.z * size.z * 0.5
	var up := Vector3(0, size.y, 0)
	var corners: Array[Vector3] = [centre + x + z, centre + x - z, centre - x - z, centre - x + z]
	var widths: Array[float] = [size.z, size.x, size.z, size.x]
	var u: float = 0.0
	for i: int in 4:
		var a: Vector3 = corners[i]
		var b: Vector3 = corners[(i + 1) % 4]
		var w: float = widths[i]
		if plain:
			quad(a + up, b + up, b, a, Vector2(-1, -1), Vector2(-1, -1), Vector2(-1, -1), Vector2(-1, -1))
			continue
		quad(a + up, b + up, b, a, Vector2(u, size.y), Vector2(u + w, size.y), Vector2(u + w, 0), Vector2(u, 0))
		u += w
	if with_top:
		quad(corners[2] + up, corners[1] + up, corners[0] + up, corners[3] + up, Vector2(-1, -1), Vector2(-1, -1), Vector2(-1, -1), Vector2(-1, -1))
	if with_bottom:
		quad(corners[3], corners[0], corners[1], corners[2], Vector2(-1, -1), Vector2(-1, -1), Vector2(-1, -1), Vector2(-1, -1))


## Strip along `path` between two offsets to its right-hand side, at two heights.
## UV = (distance along the path, distance across).
func ribbon(path: PackedVector2Array, off0: float, y0: float, off1: float, y1: float) -> void:
	var n: int = path.size()
	var along: float = 0.0
	var prev_a := Vector3.ZERO
	var prev_b := Vector3.ZERO
	for i: int in n:
		var t: Vector2 = (path[mini(i + 1, n - 1)] - path[maxi(i - 1, 0)]).normalized()
		var right := Vector2(-t.y, t.x)
		var pa: Vector2 = path[i] + right * off0
		var pb: Vector2 = path[i] + right * off1
		var a := Vector3(pa.x, y0, pa.y)
		var b := Vector3(pb.x, y1, pb.y)
		if i > 0:
			var d: float = path[i].distance_to(path[i - 1])
			quad(prev_a, a, b, prev_b, Vector2(along, off0), Vector2(along + d, off0), Vector2(along + d, off1 + y1 - y0), Vector2(along, off1 + y1 - y0))
			along += d
		prev_a = a
		prev_b = b


func commit(material: Material = null) -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _pos
	arrays[Mesh.ARRAY_NORMAL] = _nrm
	arrays[Mesh.ARRAY_TEX_UV] = _uv
	arrays[Mesh.ARRAY_TEX_UV2] = _uv2
	arrays[Mesh.ARRAY_COLOR] = _col
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	if material != null:
		mesh.surface_set_material(0, material)
	return mesh


## Adds the mesh to `parent` as a named instance.
func attach(parent: Node3D, node_name: String, material: Material, shadows: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	if not is_empty():
		mi.mesh = commit(material)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi
