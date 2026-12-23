class_name TrafficSim
extends RefCounted
## The traffic simulation core. Pure logic: no nodes, no rendering, no wall-clock.
## Same code runs in visual and headless mode (ADR-0005). Deterministic: the same
## network, config, seed and phase commands give identical results.
##
## Model summary (details and limits: docs/architecture/TRAFFIC_ENGINE.md)
##  - Fixed time step. Vehicles follow lanes; a route alternates lanes and connections and
##    may cross several junctions (ADR-0016). One junction is the original special case.
##  - Car following: Intelligent Driver Model (IDM) with the nearest leader found along
##    the route, plus anticipation of lower speed limits in turns.
##  - Signals + junction: a vehicle must hold a "claim" on its connection before the
##    stop line. A claim needs a green signal AND no claim on a conflicting connection
##    (crossing or merging, from NetConflicts). Without a claim the stop line acts as
##    a stationary obstacle, so vehicles brake and queue.
##  - Demand: seeded Poisson arrivals per approach (thinning for a time-varying rate).
##  - City mode (several junctions or a CityNetwork): a claim also needs storage space on
##    the road beyond the junction, so queues spill back without blocking the box.
##  - Safety nets: gap and footprint overlap checks count collisions (never ignored).

const SEARCH_AHEAD_M: float = 150.0
## Spill-back mode only: connections that start on the same lane share road space for this
## many metres, so a vehicle standing on one blocks followers entering a sibling.
const SIBLING_ZONE_M: float = 8.0
const CITY_SIBLING_ZONE_M: float = 10.0
## City mode: road length one stored vehicle needs in addition to its own length.
const STORAGE_GAP_M: float = 3.0
const STOPPED_SPEED_MPS: float = 0.1
const MOVING_SPEED_MPS: float = 0.5

var network: RoadNetwork
var config: SimConfig
## Signals of the first junction (the only one in a one-junction simulation).
var signals: SignalState
## One signal state per junction.
var junction_signals: Array[SignalState] = []
var time_s: float = 0.0
var vehicles: Array[SimVehicle] = []

## Live demand multiplier (density control of the app). 1 = as configured.
var demand_scale: float = 1.0

# Metrics (cumulative since reset)
var spawned: int = 0
var exited: int = 0
var collisions: int = 0
var stop_line_overruns: int = 0
## First few collision descriptions (for debugging and test reports).
var collision_log: Array[String] = []
var total_travel_time_s: float = 0.0
var total_stopped_time_s: float = 0.0
var total_stops: int = 0

## Vehicles that left the network since the consumer last cleared this list:
## {"approach": id of the approach they exited through, "time_s": float, "travel_s": float}. Used to link
## several intersections (see CorridorEnvironment); a single sim may ignore it.
var exit_events: Array[Dictionary] = []

## Exit approaches that are currently blocked (approach id -> true), set by the consumer
## (CorridorEnvironment: the downstream intersection is full). A vehicle on the last lane
## of its route then treats the end of that lane as a standing obstacle, so the queue
## grows back into the junction (spill-back). Cleared by reset().
var blocked_exits: Dictionary = {}

## Vehicles that completely crossed each junction since reset.
var crossed: PackedInt64Array = PackedInt64Array()

var _external: Array[Dictionary] = []        # arrivals injected from outside: {approach, arrival}
var _rng := RandomNumberGenerator.new()
var _fleet_rng := RandomNumberGenerator.new() # vehicle types and later turns (never the demand)
var _junction_networks: Array[RoadNetwork] = []
var _junction_of: Dictionary = {}            # connection / approach-lane id -> junction index
var _city: bool = false
var _connections_from: Dictionary = {}       # lane id -> Array[NetConnection]
var _share_total: float = 0.0
var _segments: Dictionary = {}               # id -> SimSegment
var _lane_segments_in: Dictionary = {}       # approach id -> Array[SimSegment]
var _conflicts: Dictionary = {}              # connection id -> Array[String]
var _claims: Dictionary = {}                 # connection id -> number of claim holders
var _sources: Array[Dictionary] = []         # per approach demand source
var _next_vehicle_id: int = 0
var _collided_pairs: Dictionary = {}
var _lead_gap: float = INF
var _lead_v: float = 0.0
var _lead_id: int = -1


