"""Client for the Godot RL protocol (see interfaces/README.md).

Starts a headless Godot process that serves the simulation on 127.0.0.1 and exchanges
one JSON object per line, strictly request/response.
"""

from __future__ import annotations

import json
import os
import shutil
import socket
import subprocess
import time
from pathlib import Path
from typing import Any

PROTOCOL_VERSION = 1
REPO_ROOT = Path(__file__).resolve().parents[2]


class ProtocolError(RuntimeError):
    """The server reported an error or violated the protocol."""


def find_godot(explicit: str | None = None) -> str | None:
    """Godot executable: explicit argument, then $METROPO_GODOT, then `godot` on PATH."""
    candidate = explicit or os.environ.get("METROPO_GODOT")
    if candidate:
        return candidate if Path(candidate).exists() else None
    return shutil.which("godot")


def _free_port() -> int:
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        return int(s.getsockname()[1])


class GodotClient:
    def __init__(
        self,
        godot_exe: str | None = None,
        timeout_s: float = 60.0,
        project: Path | None = None,
        config: str | None = None,
    ) -> None:
        exe = find_godot(godot_exe)
        if exe is None:
            raise FileNotFoundError("Godot not found: set METROPO_GODOT or pass godot_exe")
        self._timeout_s = timeout_s
        port = _free_port()
        project_dir = project or REPO_ROOT / "godot"
        self._proc = subprocess.Popen(
            [
                exe,
                "--headless",
                "--path",
                str(project_dir),
                "--script",
                "res://tools/rl_server.gd",
                "--",
                f"--port={port}",
                *([f"--config={config}"] if config else []),
            ],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
        self._sock = self._connect(port)
        self._file = self._sock.makefile("rw", encoding="utf-8", newline="\n")
        hello = self.request({"cmd": "hello"})
        if hello.get("protocol") != PROTOCOL_VERSION:
            self.close()
            raise ProtocolError(
                f"protocol mismatch: server {hello.get('protocol')}, client {PROTOCOL_VERSION}"
            )
        self.hello = hello

    def _connect(self, port: int) -> socket.socket:
        deadline = time.monotonic() + self._timeout_s
        while time.monotonic() < deadline:
            if self._proc.poll() is not None:
                raise ProtocolError(f"Godot exited early with code {self._proc.returncode}")
            try:
                sock = socket.create_connection(("127.0.0.1", port), timeout=1.0)
                sock.settimeout(self._timeout_s)
                sock.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
                return sock
            except OSError:
                time.sleep(0.05)
        self._proc.kill()
        raise TimeoutError("could not connect to the Godot server")

    def request(self, message: dict[str, Any]) -> dict[str, Any]:
        self._file.write(json.dumps(message) + "\n")
        self._file.flush()
        line = self._file.readline()
        if not line:
            raise ProtocolError("connection closed by the server")
        reply: dict[str, Any] = json.loads(line)
        if not reply.get("ok", False):
            raise ProtocolError(str(reply.get("error", "unknown error")))
        return reply

    def close(self) -> None:
        try:
            if self._proc.poll() is None:
                self.request({"cmd": "close"})
        except (OSError, ProtocolError, ValueError):
            pass
        finally:
            try:
                self._sock.close()
            except OSError:
                pass
            try:
                self._proc.wait(timeout=10)
            except subprocess.TimeoutExpired:
                self._proc.kill()
                self._proc.wait()

    def __enter__(self) -> GodotClient:
        return self

    def __exit__(self, *exc: object) -> None:
        self.close()
