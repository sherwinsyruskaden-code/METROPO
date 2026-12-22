class_name VehicleMeshes
extends RefCounted
## Procedural vehicle models, one mesh per simulation vehicle type. Origin: ground level,
## centre of the vehicle; the front points along -Z. Every mesh is built to the length and
## width the simulation uses, so what is drawn is what the engine simulates.

const K := MeshKit.Mat
const L := MeshKit.Lamp
const DARK := Color(0.03, 0.03, 0.035)

const PAINTS: Array[Color] = [
	Color(0.80, 0.81, 0.82), Color(0.80, 0.81, 0.82), Color(0.035, 0.037, 0.042), Color(0.10, 0.105, 0.115),
	Color(0.34, 0.35, 0.37), Color(0.45, 0.47, 0.49), Color(0.42, 0.025, 0.02), Color(0.03, 0.09, 0.27),
	Color(0.05, 0.17, 0.36), Color(0.05, 0.12, 0.09), Color(0.40, 0.33, 0.24), Color(0.55, 0.16, 0.03)]

## Side-view profile of the passenger cars, as fractions of length (0 = front) and metres.
## hood/deck: height of the bodywork at the cabin's front and back. ws/roof/rear: z where
## the windscreen starts, the roof starts, the roof ends and the rear window ends.
const CARS: Dictionary = {
	"sedan": {"h": 1.45, "nose": 0.68, "hood": 0.94, "belt": 0.98, "deck": 1.03, "tail": 0.98, "ws": 0.27, "r0": 0.45, "r1": 0.68, "rw": 0.86, "ground": 0.18, "wheel": 0.33, "ax0": 0.19, "ax1": 0.79, "cx": 0.92},
	"hatchback": {"h": 1.50, "nose": 0.70, "hood": 0.96, "belt": 1.00, "deck": 1.05, "tail": 1.03, "ws": 0.25, "r0": 0.43, "r1": 0.82, "rw": 0.955, "ground": 0.18, "wheel": 0.32, "ax0": 0.19, "ax1": 0.82, "cx": 0.92},
	"suv": {"h": 1.72, "nose": 0.86, "hood": 1.12, "belt": 1.15, "deck": 1.19, "tail": 1.17, "ws": 0.27, "r0": 0.41, "r1": 0.86, "rw": 0.955, "ground": 0.25, "wheel": 0.38, "ax0": 0.19, "ax1": 0.80, "cx": 0.92},
	"van": {"h": 2.05, "nose": 0.88, "hood": 1.20, "belt": 1.22, "deck": 1.24, "tail": 1.24, "ws": 0.13, "r0": 0.28, "r1": 0.955, "rw": 0.985, "ground": 0.24, "wheel": 0.34, "ax0": 0.16, "ax1": 0.80, "cx": 0.95},
}


static func paint_for(type: String, id: int) -> Color:
	match type:
		"taxi":
			return Color(0.86, 0.52, 0.02)
		"bus":
			return [Color(0.52, 0.03, 0.03), Color(0.03, 0.17, 0.38), Color(0.04, 0.26, 0.16)][id % 3]
		"truck":
			return [Color(0.78, 0.79, 0.8), Color(0.04, 0.12, 0.33), Color(0.48, 0.05, 0.03), Color(0.08, 0.22, 0.12)][id % 4]
		"van":
			return [Color(0.8, 0.81, 0.82), Color(0.8, 0.81, 0.82), Color(0.09, 0.1, 0.11), Color(0.05, 0.13, 0.3)][id % 4]
	return PAINTS[(id * 7 + 3) % PAINTS.size()]


## `spec`: vehicle type entry of the simulation config (length_m, width_m).
static func build(type: String, length_m: float, width_m: float) -> ArrayMesh:
	var k := MeshKit.new()
	match type:
		"bus":
			_bus(k, length_m, width_m)
		"truck":
			_truck(k, length_m, width_m)
		"motorcycle":
			_two_wheeler(k, length_m, width_m, false)
		"scooter":
			_two_wheeler(k, length_m, width_m, true)
		_:
			_car(k, length_m, width_m, CARS.get("sedan" if type == "taxi" else type, CARS["sedan"]), type)
	return k.commit()


## Wheel radius (m), needed to turn travelled distance into wheel rotation.
static func wheel_radius(type: String) -> float:
	if CARS.has(type):
		return CARS[type]["wheel"]
	return {"bus": 0.48, "truck": 0.48, "motorcycle": 0.31, "scooter": 0.25}.get(type, 0.33)


## Distance between the axles as a fraction of the length (front, rear), for steering.
static func wheelbase(type: String, length_m: float) -> float:
	if CARS.has(type):
		return (CARS[type]["ax1"] - CARS[type]["ax0"]) * length_m
	return length_m * {"bus": 0.5, "truck": 0.56, "motorcycle": 0.65, "scooter": 0.68}.get(type, 0.6)


