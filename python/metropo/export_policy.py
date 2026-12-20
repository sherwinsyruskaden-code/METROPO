"""Export a trained actor network to JSON so Godot can run it (inference only).

    python -m metropo.export_policy --checkpoint <last.pt> --out <policy.json>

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
    p.add_argument("--checkpoint", type=Path, required=True)
    p.add_argument("--out", type=Path, required=True)
    a = p.parse_args()
    from metropo.train import load_checkpoint

    net = load_checkpoint(a.checkpoint)
    a.out.parent.mkdir(parents=True, exist_ok=True)
    a.out.write_text(json.dumps(export_actor(net, default_phase_cycle())))
    print(f"wrote {a.out} ({a.out.stat().st_size} bytes)")


if __name__ == "__main__":
    torch.set_num_threads(1)
    main()
