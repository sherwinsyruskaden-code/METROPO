extends SceneTree
## Tests for policy inference in Godot (PolicyNet, PolicyController). Run:
##   godot --headless --path godot --script res://tests/test_policy.gd
## The fixture holds a seeded random actor exported by Python plus the logits PyTorch
## computed for one observation: a cross-language parity check.

const FIXTURE: String = "res://tests/fixtures/policy_tiny.json"
const NETWORK: String = "res://../configs/networks/four_way_intersection.json"

var _failures: int = 0
var _checks: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if ok:
		print("  PASS  ", what)
	else:
		_failures += 1
		print("  FAIL  ", what)


func _run() -> void:
	print("== METROPO test_policy ==")
	var fx: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FIXTURE)) as Dictionary
	var policy: PolicyNet = PolicyNet.load_file(FIXTURE)
	_check(policy.errors.is_empty() and policy.obs_size == 28 and policy.n_actions == 6, "fixture policy loads (28 inputs, 6 actions)")
	var obs: Array[float] = []
	for v: Variant in fx["test_obs"] as Array:
		obs.append(float(v))
	var logits: PackedFloat64Array = policy.logits(obs)
	var expected: Array = fx["expected_logits"] as Array
	var worst: float = 0.0
	for i: int in expected.size():
		worst = maxf(worst, absf(logits[i] - float(expected[i])))
	_check(worst < 1e-5, "logits match PyTorch (max difference %s)" % String.num(worst, 10))
	_check(policy.act(obs) == int(fx["expected_action"]), "greedy action matches PyTorch")
	_check(PolicyNet.load_file("res://tests/fixtures/missing.json").errors.size() == 1, "missing policy file is reported")
	var bad: PolicyNet = PolicyNet.new()
	bad._from_dict({"schema_version": 1, "obs_size": 3, "n_actions": 2, "layers": [{"w": [[1.0, 2.0]], "b": [0.0]}]})
	_check(not bad.errors.is_empty(), "layer shapes that do not chain are rejected")
	_test_controller(policy)
	print("== %d checks, %d failed ==" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _make(policy: PolicyNet) -> Dictionary:
	var net: RoadNetwork = NetworkLoader.load_file(NETWORK)
	var env: RlEnvironment = RlEnvironment.create()
	var obs := RlObservation.new()
	obs.setup(net, env.phase_cycle, env.detector_range_m, env.queue_cap)
	var ctrl := PolicyController.new()
	var ok: bool = ctrl.attach(net, policy, obs, env.min_green_s, env.intergreen_s, env.decision_interval_s)
	var cfg: SimConfig = Scenario.load_file("res://../configs/scenarios/medium_balanced.json").make_config(Evaluation.BASE_CONFIG)
	var sim := TrafficSim.new(net, cfg)
	sim.reset(1)
	ctrl.reset()
	return {"ok": ok, "ctrl": ctrl, "sim": sim, "obs": obs, "env": env}


func _test_controller(policy: PolicyNet) -> void:
	var a: Dictionary = _make(policy)
	_check(bool(a["ok"]), "policy attaches to the environment")
	var ctrl: PolicyController = a["ctrl"]
	var sim: TrafficSim = a["sim"]
	var phases: Dictionary = {}
	for i: int in 3000:   # 300 s
		ctrl.update(sim)
		sim.step()
		phases[sim.signals.current_phase_id] = true
	_check(sim.collisions == 0 and sim.stop_line_overruns == 0, "policy-driven run: 0 collisions, 0 overruns")
	_check(ctrl.switches >= 2 and sim.exited >= 10, "policy-driven run changes phases and serves traffic (%d switches, %d exited)" % [ctrl.switches, sim.exited])
	var b: Dictionary = _make(policy)
	var sim_b: TrafficSim = b["sim"]
	for i: int in 3000:
		(b["ctrl"] as PolicyController).update(sim_b)
		sim_b.step()
	_check(sim_b.state_hash() == sim.state_hash(), "policy-driven run is deterministic")
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FIXTURE)) as Dictionary
	raw["obs_size"] = 27
	var mismatched: PolicyNet = PolicyNet.new()
	mismatched._from_dict(raw)
	var bad: Dictionary = _make(mismatched)
	_check(not bool(bad["ok"]) and not (bad["ctrl"] as PolicyController).errors.is_empty() or not mismatched.errors.is_empty(), "policy with the wrong observation size is rejected")