## A vehicle waiting to enter: its route and vehicle type are fixed when it arrives.
class Arrival:
	extends RefCounted
	var route: Array[SimSegment] = []
	var movement: String = ""
	var type: String = "car"
	var length_m: float = 4.5


## `city` = null: the one-junction simulation of Phases 3-10 on `net`. Otherwise `net` must
## be `city.full` and every junction of the city gets its own signals.
func _init(net: RoadNetwork, cfg: SimConfig, city: CityNetwork = null) -> void:
	network = net
	config = cfg
	_city = city != null
	if _city:
		_junction_networks = city.junction_networks()
		_junction_of = city.junction_of
	else:
		_junction_networks = [net]
	for jnet: RoadNetwork in _junction_networks:
		junction_signals.append(SignalState.new())
	signals = junction_signals[0]
	for t: String in cfg.vehicle_types:
		_share_total += float(cfg.vehicle_types[t]["share"])
	_build_segments()
	_build_conflicts()
	reset(cfg.seed_value)


static func for_city(city: CityNetwork, cfg: SimConfig) -> TrafficSim:
	return TrafficSim.new(city.full, cfg, city)


func is_city() -> bool:
	return _city


func junction_count() -> int:
	return _junction_networks.size()


## Clear all vehicles and metrics and restart demand with `seed_value`.
func reset(seed_value: int) -> void:
	_rng.seed = seed_value
	_fleet_rng.seed = hash([seed_value, "fleet"])
	time_s = 0.0
	vehicles.clear()
	exit_events.clear()
	blocked_exits.clear()
	_external.clear()
	for seg: SimSegment in _segments.values():
		seg.vehicles.clear()
		seg.reserved_m = 0.0
	_claims.clear()
	_collided_pairs.clear()
	_next_vehicle_id = 0
	spawned = 0
	exited = 0
	collisions = 0
	collision_log.clear()
	stop_line_overruns = 0
	total_travel_time_s = 0.0
	total_stopped_time_s = 0.0
	total_stops = 0
	crossed.resize(_junction_networks.size())
	crossed.fill(0)
	for k: int in junction_signals.size():
		junction_signals[k].setup(_junction_networks[k])
	_build_sources()


func step() -> void:
	var dt: float = config.time_step_s
	_spawn_from_demand()
	for v: SimVehicle in vehicles:
		_update_claim(v)
	for v: SimVehicle in vehicles:
		v.a = _compute_accel(v)
	var leaving: Array[SimVehicle] = []
	for v: SimVehicle in vehicles:
		_integrate(v, dt)
	for v: SimVehicle in vehicles:
		if not _advance_segments(v):
			leaving.append(v)
	for v: SimVehicle in leaving:
		_remove_vehicle(v)
	for v: SimVehicle in vehicles:
		_release_claim_if_clear(v)
		_update_vehicle_stats(v, dt)
	_detect_collisions()
	for sig: SignalState in junction_signals:
		sig.advance(dt)
	time_s += dt


func set_phase(phase_id: String, junction_index: int = 0) -> bool:
	return junction_signals[junction_index].set_phase(phase_id)


## Place a vehicle at the start of `connection_id`'s in-lane (tests, scenarios).
## `s_front` is the front-bumper position on the in lane. Returns null if there is no room.
func spawn_vehicle(connection_id: String, s_front: float, speed_mps: float) -> SimVehicle:
	var conn: NetConnection = network.get_connection(connection_id)
	if conn == null:
		return null
	return _create_vehicle(_make_arrival(conn, {}), s_front, speed_mps, config.desired_speed_mps, false)


## Number of vehicles waiting (speed < 0.5 m/s) on the in lanes of an approach.
func queue_length(approach_id: String) -> int:
	var n: int = 0
	for seg: SimSegment in _lane_segments_in.get(approach_id, []):
		for v: SimVehicle in seg.vehicles:
			if v.v < MOVING_SPEED_MPS:
				n += 1
	return n


func lane_segment(lane_id: String) -> SimSegment:
	return _segments.get(lane_id) as SimSegment


func segment(segment_id: String) -> SimSegment:
	return _segments.get(segment_id) as SimSegment


func pending_arrivals() -> int:
	var n: int = 0
	for src: Dictionary in _sources:
		n += (src["pending"] as Array).size()
	return n + _external.size()


## City mode: vehicles waiting outside the entry roads of each junction.
func pending_per_junction() -> PackedInt64Array:
	var out := PackedInt64Array()
	out.resize(_junction_networks.size())
	for src: Dictionary in _sources:
		out[src["junction"]] += (src["pending"] as Array).size()
	return out


