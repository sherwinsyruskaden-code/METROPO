class_name SignalState
extends RefCounted
## Which movements currently have a green signal. Phase 3 only needs the state:
## the phase is set from outside (set_phase). Choosing phases over time is the job of
## controllers (Phase 4). "" means all red. There is no yellow or timing here.

var current_phase_id: String = ""
var time_in_phase_s: float = 0.0

var _phase_ids: Array[String] = []
var _green_connections: Dictionary = {}   # phase id -> {connection id: true}


func setup(net: RoadNetwork) -> void:
	_phase_ids.clear()
	_green_connections.clear()
	for p: NetSignalPhase in net.signal_phases:
		_phase_ids.append(p.id)
		var greens: Dictionary = {}
		for gid: String in p.green_group_ids:
			var g: NetSignalGroup = net.get_group(gid)
			if g != null:
				for cid: String in g.connection_ids:
					greens[cid] = true
		_green_connections[p.id] = greens
	current_phase_id = ""
	time_in_phase_s = 0.0


func phase_ids() -> Array[String]:
	return _phase_ids


## Select the active phase ("" = all red). Returns false for an unknown phase.
func set_phase(phase_id: String) -> bool:
	if phase_id != "" and not _green_connections.has(phase_id):
		return false
	if phase_id != current_phase_id:
		time_in_phase_s = 0.0
	current_phase_id = phase_id
	return true


func is_green(connection_id: String) -> bool:
	if current_phase_id == "":
		return false
	return (_green_connections[current_phase_id] as Dictionary).has(connection_id)


func advance(dt_s: float) -> void:
	time_in_phase_s += dt_s