static func _smooth(points: Array, x: float) -> float:
	for i: int in range(1, points.size()):
		if x <= points[i][0]:
			var t: float = (x - points[i - 1][0]) / maxf(points[i][0] - points[i - 1][0], 1e-6)
			t = t * t * (3.0 - 2.0 * t)
			return lerpf(points[i - 1][1], points[i][1], clampf(t, 0.0, 1.0))
	return points[-1][1]


# ---------------------------------------------------------------------- passenger cars

static func _car(k: MeshKit, len_m: float, wid: float, c: Dictionary, type: String) -> void:
	var hw: float = wid * 0.5
	var r: float = c["wheel"]
	var arch: float = r + 0.055
	var ax: Array[float] = [float(c["ax0"]) * len_m, float(c["ax1"]) * len_m]
	var top: Array = [[0.0, float(c["nose"]) - 0.10], [0.03, c["nose"]], [0.13, lerpf(c["nose"], c["hood"], 0.62)], [c["ws"], c["hood"]],
			[0.5, c["belt"]], [c["rw"], c["deck"]], [0.97, c["tail"]], [1.0, float(c["tail"]) - 0.10]]
	var plan: Array = [[0.0, 0.74], [0.025, 0.86], [0.09, 0.965], [0.22, 1.0], [0.80, 1.0], [0.93, 0.965], [0.98, 0.89], [1.0, 0.80]]
	# stations: regular, denser around the wheel arches and at both ends
	var zs: Array[float] = [0.0, 0.012, 0.03, 0.055, 0.09]
	for i: int in 13:
		zs.append(0.12 + 0.065 * i)
	zs.append_array([0.945, 0.97, 0.988, 1.0])
	for a: float in ax:
		for i: int in 13:
			zs.append((a + arch * -cos(PI * i / 12.0)) / len_m)
		zs.append((a - arch - 0.004) / len_m)
		zs.append((a + arch + 0.004) / len_m)
	zs.sort()
	var rings: Array[PackedVector3Array] = []
	for f: float in zs:
		var z: float = f * len_m
		var yt: float = _smooth(top, f)
		var w: float = hw * _smooth(plan, f)
		var yb: float = float(c["ground"]) + 0.10 * pow(maxf(0.0, absf(f - 0.5) - 0.42) / 0.08, 2.0)
		for a: float in ax:
			var dz: float = absf(z - a)
			if dz < arch:
				yb = maxf(yb, r + sqrt(arch * arch - dz * dz))
		yb = minf(yb, yt - 0.10)
		var shoulder: float = lerpf(yb, yt, 0.90) if yb > yt - 0.25 else yt - 0.10
		var crease: float = clampf(0.62 * yt, yb + 0.01, shoulder - 0.01)
		var right: Array[Vector2] = [Vector2(w * 0.60, yb), Vector2(w * 0.955, yb), Vector2(w * 0.985, lerpf(yb, crease, 0.35)),
				Vector2(w, crease), Vector2(w * 0.975, shoulder), Vector2(w * 0.90, yt - 0.02), Vector2(w * 0.60, yt + 0.015), Vector2(0.0, yt + 0.03)]
		var ring := PackedVector3Array()
		for p: Vector2 in right:
			ring.append(Vector3(p.x, p.y, z - len_m * 0.5))
		for i: int in range(right.size() - 2, -1, -1):
			ring.append(Vector3(-right[i].x, right[i].y, z - len_m * 0.5))
		rings.append(ring)
	k.use(K.PAINT)
	k.loft(rings)
	_cabin(k, len_m, hw, c, type)
	# dark underbody fills the space between the wheels
	k.use(K.PLASTIC, DARK)
	k.box(Vector3(0, 0.40, 0), Vector3(wid * 0.64, 0.42, len_m * 0.90))
	for sx: float in [-1.0, 1.0]:   # sills
		k.box(Vector3(sx * hw * 0.955, float(c["ground"]) + 0.035, (ax[0] + ax[1] - len_m) * 0.5), Vector3(0.07, 0.10, ax[1] - ax[0] - 2.0 * arch - 0.03), 0.015)
	_car_details(k, len_m, hw, c, top, plan)
	for a: int in 2:
		for sx: float in [-1.0, 1.0]:
			_wheel(k, Vector3(sx * (hw - 0.115), r, ax[a] - len_m * 0.5), r, 0.215, sx, a == 0)
	if type == "taxi":
		k.use(K.LAMP, Color.WHITE, L.SIGN)
		k.box(Vector3(0, float(c["h"]) + 0.10, -0.05), Vector3(0.52, 0.17, 0.20), 0.03)
		k.use(K.TINT, Color(0.02, 0.02, 0.02))
		for i: int in 12:   # checker band along the doors
			for sx: float in [-1.0, 1.0]:
				k.box(Vector3(sx * (hw * 0.995), 0.66 + 0.05 * (i % 2), -0.55 + i * 0.13), Vector3(0.012, 0.05, 0.13))


