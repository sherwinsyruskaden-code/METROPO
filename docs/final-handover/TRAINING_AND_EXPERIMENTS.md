# Training and experiments

Every major experiment: what was tested, how, and what came out. Terms are explained in the [learning guide](REINFORCEMENT_LEARNING_GUIDE.md), where section 7 also lists the settings.

## 1. The ground rules
- **Hardware for everything:** laptop with AMD Ryzen 7 7840HS, 16 GB memory, RTX 4060 Laptop GPU (8 GB), Windows 11. Training used the **processor only**. Other programs were often open, so running times are approximate properties of the machine.
- **Software (Phase 16):** Godot 4.8, Python 3.11.9, PyTorch 2.16.0 (CPU), NumPy 2.4.6.
- **One training program at a time.**
- **An episode** is 1800 s of traffic with 360 decisions per junction.
- **The last checkpoint is used**, never the best-looking one, because choosing by training results is unreliable here.

### Training is not evaluation
| | Training | Evaluation |
|---|---|---|
| Purpose | change the network | measure it |
| Actions | drawn at random by probability | most likely one (greedy) |
| Traffic seeds | training seeds | other seeds, the same for every controller |
| Curve or number means | rough progress; mixed with how hard the drawn scenarios were | the result |

A rising training curve is therefore not evidence that a controller is good.

### What a seed fixes
The **training seed** decides the random starting weights (if any), which traffic is drawn and which actions are tried. The **evaluation seed** decides the test traffic. Two training runs that differ only in their seed are two attempts at the same method. How far they lie apart shows how much luck is involved.

## 2. All training runs
| Experiment | Runs | Agents | Updates x episodes | Episodes per run | Time per run |
|---|---|---|---|---|---|
| Phase 6 trials (run 1, 2, 3) | 3 | 1 | 44 / 40 / 40 x 2 | 88 / 80 / 80 | about 9 min |
| Phase 6 and 7 PPO (seeds 1, 2, 3) | 3 | 1 | 300 x 2 | 600 | 67 / 53 / 65 min |
| Phase 8 independent PPO | 1 | 3 | 100 x 2 | 200 | 40 min |
| Phase 9 independent PPO | 3 | 3 | 100 x 2 | 200 | 59 to 67 min |
| Phase 9 MAPPO | 3 | 3 | 100 x 2 | 200 | 52 to 58 min |
| Phase 10 MAPPO, lower rate | 3 | 3 | 100 x 2 | 200 | 56 to 65 min |
| Phase 15 independent PPO, MAPPO | 3 + 3 | 4 | 50 x 6 | 300 | 39 to 41 min |
| Phase 16 independent PPO, MAPPO | 3 + 3 | 4 | 50 x 6 | 300 | 39 to 45 min |
| **Total** | **28** | | | **7,648 episodes** | **21.2 h** |

7,648 episodes of 1800 s are 3,824 simulated hours. Four-agent runs simulate six episodes at once, which is why they need less time for more traffic.

## 3. The experiments

### Phase 3: speed of the engine
One simulated hour took 7.1 s at 300 vehicles per hour and approach (about 500 times real time) and 44 to 50 s at three times that demand. No collisions. *Learned:* training on a laptop is feasible.

### Phase 4: the two ordinary controllers
- **Tested:** fixed-time against actuated; 5 scenarios x 3 seeds x 2 controllers = 30 episodes.
- **Result:** actuated control had shorter travel times and left fewer vehicles unserved, except that travel time was longer under heavy balanced traffic, where the junction is full anyway.
- **Successful:** yes, this set the bar for all later work.

### Phase 6: single-junction PPO
- **Tested:** can PPO learn to control one junction? Environment: one isolated junction, cars only, five scenarios.

| Run | Change | Result |
|---|---|---|
| 1 | first attempt: learning rate 3e-4, 4 passes, free phase choice, shared gradient limit | nothing learned, still guessing (entropy 1.79) |
| 2 | separate gradient limits, rewards x 0.1, learning rate 5e-4, 8 passes | began to decide, far worse than the baselines |
| 3 | actions "keep or advance" with a preference to keep | medium traffic clearly better than run 2, still behind the baselines after 40 updates |
| 4 | learning rate 7e-4, 300 updates | the agent used from then on |

- **Evaluation:** 5 scenarios x 5 seeds x 3 controllers = 75 episodes. Run 4 had a better return than both baselines in four scenarios; with light traffic, actuated control was slightly better.
- **Learned:** how actions are defined mattered as much as the algorithm.

