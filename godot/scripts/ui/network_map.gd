class_name NetworkMap
extends Control
## Small plan of a city network. In the HUD it also shows the live state: road colour =
## queue on that approach, junction mark = axis that has green, blue arrow = the camera
## and its field of view.

var city: CityNetwork
var junction_stats: Array[Dictionary] = []
var selected: int = -1
var viewer := Vector2.INF          # camera position on the ground plane
var viewer_dir := Vector2.UP


func show_city(c: CityNetwork) -> void:
	city = c
	queue_redraw()


func show_state(stats: Array[Dictionary], selected_junction: int) -> void:
	junction_stats = stats
	selected = selected_junction
	queue_redraw()


func show_viewer(camera: Transform3D) -> void:
	var p := Vector2(camera.origin.x, camera.origin.z)
	var f := Vector2(-camera.basis.z.x, -camera.basis.z.z)
	if f.length() < 0.05:                    # looking straight down: use the top of the picture
		f = Vector2(camera.basis.y.x, camera.basis.y.z)
	f = f.normalized()
	if p.distance_to(viewer) > 0.2 or absf(f.angle_to(viewer_dir)) > 0.01:
		viewer = p
		viewer_dir = f
		queue_redraw()


## Where the viewer mark is drawn; kept inside the map when the camera is outside the city.
func viewer_mark() -> Vector2:
	var b: Rect2 = city.bounds()
	var s: float = _scale(b)
	var p: Vector2 = size * 0.5 + (viewer - b.get_center()) * s
	return p.clamp(Vector2(7, 7), size - Vector2(7, 7))


func _scale(b: Rect2) -> float:
	return minf(size.x / b.size.x, size.y / b.size.y) * 0.94


static func queue_color(queue: int) -> Color:
	if queue < 6:
		return UiKit.GREEN.lerp(UiKit.YELLOW, queue / 6.0)
	return UiKit.YELLOW.lerp(UiKit.RED, clampf((queue - 6) / 8.0, 0.0, 1.0))


func _draw() -> void:
	if city == null or city.junctions.is_empty():
		return
	var b: Rect2 = city.bounds()
	var s: float = _scale(b)
	var off: Vector2 = size * 0.5 - b.get_center() * s
	var road: float = clampf(14.0 * s * 1.6, 5.0, 13.0)
	for j: CityNetwork.Junction in city.junctions:
		for side: String in CityNetwork.SIDES:
			var d: Vector2 = CityNetwork.OUTWARD[side]
			var reach: float = city.junction_half_m + city.arm_length_m
			if j.neighbours.has(side):
				reach = j.position.distance_to(city.junctions[int(j.neighbours[side])].position) * 0.5
			draw_line(j.position * s + off, (j.position + d * reach) * s + off, Color(0.27, 0.28, 0.30), road)
	for j: CityNetwork.Junction in city.junctions:
		var p: Vector2 = j.position * s + off
		if j.index < junction_stats.size():
			var st: Dictionary = junction_stats[j.index]
			for side: String in CityNetwork.SIDES:
				var d: Vector2 = CityNetwork.OUTWARD[side]
				var lane: Vector2 = Vector2(d.y, -d.x) * road * 0.25     # arriving side of the road
				var q: int = st["queues"][side]
				var length: float = clampf(q * 0.5 * 7.0, 8.0, 85.0)
				draw_line(p + d * road * 0.8 + lane, p + d * (road * 0.8 + length * s) + lane, queue_color(q), road * 0.36)
			var phase: String = st["phase"]
			var mark: Color = UiKit.GREEN if phase != "" else UiKit.RED
			var sides: String = {"PH_NS_THROUGH": "NS", "PH_EW_THROUGH": "EW", "": "NESW"}.get(phase, phase.substr(3, 1))
			draw_circle(p, road * 0.62, Color(0.10, 0.105, 0.115))
			for i: int in sides.length():
				draw_line(p, p + (CityNetwork.OUTWARD[sides[i]] as Vector2) * road * 0.62, mark, road * 0.30)
		else:
			draw_circle(p, road * 0.55, UiKit.YELLOW)
		if j.index == selected:
			draw_arc(p, road * 1.05, 0, TAU, 28, UiKit.PAINT, 1.5, true)
	if viewer.is_finite():
		var at: Vector2 = viewer_mark()
		var side: Vector2 = viewer_dir.orthogonal()
		var view: float = 34.0
		draw_colored_polygon([at, at + viewer_dir * view + side * view * 0.62, at + viewer_dir * view - side * view * 0.62], Color(0.25, 0.70, 1.0, 0.20))
		var arrow := PackedVector2Array([at + viewer_dir * 10.0, at - viewer_dir * 6.0 + side * 6.5, at - viewer_dir * 2.5, at - viewer_dir * 6.0 - side * 6.5])
		draw_colored_polygon(arrow, Color(0.25, 0.72, 1.0))
		arrow.append(arrow[0])
		draw_polyline(arrow, Color(0.02, 0.05, 0.08), 1.2, true)
