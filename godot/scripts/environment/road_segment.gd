class_name RoadSegment
extends Node3D
## One straight road arm, built procedurally along local +X starting at
## `start_offset_m` from the origin. Rotate the node to point it in any direction.
##
## Right-hand traffic: vehicles approaching the origin travel along local -X on
## the local -Z half of the road, so the stop line sits on that half.
## Only geometry lives here; no traffic logic.

const MAT_ASPHALT: Material = preload("res://assets/materials/asphalt.tres")
const MAT_SIDEWALK: Material = preload("res://assets/materials/sidewalk.tres")
const MAT_CURB: Material = preload("res://assets/materials/curb.tres")
const MAT_WHITE: Material = preload("res://assets/materials/marking_white.tres")
const MAT_YELLOW: Material = preload("res://assets/materials/marking_yellow.tres")

const ROAD_TOP_Y_M: float = 0.05
const SIDEWALK_TOP_Y_M: float = 0.15
const MARKING_Y_M: float = 0.07
const CURB_WIDTH_M: float = 0.25
const CROSSWALK_LENGTH_M: float = 3.0
const STOP_LINE_GAP_M: float = 0.9 ## between crosswalk and stop line

@export var length_m: float = 60.0
## Lane layout comes from the road network: this many lanes each way, all this wide.
@export var lane_width_m: float = 3.5
@export var lanes_per_direction: int = 2
@export var start_offset_m: float = 7.0
@export var sidewalk_width_m: float = 3.0
## Set false to configure the properties first and call build() manually.
@export var auto_build: bool = true

## Derived: total paved width (both directions).
var road_width_m: float = 14.0


func _ready() -> void:
	if auto_build:
		build()


func build() -> void:
	for child: Node in get_children():
		child.queue_free()
	road_width_m = 2.0 * lanes_per_direction * lane_width_m
	var half: float = road_width_m * 0.5
	var x_start: float = start_offset_m
	var x_end: float = start_offset_m + length_m
	var x_mid: float = (x_start + x_end) * 0.5

	_add_box("RoadSurface", Vector3(length_m, 0.1, road_width_m), Vector3(x_mid, 0.0, 0.0), MAT_ASPHALT)

	# Sidewalks start after the corner block (curb + sidewalk width) and end with the road.
	var sw_start: float = x_start + CURB_WIDTH_M + sidewalk_width_m
	var sw_len: float = x_end - sw_start
	var sw_z: float = half + CURB_WIDTH_M + sidewalk_width_m * 0.5
	var curb_z: float = half + CURB_WIDTH_M * 0.5
	for side: float in [-1.0, 1.0]:
		var tag: String = "Left" if side < 0.0 else "Right"
		_add_box("Sidewalk" + tag, Vector3(sw_len, 0.3, sidewalk_width_m),
				Vector3(sw_start + sw_len * 0.5, 0.0, side * sw_z), MAT_SIDEWALK)
		_add_box("Curb" + tag, Vector3(length_m, 0.3, CURB_WIDTH_M),
				Vector3(x_mid, 0.0, side * curb_z), MAT_CURB)

	var cw_x0: float = x_start + 0.6
	var cw_x1: float = cw_x0 + CROSSWALK_LENGTH_M
	var line_x0: float = cw_x1 + STOP_LINE_GAP_M
	var paint_x0: float = cw_x1 + 0.2

	# White: crosswalk bars, lane dividers (dashed) and edge lines.
	var crosswalk: Array[Rect2] = []
	var z: float = -half + 0.75
	while z < half - 0.4:
		crosswalk.append(Rect2(cw_x0, z - 0.25, CROSSWALK_LENGTH_M, 0.5))
		z += 1.0
	_add_marking("Crosswalk", crosswalk, MAT_WHITE)

	var stop_line: Array[Rect2] = [Rect2(line_x0, -half + 0.4, 0.5, half - 0.4 - 0.3)]
	_add_marking("StopLine", stop_line, MAT_WHITE)

	var white: Array[Rect2] = []
	for side: float in [-1.0, 1.0]:
		white.append(Rect2(paint_x0, side * (half - 0.4) - 0.075, x_end - paint_x0, 0.15))
	for k: int in range(1, lanes_per_direction):
		for side: float in [-1.0, 1.0]:
			var x: float = line_x0 + 3.0
			while x + 3.0 <= x_end:
				white.append(Rect2(x, side * k * lane_width_m - 0.075, 3.0, 0.15))
				x += 9.0
	_add_marking("LaneMarkings", white, MAT_WHITE)

	var yellow: Array[Rect2] = [
		Rect2(paint_x0, -0.2, x_end - paint_x0, 0.12),
		Rect2(paint_x0, 0.08, x_end - paint_x0, 0.12),
	]
	_add_marking("CenterLine", yellow, MAT_YELLOW)


func _add_box(node_name: String, size: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	add_child(mi)


func _add_marking(node_name: String, rects: Array[Rect2], mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = MeshBuilder.flat_quads(rects, MARKING_Y_M)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
