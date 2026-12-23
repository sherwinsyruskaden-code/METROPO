extends SceneTree
## Phase 16 audit of the engine fix 0f0375c (followers now see the tail of a vehicle whose
## front has just left a turn). Runs the grid with the OLD behaviour, as in Phase 15
## training, and counts at every step how the FIXED rule would have changed the driving.
##   godot --headless --path godot --script res://tools/audit_tail_fix.gd -- --out=<file.json>
##     --scenario=<id> --controller=<fixed_time|actuated|policy set dir|policy file> [--seed=1] [--fixed]
## --fixed drives with the corrected rule instead (then the counts describe that run).


class AuditSim:
	extends TrafficSim
	var old_rule: bool = true
	var hide_tails: bool = false
	var used_tail: SimVehicle = null
	var vehicle_steps: int = 0
	var tail_seen_steps: int = 0        # a tail is among the possible leaders
	var changed_steps: int = 0          # the acceleration differs between the two rules
	var changed_1mps2_steps: int = 0
	var changed_by_long_steps: int = 0  # ... because of a truck or bus
	var overlap_steps: int = 0          # follower's front beyond the tail it cannot see
	var affected: Dictionary = {}       # vehicle id -> true

	func _tail_on(conn: SimSegment) -> SimVehicle:
		if hide_tails:
			return null
		var r: SimVehicle = super(conn)
		if r != null:
			used_tail = r
		return r

	func _compute_accel(v: SimVehicle) -> float:
		vehicle_steps += 1
		used_tail = null
		hide_tails = false
		var with_tail: float = super(v)
		var tail: SimVehicle = used_tail
		var is_leader: bool = tail != null and _lead_id == tail.id
		var gap: float = _lead_gap
		hide_tails = old_rule
		if not is_leader:
			return with_tail
		tail_seen_steps += 1
		hide_tails = true
		var without: float = super(v)
		hide_tails = old_rule
		if absf(with_tail - without) > 1e-6:
			changed_steps += 1
			affected[v.id] = true
			changed_1mps2_steps += int(absf(with_tail - without) > 1.0)
			changed_by_long_steps += int(tail.length_m > 6.0)
			overlap_steps += int(gap <= 0.0)
		return without if old_rule else with_tail


func _initialize() -> void:
	var a: Dictionary = {"--seed": "1", "--out": "", "--scenario": "medium_balanced", "--controller": "actuated"}
	var fixed: bool = false
	for arg: String in OS.get_cmdline_user_args():
		var kv: PackedStringArray = arg.split("=", true, 1)
		if kv.size() == 2:
			a[kv[0]] = kv[1]
		fixed = fixed or arg == "--fixed"
	var env := CityEnvironment.create("res://../configs/rl/grid2x2.json")
	var kind: String = a["--controller"]
	var baseline: String = kind if kind in ["fixed_time", "actuated"] else ""
	env.reset(int(a["--seed"]), a["--scenario"], baseline)
	var sim := AuditSim.new(env.city.full, env.sim.config, env.city)
	sim.old_rule = not fixed
	sim.hide_tails = not fixed
	sim.reset(int(a["--seed"]))
	env.sim = sim
	for c: SignalController in env._active:
		c.reset()
		c.update(sim)
	var nets: Array[PolicyNet] = []
	if baseline == "":
		for id: String in env.ids:
			var f: String = kind if kind.ends_with(".json") else "%s/%s.json" % [kind, id]
			nets.append(PolicyNet.load_file("res://../" + f))
			if not nets.back().errors.is_empty():
				print(nets.back().errors)
				quit(1)
				return
	var result: Dictionary = {}
	var total: float = 0.0
	while not env._done:
		var obs: Dictionary = env.observations()
		var actions: Dictionary = {}
		for k: int in env.ids.size():
			actions[env.ids[k]] = 0 if baseline != "" else nets[k].act(obs[env.ids[k]])
		result = env.step(actions)
		for id: String in env.ids:
			total += float(result["reward"][id])
	var out: Dictionary = {
		"scenario": a["--scenario"], "controller": kind, "seed": int(a["--seed"]), "rule": "fixed" if fixed else "old",
		"return": total, "vehicles": sim.spawned, "collisions": sim.collisions, "vehicle_steps": sim.vehicle_steps,
		"tail_is_leader_steps": sim.tail_seen_steps, "changed_steps": sim.changed_steps,
		"changed_by_more_than_1_mps2_steps": sim.changed_1mps2_steps, "changed_by_truck_or_bus_steps": sim.changed_by_long_steps,
		"overlap_steps": sim.overlap_steps, "vehicles_affected": sim.affected.size(),
	}
	print(JSON.stringify(out))
	if a["--out"] != "":
		var f: FileAccess = FileAccess.open(a["--out"], FileAccess.WRITE)
		f.store_string(JSON.stringify(out, "  "))
	quit(0)
