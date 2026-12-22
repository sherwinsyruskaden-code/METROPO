"""Export a trained actor network to JSON so Godot can run it (inference only).

    python -m metropo.export_policy --checkpoint <last.pt> --out <policy.json>
    python -m metropo.export_policy --run <run folder> --out-dir <policy set folder>

The second form exports every agent of a multi-agent run (`last_<junction>.pt`) to
`<junction>.json`, the layout the application reads (configs/app/app.json).

Format (schema_version 1): obs_size, n_actions, action_mode, phase_cycle and the layers
(weights `w[out][in]`, biases `b[out]`) of the tanh MLP. Policies are model checkpoints and
stay out of git (experiments/policies/ is ignored).
"""

from __future__ import annotations

import argparse
import json
from pathlib import Path
from typing import Any

import numpy as np
import torch
from torch import nn

from metropo.client import REPO_ROOT
from metropo.ppo import ActorCritic


def export_actor(
    net: ActorCritic, phase_cycle: list[str], action_mode: str = "relative"
) -> dict[str, Any]:
    layers = [m for m in net.actor if isinstance(m, nn.Linear)]
    return {
        "schema_version": 1,
        "obs_size": net.obs_size,
        "n_actions": net.n_actions,
        "action_mode": action_mode,
        "phase_cycle": phase_cycle,
        "layers": [
            {"w": layer.weight.detach().numpy().tolist(), "b": layer.bias.detach().numpy().tolist()}
            for layer in layers
        ],
    }


def forward_numpy(policy: dict[str, Any], obs: np.ndarray) -> np.ndarray:
    """Reference implementation of what the Godot PolicyNet computes."""
    x = np.asarray(obs, dtype=np.float64)
    layers = policy["layers"]
    for i, layer in enumerate(layers):
        x = np.asarray(layer["w"], dtype=np.float64) @ x + np.asarray(layer["b"], dtype=np.float64)
        if i < len(layers) - 1:
            x = np.tanh(x)
    return x


def default_phase_cycle() -> list[str]:
    cfg = json.loads((REPO_ROOT / "configs" / "rl" / "default.json").read_text())
    return list(cfg["phase_cycle"])


def main() -> None:
    p = argparse.ArgumentParser()
    source = p.add_mutually_exclusive_group(required=True)
    source.add_argument("--checkpoint", type=Path)
    source.add_argument("--run", type=Path)
    p.add_argument("--out", type=Path)
    p.add_argument("--out-dir", type=Path)
    a = p.parse_args()
    if a.run is not None:
        if a.out_dir is None:
            p.error("--run needs --out-dir")
        for path in export_run(a.run, a.out_dir):
            print(f"wrote {path}")
        return
    if a.out is None:
        p.error("--checkpoint needs --out")
    _export_file(a.checkpoint, a.out)
    print(f"wrote {a.out} ({a.out.stat().st_size} bytes)")


def _export_file(checkpoint: Path, out: Path) -> None:
    from metropo.train import load_checkpoint

    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(export_actor(load_checkpoint(checkpoint), default_phase_cycle())))


def export_run(run: Path, out_dir: Path) -> list[Path]:
    """Export each agent of a multi-agent run; returns the files written."""
    checkpoints = sorted(run.glob("last_*.pt"))
    if not checkpoints:
        raise FileNotFoundError(f"no last_<junction>.pt in {run}")
    written = []
    for c in checkpoints:
        out = out_dir / f"{c.stem.removeprefix('last_')}.json"
        _export_file(c, out)
        written.append(out)
    return written


if __name__ == "__main__":
    torch.set_num_threads(1)
    main()