func pending_arrivals_of(approach_id: String) -> int:
	var n: int = 0
	for src: Dictionary in _sources:
		if src.get("approach", "") == approach_id:
			n += (src["pending"] as Array).size()
	for e: Dictionary in _external:
		if e["approach"] == approach_id:
			n += 1
	return n


## Queue one vehicle that arrives at `approach_id` from outside (an upstream intersection).
## Its route is drawn from the "left"/"right" shares of `entry` (a demand entry).
## It enters when there is room, like demand-generated vehicles.
func inject_arrival(approach_id: String, entry: Dictionary) -> void:
	var conn: NetConnection = _choose_route(approach_id, entry)
	if conn != null:
		_external.append({"approach": approach_id, "arrival": _make_arrival(conn, entry)})


func mean_speed_mps() -> float:
	if vehicles.is_empty():
		return 0.0
	var total: float = 0.0
	for v: SimVehicle in vehicles:
		total += v.v
	return total / float(vehicles.size())


func conflicting(connection_id: String) -> Array[String]:
	var out: Array[String] = []
	out.assign(_conflicts.get(connection_id, []))
	return out


## Summary of the current state and cumulative metrics (cheap; safe to call every step).
func metrics() -> Dictionary:
	var queues: Dictionary = {}
	for a: NetApproach in network.approaches:
		queues[a.id] = queue_length(a.id)
	return {
		"time_s": time_s,
		"phase": signals.current_phase_id,
		"vehicles": vehicles.size(),
		"spawned": spawned,
		"exited": exited,
		"pending_arrivals": pending_arrivals(),
		"collisions": collisions,
		"stop_line_overruns": stop_line_overruns,
		"mean_speed_mps": mean_speed_mps(),
		"queues": queues,
		"mean_travel_time_s": total_travel_time_s / float(exited) if exited > 0 else 0.0,
		"mean_stopped_time_s": total_stopped_time_s / float(exited) if exited > 0 else 0.0,
		"total_stops": total_stops,
	}


## Hash of the full dynamic state; equal hashes mean (practically) identical runs.
func state_hash() -> int:
	var data := PackedFloat64Array()
	data.append(time_s)
	data.append(float(spawned))
	data.append(float(exited))
	data.append(float(collisions))
	for v: SimVehicle in vehicles:
		data.append(float(v.id))
		data.append(float(v.route_index))
		data.append(v.s)
		data.append(v.v)
	return hash(data)


# ---------------------------------------------------------------- construction

func _build_segments() -> void:
	_segments.clear()
	_lane_segments_in.clear()
	_connections_from.clear()
	for lane: NetLane in network.lanes:
		_connections_from[lane.id] = network.connections_from(lane.id)
		var seg := SimSegment.new()
		seg.setup(lane.id, SimSegment.KIND_LANE, lane.points, config.limit_lane_mps)
		_segments[lane.id] = seg
		seg.junction_index = int(_junction_of.get(lane.id, -1))
		if lane.direction == NetLane.DIR_IN:
			if not _lane_segments_in.has(lane.approach_id):
				_lane_segments_in[lane.approach_id] = [] as Array[SimSegment]
			(_lane_segments_in[lane.approach_id] as Array[SimSegment]).append(seg)
	for c: NetConnection in network.connections:
		var limit: float = config.limit_straight_mps
		if c.movement == NetConnection.LEFT:
			limit = config.limit_left_mps
		elif c.movement == NetConnection.RIGHT:
			limit = config.limit_right_mps
		var seg := SimSegment.new()
		seg.setup(c.id, SimSegment.KIND_CONNECTION, c.path, limit)
		seg.connection = c
		seg.junction_index = int(_junction_of.get(c.id, 0))
		seg.to_segment = _segments[c.to_lane_id]
		seg.signals = junction_signals[seg.junction_index]
		_segments[c.id] = seg


func _build_conflicts() -> void:
	_conflicts.clear()
	for a: NetConnection in network.connections:
		var list: Array[String] = []
		var junction: int = int(_junction_of.get(a.id, 0))
		for b: NetConnection in network.connections:
			if int(_junction_of.get(b.id, 0)) == junction and NetConflicts.reason(a, b) != "":
				list.append(b.id)
		_conflicts[a.id] = list