static func _cabin(k: MeshKit, len_m: float, hw: float, c: Dictionary, type: String) -> void:
	var h: float = c["h"]
	var z0: float = -len_m * 0.5
	var ws: float = float(c["ws"]) * len_m + z0
	var r0: float = float(c["r0"]) * len_m + z0
	var r1: float = float(c["r1"]) * len_m + z0
	var rw: float = float(c["rw"]) * len_m + z0
	var base: float = minf(float(c["hood"]), float(c["belt"])) - 0.05
	var roof_w: float = hw * (0.74 if h < 1.6 else 0.80)
	if type == "van":
		roof_w = hw * 0.88
	# layers from the belt to the roof: [height, front z, rear z, half width]
	var layers: Array = []
	for t: float in [0.0, 0.33, 0.66, 0.92]:
		var bow: float = sin(t * PI) * 0.025
		layers.append([lerpf(base, h - 0.03, t), lerpf(ws, r0, t) - bow, lerpf(rw, r1, t) + bow, lerpf(hw * 0.925, roof_w, t * t * 0.35 + t * 0.65)])
	var rings: Array[PackedVector3Array] = []
	for l: Array in layers:
		rings.append(_plan_ring(l[0], l[1], l[2], l[3], 0.17))
	k.use(K.GLASS)
	k.loft(rings, false, false)
	# painted roof, slightly domed
	var last: Array = layers[-1]
	var roof: Array[PackedVector3Array] = [_plan_ring(last[0] - 0.012, last[1] - 0.015, last[2] + 0.015, last[3] + 0.008, 0.18),
			_plan_ring(last[0] + 0.028, last[1] + 0.05, last[2] - 0.03, last[3] - 0.03, 0.18),
			_plan_ring(h, last[1] + 0.30, last[2] - 0.22, last[3] - 0.22, 0.14)]
	k.use(K.PAINT)
	k.loft(roof, false, true)
	# pillars follow the glass from belt to roof
	var pillars: Array = [[0.0, 0.055, K.PAINT], [0.46, 0.05, K.PLASTIC], [1.0, 0.09, K.PAINT]]
	if type == "suv" or type == "hatchback":
		pillars = [[0.0, 0.055, K.PAINT], [0.42, 0.05, K.PLASTIC], [0.76, 0.05, K.PLASTIC], [1.0, 0.10, K.PAINT]]
	for p: Array in pillars:
		k.use(p[2], DARK if p[2] == K.PLASTIC else Color.WHITE)
		for sx: float in [-1.0, 1.0]:
			var pr: Array[PackedVector3Array] = []
			for l: Array in layers:
				var z: float = lerpf(float(l[1]) + 0.10, float(l[2]) - 0.12, p[0])
				var x: float = sx * (float(l[3]) + (0.004 if p[0] > 0.0 and p[0] < 1.0 else -0.012))
				var hz: float = p[1]
				pr.append(PackedVector3Array([Vector3(x + sx * 0.012, l[0], z - hz), Vector3(x + sx * 0.012, l[0], z + hz), Vector3(x - sx * 0.04, l[0], z + hz), Vector3(x - sx * 0.04, l[0], z - hz)]))
			k.loft(pr, false, false)
	if type == "van":   # closed cargo area: painted panels behind the front doors
		k.use(K.PAINT)
		for sx: float in [-1.0, 1.0]:
			var pr: Array[PackedVector3Array] = []
			for l: Array in layers:
				var a: float = lerpf(l[1], l[2], 0.40)
				var b: float = float(l[2]) - 0.06
				var x: float = sx * float(l[3])
				pr.append(PackedVector3Array([Vector3(x + sx * 0.010, l[0], a), Vector3(x + sx * 0.010, l[0], b), Vector3(x - sx * 0.05, l[0], b), Vector3(x - sx * 0.05, l[0], a)]))
			k.loft(pr, false, false)
	elif type == "suv":   # roof rails
		k.use(K.METAL, Color(0.5, 0.5, 0.52))
		for sx: float in [-1.0, 1.0]:
			k.tube(Vector3(sx * (roof_w - 0.06), h + 0.035, r0 + 0.25), Vector3(sx * (roof_w - 0.06), h + 0.035, r1 - 0.15), 0.018, -1.0, 6)


