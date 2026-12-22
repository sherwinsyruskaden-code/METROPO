extends SceneTree
## RL protocol server: exposes RlEnvironment to a Python client over loopback TCP, one JSON
## object per line (see interfaces/README.md). Run (headless):
##   godot --headless --path godot --script res://tools/rl_server.gd -- --port=47000
## `--config=<name>` picks configs/rl/<name>.json. With "city_network" in it the server
## runs a connected city (CityEnvironment), otherwise the Phase 5-10 environments.
## Accepts a single client, answers strictly request/response, exits on `close`,
## disconnect, or 120 s without a request.

const PROTOCOL: int = 1
const IDLE_TIMEOUT_MS: int = 120000
const ACCEPT_TIMEOUT_MS: int = 30000

var _env: Variant   # CorridorEnvironment or CityEnvironment (same interface)
var _peer: StreamPeerTCP
var _buffer: String = ""


func _initialize() -> void:
	_serve.call_deferred()


func _serve() -> void:
	var port: int = 0
	var config_path: String = "res://../configs/rl/default.json"
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--port="):
			port = int(arg.substr(7))
		elif arg.begins_with("--config="):
			config_path = "res://../configs/rl/%s.json" % arg.substr(9).get_file().get_basename()
	if port <= 0:
		push_error("rl_server: --port=<n> is required")
		quit(2)
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(NetworkLoader.resolve_path(config_path)))
	if typeof(parsed) == TYPE_DICTIONARY and (parsed as Dictionary).has("city_network"):
		_env = CityEnvironment.create(config_path)
	else:
		_env = CorridorEnvironment.create(config_path)
	if not _env.errors.is_empty():
		push_error("rl_server: %s" % [_env.errors])
		quit(2)
		return
	var server := TCPServer.new()
	if server.listen(port, "127.0.0.1") != OK:
		push_error("rl_server: cannot listen on 127.0.0.1:%d" % port)
		quit(2)
		return
	var waited: int = 0
	while not server.is_connection_available():
		OS.delay_msec(5)
		waited += 5
		if waited > ACCEPT_TIMEOUT_MS:
			push_error("rl_server: no client connected")
			quit(3)
			return
	_peer = server.take_connection()
	_peer.set_no_delay(true)
	server.stop()   # one client only
	var last_request_ms: int = Time.get_ticks_msec()
	var running: bool = true
	while running:
		_peer.poll()
		if _peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			break
		var n: int = _peer.get_available_bytes()
		if n > 0:
			_buffer += _peer.get_utf8_string(n)
			last_request_ms = Time.get_ticks_msec()
			while running and _buffer.contains("\n"):
				var i: int = _buffer.find("\n")
				var line: String = _buffer.substr(0, i).strip_edges()
				_buffer = _buffer.substr(i + 1)
				if line != "":
					running = _handle(line)
		else:
			if Time.get_ticks_msec() - last_request_ms > IDLE_TIMEOUT_MS:
				break
			OS.delay_usec(100)
	_peer.disconnect_from_host()
	quit(0)


## Returns false when the server should stop.
func _handle(line: String) -> bool:
	var json := JSON.new()
	if json.parse(line) != OK or typeof(json.data) != TYPE_DICTIONARY:
		_send({"ok": false, "error": "request is not a JSON object"})
		return true
	var req: Dictionary = json.data as Dictionary
	match str(req.get("cmd", "")):
		"hello":
			_send({"ok": true, "protocol": PROTOCOL, "intersections": _env.ids, "spec": _env.spec()})
		"reset":
			if not _env.reset(int(req.get("seed", 0)), str(req.get("scenario", "")), str(req.get("controller", ""))):
				_send({"ok": false, "error": "reset failed: %s" % [_env.errors]})
			else:
				_send({"ok": true, "obs": _env.observations(), "info": _env.reset_info()})
		"step":
			var actions: Variant = req.get("actions", null)
			if typeof(actions) != TYPE_DICTIONARY:
				_send({"ok": false, "error": "actions must be an object keyed by intersection id"})
				return true
			var r: Dictionary = _env.step(actions as Dictionary)
			if r.has("error"):
				_send({"ok": false, "error": r["error"]})
			else:
				_send({"ok": true, "obs": r["obs"], "reward": r["reward"],
						"terminated": r["terminated"], "truncated": r["truncated"], "info": r["info"]})
		"close":
			_send({"ok": true})
			return false
		_:
			_send({"ok": false, "error": "unknown cmd '%s'" % str(req.get("cmd", ""))})
	return true


func _send(msg: Dictionary) -> void:
	_peer.put_data((JSON.stringify(msg) + "\n").to_utf8_buffer())