func _build_sources() -> void:
	_sources.clear()
	var peak: float = config.max_demand_multiplier()
	for a: NetApproach in network.approaches:
		if not config.demand.has(a.id):
			continue
		var entry: Dictionary = config.demand[a.id]
		var rate_max_per_s: float = float(entry["rate_vph"]) * peak / 3600.0
		var src: Dictionary = {
			"approach": a.id, "junction": maxi(0, (_lane_segments_in[a.id] as Array[SimSegment])[0].junction_index), "rate_max_per_s": rate_max_per_s, "next_s": INF,
			"entry": entry, "pending": [] as Array[Arrival],
		}
		if rate_max_per_s > 0.0:
			src["next_s"] = _exp_interval(rate_max_per_s)
		_sources.append(src)


func _exp_interval(rate_per_s: float) -> float:
	return -log(maxf(1.0 - _rng.randf(), 1e-12)) / rate_per_s


# ---------------------------------------------------------------------- demand

func _spawn_from_demand() -> void:
	for src: Dictionary in _sources:
		var rate_max: float = float(src["rate_max_per_s"]) * demand_scale
		if rate_max <= 0.0:
			continue
		var entry: Dictionary = src["entry"]
		var pending: Array[Arrival] = src["pending"]
		while float(src["next_s"]) <= time_s:
			var t: float = src["next_s"]
			var accept: float = float(entry["rate_vph"]) * config.demand_multiplier(t) * demand_scale / 3600.0 / rate_max
			if _rng.randf() < accept:
				var conn: NetConnection = _choose_route(src["approach"], entry)
				if conn != null:
					pending.append(_make_arrival(conn, entry))
			src["next_s"] = t + _exp_interval(rate_max)
		var still_waiting: Array[Arrival] = []
		for arrival: Arrival in pending:
			if not _try_spawn(arrival):
				still_waiting.append(arrival)
		src["pending"] = still_waiting
	var keep: Array[Dictionary] = []
	for e: Dictionary in _external:
		if not _try_spawn(e["arrival"] as Arrival):
			keep.append(e)
	_external = keep


func _choose_route(approach_id: String, entry: Dictionary) -> NetConnection:
	var r: float = _rng.randf()
	var movement: String = NetConnection.STRAIGHT
	if r < float(entry["left"]):
		movement = NetConnection.LEFT
	elif r < float(entry["left"]) + float(entry["right"]):
		movement = NetConnection.RIGHT
	var candidates: Array[NetConnection] = []
	for lane: NetLane in network.lanes_of(approach_id, NetLane.DIR_IN):
		for c: NetConnection in network.connections_from(lane.id):
			if c.movement == movement:
				candidates.append(c)
	if candidates.is_empty():
		return null
	return candidates[_rng.randi_range(0, candidates.size() - 1)]


## Vehicle type and complete route of an arriving vehicle. Uses the fleet stream only, so
## arrival times and first turns do not depend on vehicle types or network size.
func _make_arrival(conn: NetConnection, entry: Dictionary) -> Arrival:
	var arrival := Arrival.new()
	arrival.movement = conn.movement
	arrival.length_m = config.vehicle_length_m
	arrival.route = [_segments[conn.from_lane_id], _segments[conn.id], _segments[conn.to_lane_id]]
	if _share_total > 0.0:
		var r: float = _fleet_rng.randf() * _share_total
		for t: String in config.vehicle_types:
			arrival.type = t
			r -= float(config.vehicle_types[t]["share"])
			if r < 0.0:
				break
		arrival.length_m = float(config.vehicle_types[arrival.type]["length_m"])
	if _city:
		_extend_route(arrival.route, entry)
	return arrival


## Continue a route until it leaves the city: at each junction one of the movements the
## vehicle's lane allows, weighted by the turn split, avoiding junctions already visited.
func _extend_route(route: Array[SimSegment], entry: Dictionary) -> void:
	var visited: Dictionary = {route[0].junction_index: true}
	while route.back().junction_index >= 0:
		var lane: SimSegment = route.back()
		visited[lane.junction_index] = true
		var options: Array[SimSegment] = []
		var weights: Array[float] = []
		var fallback: Array[SimSegment] = []
		var total: float = 0.0
		for c: NetConnection in _connections_from[lane.id]:
			var seg: SimSegment = _segments[c.id]
			fallback.append(seg)
			if visited.has(seg.to_segment.junction_index):
				continue
			var w: float = float(entry.get(c.movement, 1.0)) + 0.001
			options.append(seg)
			weights.append(w)
			total += w
		var chosen: SimSegment
		if options.is_empty():
			chosen = fallback[_fleet_rng.randi_range(0, fallback.size() - 1)]
		else:
			var r: float = _fleet_rng.randf() * total
			chosen = options.back()
			for i: int in options.size():
				r -= weights[i]
				if r < 0.0:
					chosen = options[i]
					break
		route.append(chosen)
		route.append(chosen.to_segment)


