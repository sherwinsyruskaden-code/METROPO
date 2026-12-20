"""Write the cross-language parity fixture used by godot/tests/test_policy.gd.

A randomly initialised (untrained, seeded) actor, its JSON export, one observation and the
logits PyTorch computes for it. Re-run only if the export format changes.
"""

import json
from pathlib import Path

import numpy as np
import torch

from metropo.export_policy import default_phase_cycle, export_actor, forward_numpy
from metropo.ppo import ActorCritic

torch.manual_seed(123)
net = ActorCritic(28, 6, [16, 16])
for p in net.actor.parameters():  # non-trivial output weights so logits are distinct
    torch.nn.init.normal_(p, std=0.5)
policy = export_actor(net, default_phase_cycle())
obs = np.random.default_rng(7).random(28).astype(np.float32)
with torch.no_grad():
    logits = net.actor(torch.as_tensor(obs)).numpy().astype(np.float64)
assert np.allclose(logits, forward_numpy(policy, obs), atol=1e-5)
policy["test_obs"] = obs.tolist()
policy["expected_logits"] = logits.tolist()
policy["expected_action"] = int(np.argmax(logits))
out = Path(__file__).resolve().parents[1] / "godot" / "tests" / "fixtures" / "policy_tiny.json"
out.write_text(json.dumps(policy))
print("wrote", out, "action", policy["expected_action"])