## Rounded rectangle in the XZ plane at height y.
static func _plan_ring(y: float, zf: float, zr: float, hx: float, r: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	var hz: float = (zr - zf) * 0.5
	for p: Vector3 in MeshKit.rounded_rect(Vector3.ZERO, hx, hz, r, 4):
		out.append(Vector3(p.x, y, p.y + (zf + zr) * 0.5))
	return out


static func _car_details(k: MeshKit, len_m: float, hw: float, c: Dictionary, top: Array, plan: Array) -> void:
	var front: float = -len_m * 0.5
	var rear: float = len_m * 0.5
	var nose: float = c["nose"]
	var tail: float = c["tail"]
	# grille, lower intake, plates, diffuser
	k.use(K.PLASTIC, DARK)
	k.box(Vector3(0, nose - 0.20, front + 0.012), Vector3(hw * 0.92, 0.13, 0.05), 0.015)
	k.box(Vector3(0, float(c["ground"]) + 0.17, front + 0.02), Vector3(hw * 1.25, 0.13, 0.07), 0.015)
	k.box(Vector3(0, float(c["ground"]) + 0.15, rear - 0.02), Vector3(hw * 1.3, 0.14, 0.07), 0.015)
	k.use(K.METAL, Color(0.75, 0.75, 0.77))
	k.box(Vector3(0, nose - 0.125, front + 0.005), Vector3(hw * 0.92, 0.014, 0.05))
	k.use(K.TINT, Color(0.75, 0.75, 0.72))
	k.box(Vector3(0, nose - 0.36, front - 0.012), Vector3(0.50, 0.11, 0.012))
	k.box(Vector3(0, tail - 0.33, rear + 0.008), Vector3(0.50, 0.11, 0.012))
	for sx: float in [-1.0, 1.0]:
		# head lamps wrap around the corner; indicator beside them
		var lamp_y: float = nose - 0.135
		_corner_lamp(k, sx, front, lamp_y, 0.075, hw, plan, len_m, 0.0, 0.052, L.HEAD)
		_corner_lamp(k, sx, front, lamp_y - 0.015, 0.05, hw, plan, len_m, 0.052, 0.074, L.LEFT if sx < 0.0 else L.RIGHT)
		_corner_lamp(k, sx, rear, tail - 0.17, 0.085, hw, plan, len_m, 0.0, 0.046, L.TAIL)
		_corner_lamp(k, sx, rear, tail - 0.17, 0.06, hw, plan, len_m, 0.046, 0.066, L.LEFT if sx < 0.0 else L.RIGHT)
		# mirrors
		var mz: float = front + (float(c["ws"]) + 0.065) * len_m
		var my: float = float(c["belt"]) + 0.08
		k.use(K.PAINT)
		k.box(Vector3(sx * (hw + 0.03), my, mz), Vector3(0.17, 0.12, 0.09), 0.03)
		# door seams and handles
		k.use(K.PLASTIC, DARK)
		var belt: float = float(c["belt"]) - 0.09
		for dz: float in [float(c["ws"]) + 0.065, 0.475, 0.69]:
			k.box(Vector3(sx * hw * 0.997, (belt + 0.34) * 0.5, front + dz * len_m), Vector3(0.012, belt - 0.34, 0.012))
		k.use(K.METAL, Color(0.35, 0.35, 0.37))
		for dz: float in [0.435, 0.655]:
			k.box(Vector3(sx * (hw * 0.985 + 0.004), belt - 0.035, front + dz * len_m), Vector3(0.03, 0.025, 0.14), 0.008)


## Lamp that follows the rounded body corner between two distances (fractions of length)
## from the end of the car.
static func _corner_lamp(k: MeshKit, sx: float, end_z: float, y: float, half_h: float, hw: float, plan: Array, len_m: float, f0: float, f1: float, lamp: int) -> void:
	var dir: float = 1.0 if end_z < 0.0 else -1.0
	k.use(K.LAMP, Color.WHITE, lamp)
	var rings: Array[PackedVector3Array] = []
	if f0 == 0.0:   # inner part on the flat face
		var x_in: float = sx * hw * 0.50
		rings.append(PackedVector3Array([Vector3(x_in, y - half_h * 0.55, end_z - dir * 0.012), Vector3(x_in, y + half_h * 0.55, end_z - dir * 0.012), Vector3(x_in, y + half_h * 0.55, end_z + dir * 0.05), Vector3(x_in, y - half_h * 0.55, end_z + dir * 0.05)]))
	for i: int in 5:
		var f: float = lerpf(f0, f1, i / 4.0)
		var w: float = hw * _smooth(plan, f if dir > 0.0 else 1.0 - f)
		var x: float = sx * (w + 0.008)
		var z: float = end_z + dir * (f * len_m - 0.008)
		var hh: float = half_h * lerpf(1.0, 0.75, i / 4.0)
		rings.append(PackedVector3Array([Vector3(x, y - hh, z), Vector3(x, y + hh, z), Vector3(x - sx * 0.09, y + hh, z + dir * 0.03), Vector3(x - sx * 0.09, y - hh, z + dir * 0.03)]))
	k.loft(rings)


## Tyre with rounded shoulders, rim and five double spokes. `side` = outward x direction.
static func _wheel(k: MeshKit, c: Vector3, r: float, width: float, side: float, steered: bool, spokes: int = 5) -> void:
	k.pivot = Vector4(c.x, c.y, c.z, 2.0 if steered else 1.0)
	k.use(K.RUBBER, Color(0.018, 0.018, 0.02))
	var hw: float = width * 0.5
	var rim: float = r * 0.68
	var prof: Array = [[-hw, rim], [-hw, r * 0.93], [-hw * 0.72, r], [hw * 0.72, r], [hw, r * 0.93], [hw * 0.96, rim]]
	var rings: Array[PackedVector3Array] = []
	for p: Array in prof:
		rings.append(_circle(c + Vector3(side * float(p[0]), 0, 0), p[1], 20))
	k.loft(rings, true, false)
	k.use(K.METAL, Color(0.62, 0.63, 0.65))
	k.loft([_circle(c + Vector3(side * hw * 0.97, 0, 0), rim, 20), _circle(c + Vector3(side * hw * 0.80, 0, 0), rim * 0.90, 20)] as Array[PackedVector3Array], false, false, true)
	k.use(K.PLASTIC, DARK)
	k.loft([_circle(c + Vector3(side * hw * 0.2, 0, 0), rim * 0.91, 20), _circle(c + Vector3(side * hw * 0.28, 0, 0), rim * 0.90, 20)] as Array[PackedVector3Array])
	k.use(K.METAL, Color(0.62, 0.63, 0.65))
	for i: int in spokes:
		var ang: float = TAU * i / spokes
		var d := Vector3(0, cos(ang), sin(ang))
		var t := Vector3(0, -sin(ang), cos(ang))
		var x0: float = c.x + side * hw * 0.62
		var x1: float = c.x + side * hw * 0.84
		var pts: Array[PackedVector3Array] = []
		for e: Array in [[0.12, 0.055], [0.93, 0.085]]:
			var m: Vector3 = Vector3(0, c.y, c.z) + d * rim * float(e[0])
			var o: Vector3 = t * r * float(e[1])
			pts.append(PackedVector3Array([Vector3(x0, 0, 0) + m - o, Vector3(x1, 0, 0) + m - o, Vector3(x1, 0, 0) + m + o, Vector3(x0, 0, 0) + m + o]))
		k.loft(pts)
	k.loft([_circle(c + Vector3(side * hw * 0.6, 0, 0), rim * 0.20, 8), _circle(c + Vector3(side * hw * 0.90, 0, 0), rim * 0.17, 8)] as Array[PackedVector3Array])
	k.pivot = Vector4.ZERO


static func _circle(c: Vector3, r: float, n: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i: int in n:
		out.append(c + Vector3(0, cos(TAU * i / n) * r, sin(TAU * i / n) * r))
	return out


# ------------------------------------------------------------------------ bus and truck

static func _shell(k: MeshKit, zf: float, zr: float, hw: float, y0: float, y1: float, r: float) -> void:
	var rings: Array[PackedVector3Array] = []
	for e: Array in [[zf, 0.10], [zf + 0.05, 0.03], [zf + 0.16, 0.0], [zr - 0.14, 0.0], [zr - 0.03, 0.03], [zr, 0.08]]:
		rings.append(MeshKit.rounded_rect(Vector3(0, (y0 + y1) * 0.5, e[0]), hw - float(e[1]), (y1 - y0) * 0.5 - float(e[1]) * 0.6, r, 4))
	k.loft(rings)


## Dark wheel housing on the side of a large vehicle.
static func _housing(k: MeshKit, c: Vector3, r: float, side: float) -> void:
	k.use(K.PLASTIC, DARK)
	k.loft([_circle(c + Vector3(side * 0.012, 0, 0), r, 20), _circle(c - Vector3(side * 0.3, 0, 0), r, 20)] as Array[PackedVector3Array])


static func _bus(k: MeshKit, len_m: float, wid: float) -> void:
	var hw: float = wid * 0.5
	var f: float = -len_m * 0.5
	var b: float = len_m * 0.5
	k.use(K.PAINT)
	_shell(k, f, b, hw, 0.32, 3.05, 0.16)
	k.use(K.TINT, Color(0.72, 0.73, 0.74))   # white roof units and waist band
	k.box(Vector3(0, 3.12, f + 3.2), Vector3(1.7, 0.24, 2.4), 0.06)
	k.box(Vector3(0, 3.12, b - 3.0), Vector3(1.8, 0.22, 3.0), 0.06)
	for sx: float in [-1.0, 1.0]:
		k.box(Vector3(sx * hw, 1.28, 0), Vector3(0.012, 0.10, len_m - 0.34))
	k.use(K.GLASS)
	k.box(Vector3(0, 1.86, f + 0.055), Vector3(wid - 0.34, 1.42, 0.16), 0.05)       # windscreen
	k.box(Vector3(0, 2.15, b - 0.06), Vector3(wid - 0.6, 0.75, 0.14), 0.04)
	for sx: float in [-1.0, 1.0]:
		k.box(Vector3(sx * (hw - 0.02), 2.0, 0.10), Vector3(0.062, 0.98, len_m - 0.75), 0.015)
	k.use(K.PLASTIC, DARK)
	for sx: float in [-1.0, 1.0]:
		var n: int = 7
		for i: int in range(1, n):   # window posts
			k.box(Vector3(sx * (hw + 0.012), 2.0, f + 0.5 + (len_m - 0.8) * i / n), Vector3(0.012, 0.98, 0.07))
	# doors on the right-hand side
	for dz: float in [f + 1.0, f + 5.9]:
		k.use(K.GLASS)
		k.box(Vector3(hw - 0.005, 1.42, dz), Vector3(0.05, 2.05, 1.20), 0.015)
		k.use(K.PLASTIC, DARK)
		for o: float in [-0.60, 0.0, 0.60]:
			k.box(Vector3(hw + 0.018, 1.42, dz + o), Vector3(0.022, 2.05, 0.05))
	k.use(K.LAMP, Color.WHITE, L.SIGN)
	k.box(Vector3(0, 2.76, f + 0.025), Vector3(1.75, 0.26, 0.10), 0.02)
	k.box(Vector3(hw - 0.005, 2.72, f + 2.3), Vector3(0.03, 0.2, 1.1))
	k.use(K.PLASTIC, DARK)
	k.box(Vector3(0, 0.46, f + 0.07), Vector3(wid - 0.24, 0.26, 0.16), 0.04)
	k.box(Vector3(0, 0.46, b - 0.07), Vector3(wid - 0.24, 0.26, 0.16), 0.04)
	for sx: float in [-1.0, 1.0]:
		k.use(K.LAMP, Color.WHITE, L.HEAD)
		k.box(Vector3(sx * (hw - 0.36), 0.82, f + 0.04), Vector3(0.36, 0.20, 0.10), 0.04)
		k.use(K.LAMP, Color.WHITE, L.LEFT if sx < 0.0 else L.RIGHT)
		k.box(Vector3(sx * (hw - 0.13), 0.82, f + 0.06), Vector3(0.10, 0.18, 0.10), 0.02)
		k.box(Vector3(sx * (hw - 0.14), 1.50, b - 0.035), Vector3(0.13, 0.14, 0.09), 0.02)
		k.use(K.LAMP, Color.WHITE, L.TAIL)
		k.box(Vector3(sx * (hw - 0.14), 1.22, b - 0.035), Vector3(0.14, 0.34, 0.09), 0.02)
		k.use(K.PLASTIC, DARK)
		k.box(Vector3(sx * (hw + 0.10), 2.25, f - 0.05), Vector3(0.16, 0.36, 0.12), 0.03)
		k.tube(Vector3(sx * (hw - 0.1), 2.55, f + 0.1), Vector3(sx * (hw + 0.10), 2.42, f - 0.05), 0.02, -1.0, 6)
		for az: float in [f + 2.75, f + 2.75 + len_m * 0.5]:
			var c := Vector3(sx * (hw - 0.17), 0.48, az)
			_housing(k, Vector3(sx * hw, 0.50, az), 0.58, sx)
			_wheel(k, c, 0.48, 0.30, sx, az < 0.0, 8)


static func _truck(k: MeshKit, len_m: float, wid: float) -> void:
	var hw: float = wid * 0.5
	var f: float = -len_m * 0.5
	var b: float = len_m * 0.5
	var cab: float = 1.95
	k.use(K.PLASTIC, DARK)
	k.box(Vector3(0, 0.78, 0.2), Vector3(0.95, 0.26, len_m - 0.7))   # chassis
	k.use(K.PAINT)
	var cw: float = hw - 0.06
	var rings: Array[PackedVector3Array] = []   # cab with raked windscreen: horizontal layers
	for l: Array in [[0.55, 0.05, 0.0], [0.62, 0.0, 0.0], [1.45, 0.02, 0.0], [2.30, 0.24, 0.03], [2.52, 0.42, 0.08]]:
		rings.append(_plan_ring(l[0], f + float(l[1]), f + cab - float(l[2]), cw - float(l[2]), 0.16))
	k.loft(rings)
	k.use(K.GLASS)
	k.loft([_plan_ring(1.48, f + 0.005, f + 0.8, cw - 0.10, 0.10), _plan_ring(2.24, f + 0.205, f + 0.9, cw - 0.14, 0.10)] as Array[PackedVector3Array])
	for sx: float in [-1.0, 1.0]:
		k.box(Vector3(sx * (cw - 0.045), 1.84, f + 1.02), Vector3(0.12, 0.66, 0.95), 0.03)
	# cargo box with frame and rear doors
	var z0: float = f + cab + 0.18
	k.use(K.TINT, Color(0.70, 0.71, 0.72))
	k.box(Vector3(0, 2.18, (z0 + b) * 0.5), Vector3(wid, 2.35, b - z0), 0.03)
	k.use(K.METAL, Color(0.42, 0.43, 0.45))
	for sx: float in [-1.0, 1.0]:
		for y: float in [1.02, 3.33]:
			k.box(Vector3(sx * (hw - 0.02), y, (z0 + b) * 0.5), Vector3(0.06, 0.09, b - z0 + 0.02))
		k.box(Vector3(sx * 0.22, 2.18, b + 0.012), Vector3(0.035, 2.1, 0.03))
		k.box(Vector3(sx * (hw - 0.04), 2.18, b), Vector3(0.09, 2.35, 0.04))
	k.use(K.PAINT)
	for sx: float in [-1.0, 1.0]:   # livery stripe
		k.box(Vector3(sx * (hw + 0.002), 1.75, (z0 + b) * 0.5), Vector3(0.012, 0.42, b - z0 - 0.2))
	k.use(K.PLASTIC, DARK)
	k.box(Vector3(0, 0.55, f + 0.06), Vector3(wid - 0.16, 0.34, 0.18), 0.04)
	k.box(Vector3(0, 1.08, f + 0.02), Vector3(1.35, 0.42, 0.06), 0.02)
	k.box(Vector3(0, 0.58, b - 0.05), Vector3(wid - 0.3, 0.12, 0.10))
	for sx: float in [-1.0, 1.0]:
		k.box(Vector3(sx * (hw - 0.09), 0.66, 0.75), Vector3(0.05, 0.34, len_m * 0.30))   # side guards
		k.box(Vector3(sx * (hw + 0.10), 1.95, f + 0.28), Vector3(0.13, 0.42, 0.10), 0.03)
		k.tube(Vector3(sx * (cw - 0.02), 2.20, f + 0.42), Vector3(sx * (hw + 0.10), 2.12, f + 0.28), 0.02, -1.0, 6)
		k.use(K.LAMP, Color.WHITE, L.HEAD)
		k.box(Vector3(sx * (hw - 0.34), 0.58, f - 0.02), Vector3(0.34, 0.17, 0.08), 0.03)
		k.use(K.LAMP, Color.WHITE, L.LEFT if sx < 0.0 else L.RIGHT)
		k.box(Vector3(sx * (hw - 0.11), 0.60, f + 0.01), Vector3(0.09, 0.16, 0.10), 0.02)
		k.box(Vector3(sx * (hw - 0.20), 0.70, b - 0.0), Vector3(0.12, 0.13, 0.08))
		k.use(K.LAMP, Color.WHITE, L.TAIL)
		k.box(Vector3(sx * (hw - 0.42), 0.70, b - 0.0), Vector3(0.28, 0.13, 0.08))
		k.use(K.PLASTIC, DARK)
		var fz: float = f + 1.20
		_housing(k, Vector3(sx * (cw - 0.0), 0.56, fz), 0.60, sx)
		_wheel(k, Vector3(sx * (hw - 0.19), 0.48, fz), 0.48, 0.28, sx, true, 8)
		_wheel(k, Vector3(sx * (hw - 0.21), 0.48, fz + len_m * 0.56), 0.48, 0.36, sx, false, 8)


# ------------------------------------------------------------------------- two-wheelers

static func _two_wheeler(k: MeshKit, len_m: float, wid: float, scooter: bool) -> void:
	var r: float = 0.25 if scooter else 0.31
	var zf: float = -len_m * 0.5 + r
	var zb: float = len_m * 0.5 - r
	var tw: float = 0.12 if scooter else 0.14
	for e: Array in [[zf, true], [zb, false]]:
		_wheel(k, Vector3(0, r, e[0]), r, tw, 1.0, e[1], 5)
	k.use(K.PLASTIC, DARK)
	if scooter:
		k.box(Vector3(0, 0.36, -0.05), Vector3(0.30, 0.07, 0.62), 0.02)              # footboard
		k.use(K.PAINT)
		k.box(Vector3(0, 0.68, zf + 0.23), Vector3(0.40, 0.66, 0.09), 0.04)          # leg shield
		k.box(Vector3(0, 0.52, zb - 0.14), Vector3(0.32, 0.36, 0.66), 0.10)
		k.box(Vector3(0, 0.52, zf), Vector3(0.17, 0.08, 0.40), 0.03)
		k.use(K.PLASTIC, DARK)
		k.box(Vector3(0, 0.755, zb - 0.20), Vector3(0.28, 0.09, 0.66), 0.04)
	else:
		k.use(K.METAL, Color(0.28, 0.28, 0.30))
		k.box(Vector3(0, 0.45, 0.02), Vector3(0.30, 0.34, 0.42), 0.06)               # engine
		k.tube(Vector3(0.14, 0.33, 0.15), Vector3(0.17, 0.42, zb + 0.10), 0.05)      # exhaust
		k.use(K.PLASTIC, DARK)
		k.tube(Vector3(0, 0.82, zf + 0.30), Vector3(0, 0.50, zb - 0.05), 0.05)
		k.use(K.PAINT)
		k.ellipsoid(Vector3(0, 0.84, -0.18), Vector3(0.17, 0.15, 0.32))              # tank
		k.box(Vector3(0, 0.80, zb - 0.02), Vector3(0.18, 0.12, 0.46), 0.05)
		k.box(Vector3(0, 0.66, zf), Vector3(0.14, 0.05, 0.42), 0.02)
		k.use(K.PLASTIC, DARK)
		k.box(Vector3(0, 0.84, zb - 0.32), Vector3(0.24, 0.08, 0.60), 0.03)
	var bar_y: float = 1.02
	k.use(K.METAL, Color(0.45, 0.45, 0.47))
	for sx: float in [-1.0, 1.0]:
		k.tube(Vector3(sx * 0.09, r, zf), Vector3(sx * 0.07, bar_y - 0.06, zf + 0.27), 0.022, -1.0, 6)
	k.use(K.PLASTIC, DARK)
	k.tube(Vector3(-wid * 0.45, bar_y, zf + 0.36), Vector3(wid * 0.45, bar_y, zf + 0.36), 0.018, -1.0, 6)
	k.use(K.LAMP, Color.WHITE, L.HEAD)
	k.ellipsoid(Vector3(0, 0.88, zf + 0.16), Vector3(0.09, 0.09, 0.07), 5, 8)
	k.use(K.LAMP, Color.WHITE, L.TAIL)
	k.box(Vector3(0, 0.76, zb + 0.20), Vector3(0.14, 0.07, 0.05), 0.015)
	for sx: float in [-1.0, 1.0]:
		k.use(K.LAMP, Color.WHITE, L.LEFT if sx < 0.0 else L.RIGHT)
		k.ellipsoid(Vector3(sx * 0.18, 0.86, zf + 0.20), Vector3(0.035, 0.035, 0.035), 4, 6)
		k.ellipsoid(Vector3(sx * 0.14, 0.74, zb + 0.18), Vector3(0.035, 0.035, 0.035), 4, 6)
	_rider(k, zf, zb, bar_y, scooter)


static func _rider(k: MeshKit, zf: float, zb: float, bar_y: float, scooter: bool) -> void:
	var hip := Vector3(0, 0.90 if not scooter else 0.86, zb - 0.34)
	var chest: Vector3 = hip + Vector3(0, 0.46, -0.22 if not scooter else -0.08)
	k.use(K.TINT, Color(0.05, 0.07, 0.12) if not scooter else Color(0.22, 0.25, 0.20))
	k.ellipsoid((hip + chest) * 0.5, Vector3(0.20, 0.33, 0.15))
	k.ellipsoid(chest, Vector3(0.23, 0.13, 0.14))
	for sx: float in [-1.0, 1.0]:
		var hand := Vector3(sx * 0.27, bar_y + 0.02, zf + 0.38)
		var elbow: Vector3 = (chest + Vector3(sx * 0.20, 0, 0) + hand) * 0.5 + Vector3(sx * 0.09, -0.07, 0.03)
		k.tube(chest + Vector3(sx * 0.19, 0.02, 0), elbow, 0.06, 0.05, 8)
		k.tube(elbow, hand, 0.05, 0.04, 8)
	k.use(K.TINT, Color(0.035, 0.05, 0.09))
	for sx: float in [-1.0, 1.0]:
		var knee: Vector3 = hip + Vector3(sx * (0.20 if not scooter else 0.14), -0.12, -0.44)
		var foot := Vector3(sx * 0.17, 0.42 if scooter else 0.34, knee.z + (0.0 if scooter else 0.16))
		k.tube(hip + Vector3(sx * 0.09, -0.02, 0), knee, 0.09, 0.07, 8)
		k.tube(knee, foot, 0.07, 0.05, 8)
		k.box(foot + Vector3(0, -0.03, -0.06), Vector3(0.09, 0.08, 0.25), 0.02)
	var head: Vector3 = chest + Vector3(0, 0.27, -0.05)
	k.use(K.PAINT)
	k.ellipsoid(head, Vector3(0.135, 0.15, 0.155), 7, 12)
	k.use(K.GLASS)
	k.ellipsoid(head + Vector3(0, 0.005, -0.035), Vector3(0.115, 0.065, 0.132), 5, 10)