func _try_spawn(arrival: Arrival) -> bool:
	var lane_seg: SimSegment = arrival.route[0]
	var spawn_s: float = arrival.length_m
	var speed: float = config.desired_speed_mps * 0.8
	if not lane_seg.vehicles.is_empty():
		var last: SimVehicle = lane_seg.vehicles[0]
		if last.s - last.length_m - spawn_s < config.spawn_gap_m:
			return false
		speed = minf(speed, last.v + 1.0)
	var variation: float = 1.0 + config.desired_speed_variation * (_rng.randf() * 2.0 - 1.0)
	return _create_vehicle(arrival, spawn_s, speed, config.desired_speed_mps * variation, true) != null


func _create_vehicle(arrival: Arrival, s_front: float, speed: float, desired: float, counted: bool) -> SimVehicle:
	var in_seg: SimSegment = arrival.route[0]
	for other: SimVehicle in in_seg.vehicles:
		if absf(other.s - s_front) < (other.length_m if other.s > s_front else arrival.length_m) + 0.5:
			return null
	var v := SimVehicle.new()
	v.id = _next_vehicle_id
	_next_vehicle_id += 1
	v.route = arrival.route
	v.type = arrival.type
	v.s = s_front
	v.v = speed
	v.length_m = arrival.length_m
	v.width_m = config.vehicle_width_m
	v.desired_speed_mps = desired
	v.max_accel_mps2 = config.max_accel_mps2
	v.comfort_decel_mps2 = config.comfort_decel_mps2
	if config.vehicle_types.has(arrival.type):
		var t: Dictionary = config.vehicle_types[arrival.type]
		v.width_m = t["width_m"]
		v.desired_speed_mps = desired * float(t["speed_factor"])
		v.max_accel_mps2 = t["max_accel_mps2"]
		v.comfort_decel_mps2 = t["comfort_decel_mps2"]
	v.approach_id = network.get_lane(in_seg.id).approach_id
	v.movement = arrival.movement
	v.spawn_time_s = time_s
	in_seg.insert_vehicle(v)
	vehicles.append(v)
	if counted:
		spawned += 1
	return v


# ------------------------------------------------------- claims (junction entry)

func _update_claim(v: SimVehicle) -> void:
	if v.has_claim or v.route_index % 2 == 1 or v.route_index + 1 >= v.route.size():
		return
	var seg: SimSegment = v.route[v.route_index]
	if seg.vehicles.back() != v:
		return   # only the front vehicle of a lane may claim; followers wait behind it
	var stop_s: float = seg.length_m - config.stop_line_offset_m
	var d: float = stop_s - v.s
	var decide_dist: float = v.v * v.v / (2.0 * v.comfort_decel_mps2) + 2.0 * v.v * config.time_step_s + 2.0
	var overrun: bool = v.s > stop_s + 0.5
	if d > decide_dist and not overrun:
		return
	var conn: SimSegment = v.route[v.route_index + 1]
	if _can_claim(conn, v.length_m):
		_grant_claim(v, conn)
	elif overrun:
		stop_line_overruns += 1
		_grant_claim(v, conn)


func _can_claim(conn: SimSegment, length_m: float) -> bool:
	var conn_id: String = conn.id
	if not conn.signals.is_green(conn_id):
		return false
	if not blocked_exits.is_empty() and _exit_blocked(conn.to_segment):
		return false   # never enter the junction if the exit lane is blocked (no box-blocking)
	for other: String in _conflicts[conn_id]:
		if int(_claims.get(other, 0)) > 0:
			return false
	if _city and conn.to_segment.junction_index >= 0:
		return _free_storage_m(conn.to_segment) >= length_m + STORAGE_GAP_M
	return true


