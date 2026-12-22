class_name MeshKit
extends RefCounted
## Collects triangles from simple solids and commits them as one mesh with smoothed
## normals (edges sharper than `crease_deg` stay hard). Winding is chosen automatically
## from the signed volume of each loft.
##
## Per-vertex data for the vehicle shader (assets/shaders/vehicle.gdshader):
##   UV.x = material id (see Mat), UV.y = lamp id (see Lamp)
##   CUSTOM0 = wheel pivot xyz and mode (0 = body, 1 = rolling wheel, 2 = rolling + steered)
##   CUSTOM1 = fixed tint (paint uses the instance colour instead)

enum Mat { PAINT, GLASS, PLASTIC, METAL, LAMP, RUBBER, TINT }
enum Lamp { NONE, HEAD, TAIL, LEFT, RIGHT, SIGN }

var mat: int = Mat.PAINT
var lamp: int = Lamp.NONE
var tint: Color = Color.WHITE
var pivot: Vector4 = Vector4.ZERO

var _pos: PackedVector3Array = PackedVector3Array()
var _face: PackedVector3Array = PackedVector3Array()
var _part: PackedInt32Array = PackedInt32Array()
var _uv: PackedVector2Array = PackedVector2Array()
var _col: PackedFloat32Array = PackedFloat32Array()
var _cus: PackedFloat32Array = PackedFloat32Array()
var _part_id: int = 0


func use(material: int, color: Color = Color.WHITE, lamp_id: int = Lamp.NONE) -> void:
	mat = material
	tint = color
	lamp = lamp_id


## Start a new smoothing group.
func part() -> void:
	_part_id += 1


## Vertices in clockwise order seen from the visible side (Godot's front face).
func tri(a: Vector3, b: Vector3, c: Vector3) -> void:
	var n: Vector3 = (c - a).cross(b - a)
	if n.length_squared() < 1e-14:
		return
	n = n.normalized()
	for p: Vector3 in [a, b, c]:
		_pos.append(p)
		_face.append(n)
		_part.append(_part_id)
		_uv.append(Vector2(mat, lamp))
		_col.append_array([tint.r, tint.g, tint.b, 1.0])
		_cus.append_array([pivot.x, pivot.y, pivot.z, pivot.w])


## Rings of equally many points; consecutive rings are joined, ends optionally closed.
## `inward` shows the inner side instead (dishes, housings).
func loft(rings: Array[PackedVector3Array], cap_start: bool = true, cap_end: bool = true, inward: bool = false) -> void:
	part()
	var tris := PackedVector3Array()
	var middle := Vector3.ZERO
	var centres: Array[Vector3] = []
	for r: PackedVector3Array in rings:
		var c := Vector3.ZERO
		for p: Vector3 in r:
			c += p
		centres.append(c / float(r.size()))
		middle += centres[-1] / float(rings.size())
	var n: int = rings[0].size()
	for i: int in rings.size() - 1:
		var a: PackedVector3Array = rings[i]
		var b: PackedVector3Array = rings[i + 1]
		for k: int in n:
			var j: int = (k + 1) % n
			tris.append_array([a[k], a[j], b[j], a[k], b[j], b[k]])
	for k: int in n:
		var j: int = (k + 1) % n
		if cap_start:
			tris.append_array([centres[0], rings[0][j], rings[0][k]])
		if cap_end:
			tris.append_array([centres[-1], rings[-1][k], rings[-1][j]])
	var volume: float = 0.0
	for i: int in range(0, tris.size(), 3):
		volume += (tris[i] - middle).dot((tris[i + 1] - middle).cross(tris[i + 2] - middle))
	var flip: bool = (volume > 0.0) != inward   # positive = counter-clockwise outside
	for i: int in range(0, tris.size(), 3):
		if flip:
			tri(tris[i], tris[i + 2], tris[i + 1])
		else:
			tri(tris[i], tris[i + 1], tris[i + 2])


func box(centre: Vector3, size: Vector3, bevel: float = 0.0) -> void:
	var h: Vector3 = size * 0.5
	if bevel <= 0.0:
		var a := PackedVector3Array([Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, h.y, -h.z), Vector3(-h.x, h.y, -h.z)])
		var rings: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]
		for p: Vector3 in a:
			rings[0].append(p + centre)
			rings[1].append(p + centre + Vector3(0, 0, size.z))
		loft(rings)
		return
	var out: Array[PackedVector3Array] = []
	for e: Array in [[-h.z, bevel], [-h.z + bevel, 0.0], [h.z - bevel, 0.0], [h.z, bevel]]:
		out.append(rounded_rect(centre + Vector3(0, 0, e[0]), h.x - float(e[1]), h.y - float(e[1]), bevel, 2))
	loft(out)


## Rounded rectangle in the XY plane.
static func rounded_rect(c: Vector3, hx: float, hy: float, r: float, steps: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	r = minf(r, minf(hx, hy))
	for q: int in 4:
		var sx: float = 1.0 if q == 0 or q == 3 else -1.0
		var sy: float = 1.0 if q < 2 else -1.0
		for i: int in steps + 1:
			var ang: float = (q + float(i) / steps) * PI * 0.5
			out.append(c + Vector3(sx * (hx - r) + cos(ang) * r, sy * (hy - r) + sin(ang) * r, 0.0))
	return out


func tube(a: Vector3, b: Vector3, ra: float, rb: float = -1.0, sides: int = 8) -> void:
	if rb < 0.0:
		rb = ra
	var axis: Vector3 = (b - a).normalized()
	var u: Vector3 = axis.cross(Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT).normalized()
	var w: Vector3 = axis.cross(u)
	var r0 := PackedVector3Array()
	var r1 := PackedVector3Array()
	for i: int in sides:
		var d: Vector3 = u * cos(TAU * i / sides) + w * sin(TAU * i / sides)
		r0.append(a + d * ra)
		r1.append(b + d * rb)
	loft([r0, r1])


func ellipsoid(c: Vector3, r: Vector3, rings: int = 6, sides: int = 10) -> void:
	var out: Array[PackedVector3Array] = []
	for i: int in rings + 1:
		var phi: float = lerpf(0.06, PI - 0.06, float(i) / rings)
		var ring := PackedVector3Array()
		for k: int in sides:
			var th: float = TAU * k / sides
			ring.append(c + Vector3(sin(phi) * cos(th) * r.x, cos(phi) * r.y, sin(phi) * sin(th) * r.z))
		out.append(ring)
	loft(out)


func triangle_count() -> int:
	return _pos.size() / 3


func commit(crease_deg: float = 38.0) -> ArrayMesh:
	var limit: float = cos(deg_to_rad(crease_deg))
	var groups: Dictionary = {}
	for i: int in _pos.size():
		var key := Vector4i(roundi(_pos[i].x * 2000.0), roundi(_pos[i].y * 2000.0), roundi(_pos[i].z * 2000.0), _part[i])
		if not groups.has(key):
			groups[key] = PackedInt32Array()
		(groups[key] as PackedInt32Array).append(i)
	var normals := PackedVector3Array()
	normals.resize(_pos.size())
	for key: Vector4i in groups:
		var g: PackedInt32Array = groups[key]
		for i: int in g:
			var n := Vector3.ZERO
			for j: int in g:
				if _face[i].dot(_face[j]) >= limit:
					n += _face[j]
			normals[i] = n.normalized()
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _pos
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = _uv
	arrays[Mesh.ARRAY_CUSTOM1] = _col
	arrays[Mesh.ARRAY_CUSTOM0] = _cus
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {},
			(Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT))
	return mesh
