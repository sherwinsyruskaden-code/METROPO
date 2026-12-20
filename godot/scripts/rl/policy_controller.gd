class_name PolicyController
extends RlSignalController
## Runs a trained policy (PolicyNet) as a signal controller, e.g. in the visual app.
## Every `decision_interval_s` it builds the observation, picks the greedy action and
## requests the corresponding phase; min green and all-red clearance are enforced by the
## base classes, exactly as in training (RlEnvironment).

var decision_interval_s: float = 5.0

var _policy: PolicyNet
var _observation: RlObservation
var _steps_since_decision: int = 0


func controller_name() -> String:
	return "ppo"


## Returns false (and fills `errors`) when the policy does not fit the environment.
func attach(net: RoadNetwork, policy: PolicyNet, obs: RlObservation, min_green: float, intergreen: float, interval_s: float) -> bool:
	_policy = policy
	_observation = obs
	decision_interval_s = interval_s
	setup(net, min_green, intergreen)
	phase_order.assign(policy.phase_cycle)
	if policy.action_mode != "relative" or obs.names().size() != policy.obs_size or policy.n_actions != phase_order.size():
		errors.append("E_POLICY: policy shape or action mode does not match the environment")
		return false
	return true


func _on_reset() -> void:
	super._on_reset()
	_steps_since_decision = 0


## Decides BEFORE the base class advances its timers, from the same state RlEnvironment
## observes at the start of a decision, so training and visual behaviour match exactly.
func update(sim: TrafficSim) -> void:
	if _started:
		if _steps_since_decision == 0:
			var action: int = _policy.act(_observation.build(sim, self))
			var base: int = phase_order.find(effective_phase_id())
			request_phase(phase_order[(base + action) % phase_order.size()])
		_steps_since_decision = (_steps_since_decision + 1) % maxi(1, int(round(decision_interval_s / sim.config.time_step_s)))
	super.update(sim)