## Road length left on a lane once every vehicle on it, and every vehicle already crossing
## the junction towards it, stands in the queue.
func _free_storage_m(lane: SimSegment) -> float:
	var free: float = lane.length_m - config.stop_line_offset_m - lane.reserved_m
	for v: SimVehicle in lane.vehicles:
		free -= v.length_m + STORAGE_GAP_M
	return free


func _grant_claim(v: SimVehicle, conn: SimSegment) -> void:
	v.has_claim = true
	v.claim_index = v.route_index + 1
	_claims[conn.id] = int(_claims.get(conn.id, 0)) + 1
	conn.to_segment.reserved_m += v.length_m + STORAGE_GAP_M


func _release_claim_if_clear(v: SimVehicle) -> void:
	if v.has_claim and v.route_index > v.claim_index and v.s - v.length_m >= 0.5:
		crossed[v.route[v.claim_index].junction_index] += 1
		_drop_claim(v)


func _drop_claim(v: SimVehicle) -> void:
	if v.has_claim:
		var conn_id: String = v.route[v.claim_index].id
		_claims[conn_id] = int(_claims.get(conn_id, 0)) - 1
		v.has_claim = false
		v.claim_index = -1


# ------------------------------------------------------------------- dynamics

func _compute_accel(v: SimVehicle) -> float:
	var seg: SimSegment = v.route[v.route_index]
	var v0: float = minf(v.desired_speed_mps, seg.speed_limit_mps)
	# Slow down in time for lower speed limits ahead (turns).
	var dist: float = seg.length_m - v.s
	var i: int = v.route_index + 1
	# Beyond v0^2 / (2 b) a lower limit cannot matter yet.
	while i < v.route.size() and dist < SEARCH_AHEAD_M and 2.0 * v.comfort_decel_mps2 * dist < v0 * v0:
		var lim: float = v.route[i].speed_limit_mps
		v0 = minf(v0, sqrt(lim * lim + 2.0 * v.comfort_decel_mps2 * maxf(dist, 0.0)))
		dist += v.route[i].length_m
		i += 1
	v0 = maxf(v0, 0.5)

	var interaction: float = 0.0
	_find_leader(v)
	if _lead_gap < INF:
		interaction = _interaction_term(v, _lead_gap, v.v - _lead_v)
	if v.route_index % 2 == 0 and v.route_index + 1 < v.route.size() and v.claim_index != v.route_index + 1:
		var stop_gap: float = (seg.length_m - config.stop_line_offset_m - v.s) + config.min_gap_m - 0.5
		interaction = maxf(interaction, _interaction_term(v, stop_gap, v.v))
	var accel: float = v.max_accel_mps2 * (1.0 - pow(v.v / v0, 4.0) - interaction)
	return clampf(accel, -config.max_decel_mps2, v.max_accel_mps2)


## IDM interaction term (s* / gap)^2.
func _interaction_term(v: SimVehicle, gap: float, closing_speed: float) -> float:
	var speed: float = v.v
	var s_star: float = config.min_gap_m + maxf(0.0,
			speed * config.time_headway_s + speed * closing_speed / (2.0 * sqrt(v.max_accel_mps2 * v.comfort_decel_mps2)))
	var g: float = maxf(gap, 0.1)
	return (s_star / g) * (s_star / g)


## Nearest vehicle ahead along the route; results in _lead_gap / _lead_v / _lead_id.
func _find_leader(v: SimVehicle) -> void:
	_find_route_leader(v)
	if (_city or not blocked_exits.is_empty()) and (v.route_index | 1) < v.route.size():
		_consider_siblings(v)


## Spill-back mode: vehicles standing at the start of a sibling connection (same in-lane,
## other movement) are leaders for vehicles still on the lane or at the start of theirs.
func _consider_siblings(v: SimVehicle) -> void:
	var lane_index: int = v.route_index & ~1
	var on_lane: bool = v.route_index == lane_index
	var zone: float = CITY_SIBLING_ZONE_M if _city else SIBLING_ZONE_M
	if on_lane and v.route[lane_index].length_m - v.s > SEARCH_AHEAD_M:
		return
	var in_seg: SimSegment = v.route[lane_index]
	var own_id: String = v.route[lane_index + 1].id
	for conn: NetConnection in _connections_from[in_seg.id]:
		if conn.id == own_id:
			continue
		var other: SimSegment = _segments[conn.id]
		var r: SimVehicle
		var front: float
		if not other.vehicles.is_empty():
			r = other.vehicles[0]
			front = r.s
		else:
			r = _tail_on(other) if _city else null
			if r == null:
				continue
			front = other.length_m + r.s
		var rear: float = front - r.length_m
		if rear > zone:
			continue
		var gap: float
		if on_lane:
			gap = (in_seg.length_m - v.s) + rear
		elif front > v.s:
			gap = rear - v.s
		else:
			continue
		if gap < _lead_gap:
			_lead_gap = maxf(gap, 0.0)
			_lead_v = r.v
			_lead_id = r.id


