class_name PolicyNet
extends RefCounted
## Inference-only copy of a trained actor network (tanh MLP), loaded from the JSON written
## by python/metropo/export_policy.py. Training stays in Python; Godot only evaluates.

var errors: Array[String] = []
var obs_size: int = 0
var n_actions: int = 0
var action_mode: String = "relative"
var phase_cycle: Array[String] = []

var _weights: Array = []   # per layer: Array of rows (out x in), each a PackedFloat64Array
var _biases: Array = []    # per layer: PackedFloat64Array


static func load_file(path: String) -> PolicyNet:
	var p := PolicyNet.new()
	var real_path: String = NetworkLoader.resolve_path(path)
	if not FileAccess.file_exists(real_path):
		p.errors.append("E_POLICY: file not found: %s" % real_path)
		return p
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(real_path)) != OK or typeof(json.data) != TYPE_DICTIONARY:
		p.errors.append("E_POLICY: invalid JSON in %s" % real_path)
		return p
	p._from_dict(json.data as Dictionary)
	return p


func _from_dict(d: Dictionary) -> void:
	if int(d.get("schema_version", 0)) != 1:
		errors.append("E_POLICY: unsupported schema_version")
		return
	obs_size = int(d.get("obs_size", 0))
	n_actions = int(d.get("n_actions", 0))
	action_mode = str(d.get("action_mode", "relative"))
	for p: Variant in d.get("phase_cycle", []) as Array:
		phase_cycle.append(str(p))
	var layers: Array = d.get("layers", []) as Array
	var expected_in: int = obs_size
	for layer: Variant in layers:
		var w: Array = (layer as Dictionary).get("w", []) as Array
		var b: Array = (layer as Dictionary).get("b", []) as Array
		if w.is_empty() or w.size() != b.size() or (w[0] as Array).size() != expected_in:
			errors.append("E_POLICY: layer shapes do not chain from the observation size")
			return
		var rows: Array = []
		for row: Variant in w:
			rows.append(PackedFloat64Array(row as Array))
		_weights.append(rows)
		_biases.append(PackedFloat64Array(b))
		expected_in = w.size()
	if layers.is_empty() or expected_in != n_actions:
		errors.append("E_POLICY: last layer must output n_actions values")


## Action logits for one observation (tanh between layers, linear output).
func logits(obs: Array[float]) -> PackedFloat64Array:
	var x := PackedFloat64Array(obs)
	for li: int in _weights.size():
		var rows: Array = _weights[li]
		var bias: PackedFloat64Array = _biases[li]
		var y := PackedFloat64Array()
		y.resize(rows.size())
		for o: int in rows.size():
			var row: PackedFloat64Array = rows[o]
			var acc: float = bias[o]
			for i: int in row.size():
				acc += row[i] * x[i]
			y[o] = acc if li == _weights.size() - 1 else tanh(acc)
		x = y
	return x


## Greedy action (index of the largest logit; lowest index wins ties).
func act(obs: Array[float]) -> int:
	var l: PackedFloat64Array = logits(obs)
	var best: int = 0
	for i: int in range(1, l.size()):
		if l[i] > l[best]:
			best = i
	return best