### Phase 7: is it repeatable?
- **Tested:** three training seeds (run 4 plus two new ones) on 15 traffic seeds: 375 episodes.
- **Result, against actuated control:** travel time 26 s shorter with medium, 20 s with north-south and 12 s with rush-hour traffic; no difference with light traffic. With heavy traffic better travel time but 24 more vehicles unserved.
- **Learned:** seed 2 was much weaker than 1 and 3 under heavy traffic. One run says little about a method.
- **Successful:** yes, on one junction.

### Phase 8: independent agents in a row
- **Tested:** does further training help on a corridor of three junctions? One run, learning rate 3e-4, starting from run 4; 160 test episodes.
- **Result:** the further-trained agents did not beat the unchanged copied policy.
- **Successful:** the system worked; the hoped-for gain did not appear. Only one run, so no claim about the method.

### Phase 9: MAPPO against independent PPO, corridor with spill-back
- **Tested:** three runs each, six scenarios, 324 episodes.
- **Result:** no consistent advantage for MAPPO, neither beat the copied policy, one MAPPO run collapsed on the east-west scenario (return -9029 against about -2200 for the other two).
- **Learned:** averages of three runs can be ruled by one bad run.

### Phase 10: gentler learning and unseen traffic
- **Tested:** MAPPO with an actor learning rate of 1e-4 instead of 3e-4 (three runs); all controllers on four new scenarios (288 episodes) and the old ones (432, of which 324 reused).
- **Result:** the gentler runs beat the earlier MAPPO runs in all ten scenarios and actuated control in nine. Against the copied policy: better in one, worse in two, undecided in seven.
- **Limits:** independent PPO was not repeated with the lower rate; the rate was chosen after seeing Phase 9.
- **Learned:** the learning rate mattered more than the choice of algorithm. The 2 x 2 grid used 1e-4 from the start.

### Phase 15: four agents on the connected grid
- **Tested:** independent PPO and MAPPO, seeds 1 to 3, seven training and four unseen scenarios, six traffic seeds, 594 episodes.
- **Result at the time:** MAPPO better in 9 of 11 scenarios; neither beat the copied policy.
- **Weaknesses:** trained on the engine with the bus bug; three runs per method; uncertainty measured over traffic seeds, not over training runs.
- **Successful:** technically yes. The conclusion about MAPPO **did not hold**.

### Phase 16: the final validation
- **Tested:** the same comparison again on the corrected engine with new training seeds 4 to 6 and new traffic seeds 2000 to 2009. The plan was committed first.
- **Controllers:** 2 baselines, 3 copied policies, 6 earlier and 6 new four-agent runs = 17. With 11 scenarios and 10 seeds: **1870 episodes**, no collisions.
- **Result:** MAPPO not shown to be better; details in [the findings](FINAL_RESULTS_AND_RESEARCH_FINDINGS.md).
- **Extra check:** 154 episodes with drawn instead of greedy actions, planned only after the results were known and therefore marked *exploratory*.
- **Successful:** yes. It answered the question, and it corrected an earlier statement of this project.

## 4. Scenarios of the final evaluation
| Used in training | Never used in training |
|---|---|
| light, medium and heavy balanced; strong north-south; rush hour; hotspot north-west; east-west tide | sudden surge; many left turns; hotspot south-east; opposite corners heavy |

Definitions: `configs/scenarios/`.

## 5. Can it be repeated?
| Level | Status |
|---|---|
| Same seed and actions give the same episode | yes, tested, on the same machine and versions |
| Recorded evaluation episodes give the same numbers | yes, tested |
| Interrupted and continued four-agent training equals uninterrupted training, bit for bit | yes, tested on a short real run |
| Complete training repeated from the beginning, bit for bit | not checked over the full length; the first two updates of the single-junction runs were reproduced exactly |
| Tables and figures from the committed episodes | yes, without any training |
| Another computer or other versions | may differ slightly; versions are pinned in `python/requirements-lock.txt` |

Each Phase 16 run stores its settings, training curve, code version, a fingerprint of the engine code and package versions (`provenance.json`). Commands: [REPRODUCE](../REPRODUCE.md) and [the runbook](PROJECT_RUNBOOK.md).

**Checkpoints are not in the repository.** They are files with trained weights (`*.pt`) and exist only on the development laptop. A fresh copy must train again to obtain them.