## The vehicle whose front has already left connection `conn` while its tail is still on it
## (a bus is longer than a right turn), or null.
func _tail_on(conn: SimSegment) -> SimVehicle:
	if conn.to_segment.vehicles.is_empty():
		return null
	var r: SimVehicle = conn.to_segment.vehicles[0]
	if r.s < r.length_m and r.route_index > 0 and r.route[r.route_index - 1] == conn:
		return r
	return null


func _find_route_leader(v: SimVehicle) -> void:
	_lead_gap = INF
	_lead_v = 0.0
	_lead_id = -1
	var seg: SimSegment = v.route[v.route_index]
	var idx: int = seg.vehicles.find(v)
	if idx >= 0 and idx + 1 < seg.vehicles.size():
		var lead: SimVehicle = seg.vehicles[idx + 1]
		_lead_gap = lead.s - lead.length_m - v.s
		_lead_v = lead.v
		_lead_id = lead.id
		return
	if not blocked_exits.is_empty() and v.route_index == v.route.size() - 1 and _exit_blocked(seg):
		_lead_gap = seg.length_m - v.s
		return
	var dist: float = seg.length_m - v.s
	var i: int = v.route_index + 1
	while i < v.route.size() and dist < SEARCH_AHEAD_M:
		var next_seg: SimSegment = v.route[i]
		if next_seg.vehicles.is_empty() and i == v.route.size() - 1 and not blocked_exits.is_empty() \
				and _exit_blocked(next_seg):
			_lead_gap = dist + next_seg.length_m
			return
		if not next_seg.vehicles.is_empty():
			var lead: SimVehicle = next_seg.vehicles[0]
			_lead_gap = dist + lead.s - lead.length_m
			_lead_v = lead.v
			_lead_id = lead.id
			return
		dist += next_seg.length_m
		i += 1


func _exit_blocked(out_lane_segment: SimSegment) -> bool:
	return blocked_exits.has(network.get_lane(out_lane_segment.id).approach_id)


func _integrate(v: SimVehicle, dt: float) -> void:
	var new_v: float = v.v + v.a * dt
	if new_v <= 0.0:
		# Stop within this step without driving backwards.
		var travel: float = 0.0 if v.a >= 0.0 else v.v * v.v / (2.0 * -v.a)
		v.s += minf(travel, v.v * dt)
		v.v = 0.0
	else:
		v.s += v.v * dt + 0.5 * v.a * dt * dt
		v.v = new_v


## Moves the vehicle to the next segment(s) if it passed the end. False = left the network.
func _advance_segments(v: SimVehicle) -> bool:
	while v.s >= v.route[v.route_index].length_m:
		var seg: SimSegment = v.route[v.route_index]
		if v.route_index + 1 >= v.route.size():
			return false
		seg.vehicles.erase(v)
		if v.has_claim and v.route_index == v.claim_index:
			v.route[v.route_index + 1].reserved_m -= v.length_m + STORAGE_GAP_M
		v.s -= seg.length_m
		v.route_index += 1
		v.route[v.route_index].insert_vehicle(v)
	return true


func _remove_vehicle(v: SimVehicle) -> void:
	_drop_claim(v)
	v.route[v.route_index].vehicles.erase(v)
	vehicles.erase(v)
	exit_events.append({"approach": network.get_lane(v.route.back().id).approach_id,
			"time_s": time_s, "travel_s": time_s - v.spawn_time_s})
	exited += 1
	total_travel_time_s += time_s - v.spawn_time_s
	total_stopped_time_s += v.stopped_time_s
	total_stops += v.stops


func _update_vehicle_stats(v: SimVehicle, dt: float) -> void:
	if v.v < STOPPED_SPEED_MPS:
		v.stopped_time_s += dt
		if not v._was_stopped:
			v._was_stopped = true
			v.stops += 1
	elif v.v > MOVING_SPEED_MPS:
		v._was_stopped = false


