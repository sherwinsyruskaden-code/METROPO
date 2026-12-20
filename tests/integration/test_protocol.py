"""Protocol-level tests against the real Godot server (interfaces/README.md)."""

import json
import socket
import subprocess
import time

import pytest

from metropo.client import PROTOCOL_VERSION, GodotClient, ProtocolError, find_godot

pytestmark = pytest.mark.godot


@pytest.fixture(scope="module")
def client():
    c = GodotClient()
    yield c
    c.close()


def test_hello(client):
    h = client.hello
    assert h["protocol"] == PROTOCOL_VERSION
    assert h["intersections"] == ["I0"]
    spec = h["spec"]["I0"]
    assert spec["obs_size"] == len(spec["obs_names"]) == 28
    assert spec["n_actions"] == len(spec["action_names"]) == 6


def test_errors_do_not_kill_server(client):
    with pytest.raises(ProtocolError):
        client.request({"cmd": "nonsense"})
    with pytest.raises(ProtocolError):
        client.request({"cmd": "step", "actions": {"I0": 0}})  # before reset
    client.request({"cmd": "reset", "seed": 1})
    with pytest.raises(ProtocolError):
        client.request({"cmd": "step", "actions": {"I0": 42}})
    with pytest.raises(ProtocolError):
        client.request({"cmd": "step", "actions": {"WRONG": 0}})
    with pytest.raises(ProtocolError):
        client.request({"cmd": "reset", "seed": 1, "scenario": "nope"})
    reply = client.request({"cmd": "reset", "seed": 1})
    assert reply["ok"]


def test_malformed_json_is_reported():
    c = GodotClient()
    try:
        c._file.write("this is not json\n")
        c._file.flush()
        reply = json.loads(c._file.readline())
        assert reply["ok"] is False
        assert c.request({"cmd": "hello"})["protocol"] == PROTOCOL_VERSION
    finally:
        c.close()


def test_loopback_only_and_single_client():
    c = GodotClient()
    try:
        # the server stops listening after the first client: a second connect must fail
        port = c._sock.getpeername()[1]
        assert c._sock.getpeername()[0] == "127.0.0.1"
        with pytest.raises(OSError):
            socket.create_connection(("127.0.0.1", port), timeout=1).recv(1)
    finally:
        c.close()


def test_server_exits_after_close():
    c = GodotClient()
    proc = c._proc
    c.close()
    assert proc.poll() is not None


def test_server_exits_on_disconnect():
    c = GodotClient()
    proc = c._proc
    c._file.close()
    c._sock.close()
    deadline = time.monotonic() + 15
    while proc.poll() is None and time.monotonic() < deadline:
        time.sleep(0.1)
    assert proc.poll() == 0


def test_missing_godot_is_reported():
    with pytest.raises(FileNotFoundError):
        GodotClient(godot_exe=r"C:\definitely\not\here\godot.exe")


def test_godot_discoverable():
    assert find_godot() is not None
    assert subprocess is not None