# ----------------------------------------------------------------- collisions

func _detect_collisions() -> void:
	for v: SimVehicle in vehicles:
		if _city and v.route_index % 2 == 0 and v.segment().vehicles.back() != v:
			continue   # has a leader on its own lane: checked pairwise below
		_find_leader(v)
		if _lead_gap < 0.0:
			_record_collision(v.id, _lead_id, "gap %.2f m on %s" % [_lead_gap, v.segment().id])
	if _city:
		_detect_lane_collisions()
	var in_junction: Array[SimVehicle] = []
	for v: SimVehicle in vehicles:
		if v.route_index % 2 == 1 or (v.route_index > 0 and v.s < v.length_m + 0.5):
			in_junction.append(v)
	for i: int in in_junction.size():
		for j: int in range(i + 1, in_junction.size()):
			var a: SimVehicle = in_junction[i]
			var b: SimVehicle = in_junction[j]
			var conn_a: SimSegment = _crossing(a)
			var conn_b: SimSegment = _crossing(b)
			if conn_a == conn_b or conn_a.junction_index != conn_b.junction_index:
				continue   # same connection: covered by the gap check
			if _footprints_overlap(a, b):
				_record_collision(a.id, b.id, "footprints overlap: %s s=%.1f v=%.1f claim=%s vs %s s=%.1f v=%.1f claim=%s" % [
						conn_a.id, a.s, a.v, a.has_claim, conn_b.id, b.s, b.v, b.has_claim])


## Every pair of neighbours on every lane.
func _detect_lane_collisions() -> void:
	for seg: SimSegment in _segments.values():
		if seg.kind != SimSegment.KIND_LANE:
			continue
		for i: int in seg.vehicles.size() - 1:
			var lead: SimVehicle = seg.vehicles[i + 1]
			var gap: float = lead.s - lead.length_m - seg.vehicles[i].s
			if gap < 0.0:
				_record_collision(seg.vehicles[i].id, lead.id, "gap %.2f m on %s" % [gap, seg.id])


## The connection a vehicle inside a junction is on, or has just left with its rear.
func _crossing(v: SimVehicle) -> SimSegment:
	return v.route[v.route_index if v.route_index % 2 == 1 else v.route_index - 1]


func _footprints_overlap(a: SimVehicle, b: SimVehicle) -> bool:
	var limit: float = (a.width_m + b.width_m) * 0.5
	for back_a: float in _footprint_samples(a):
		var pa: Vector2 = _position_behind(a, back_a * a.length_m)
		for back_b: float in _footprint_samples(b):
			if pa.distance_to(_position_behind(b, back_b * b.length_m)) < limit:
				return true
	return false


## Fractions of the length where the footprint is sampled with a circle of the vehicle's
## width: two for cars, more for long vehicles so that no gap opens between circles.
func _footprint_samples(v: SimVehicle) -> Array[float]:
	if v.length_m <= 6.0:
		return [0.25, 0.75]
	var out: Array[float] = []
	var n: int = ceili(v.length_m / v.width_m)
	for i: int in n:
		out.append((i + 0.5) / n)
	return out


func _position_behind(v: SimVehicle, back_m: float) -> Vector2:
	var idx: int = v.route_index
	var pos_s: float = v.s - back_m
	while pos_s < 0.0 and idx > 0:
		idx -= 1
		pos_s += v.route[idx].length_m
	return v.route[idx].position_at(pos_s)


## World position and heading of the vehicle's centre (used by the renderer).
func vehicle_pose(v: SimVehicle) -> Dictionary:
	var centre: Vector2 = _position_behind(v, v.length_m * 0.5)
	var front: Vector2 = _position_behind(v, 0.0)
	var rear: Vector2 = _position_behind(v, v.length_m)
	var heading: Vector2 = (front - rear).normalized()
	return {"position": centre, "heading": heading}


func _record_collision(id_a: int, id_b: int, detail: String) -> void:
	var key: int = mini(id_a, id_b) * 1000003 + maxi(id_a, id_b)
	if not _collided_pairs.has(key):
		_collided_pairs[key] = true
		collisions += 1
		if collision_log.size() < 20:
			collision_log.append("t=%.1f vehicles %d,%d: %s" % [time_s, id_a, id_b, detail])
