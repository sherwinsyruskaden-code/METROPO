# Project completion report

**Status: complete.** All planned phases (0 to 10) and the added phases (11 to 16) are finished. No further feature development is planned. State of 2026-12-24.

## 1. Scope delivered
| Phases | Result |
|---|---|
| 0 to 2 | Foundation, 3D environment, road networks from data |
| 3 to 4 | Traffic engine; fixed-time and actuated control |
| 5 to 7 | Python connection; PPO for one junction; evaluation over several seeds |
| 8 to 10 | Several agents on a corridor; MAPPO; unseen traffic |
| 11 to 14 | Connected city networks, 3D city, cameras, live display, start screen |
| 15 to 16 | Four agents on the 2 x 2 grid; repetition, corrected conclusions, research report |

Details of each phase, its problems and its commits: [COMPLETE_DEVELOPMENT_HISTORY](COMPLETE_DEVELOPMENT_HISTORY.md).

## 2. Checks made for this closure
Computer: Ryzen 7 7840HS, 16 GB, RTX 4060 Laptop, Windows 11, Godot 4.8, Python 3.11.9.

| Check | Passed | Failed | Skipped |
|---|---|---|---|
| Godot suite, working copy | 105 steps | 0 | 0 |
| Python tests, working copy | 73 | 0 | 0 |
| Godot suite, fresh copy of the repository | 105 steps | 0 | 0 |
| Python tests, fresh copy | 71 | 0 | 2 (need trained checkpoints, which are not in the repository) |
| Code style (ruff) | clean | | |
| Links in all documents, including section links | all valid | | |

The Godot suite covers engine, networks, controllers, policies, cameras, display and every launch combination, and loads each script. In a fresh copy without policy files, checks of learned controllers inside the application are reduced to the message that the file is missing.

| Feature | How it was verified |
|---|---|
| The application starts | opened in a window six times, once with each controller, on the single, corridor and grid networks; no errors in the output |
| Controllers can be switched while running | Godot suite |
| PPO, independent PPO and MAPPO policies load and act | in the window and in the Godot suite; exporting again gave identical files |
| Python and Godot agree on the protocol | integration tests |
| Evaluation is repeatable | five episodes of the final evaluation were run again; every recorded value was identical |
| Tables and figures | regenerated from committed data without any difference |
| Final result table | recalculated independently from the 1870 raw episodes |
| Documented commands | evaluation, export, analysis, tests and launch were run; for training, the option lists were checked and short runs are part of the tests, but no full training was started |

Not checked: other operating systems, other graphics cards, a complete repetition of any training run.

## 3. Research outcome
- MAPPO was **not** shown to beat independent PPO (difference in score -0.09 with three runs each, -0.01 with six; both intervals include 0).
- Four agents trained on the grid were **not** shown to beat one copied PPO policy.
- The copied policy waited least (62 s), actuated control served most vehicles (2119 per hour); their scores are level at 0.30.
- An earlier statement of this project in favour of MAPPO is withdrawn.

Interpretation and limits: [FINAL_RESULTS_AND_RESEARCH_FINDINGS](FINAL_RESULTS_AND_RESEARCH_FINDINGS.md).

## 4. Cleanup at closure
| Changed | Reason |
|---|---|
| Removed empty placeholder folders (`ai/`, unused asset folders) and superfluous `.gitkeep` files | nothing referred to them; the learning code is in `python/metropo` |
| Default Godot path in the test script | was tied to one user account |
| Requirement "rain" marked as not built | the document had listed it |
| Warning that some training programs replace existing files | the guide had claimed the opposite |
| Outdated phase statuses, test counts and engine limits | written in earlier phases |

No simulation, learning or experiment file was changed. Searches found no passwords or keys, no trained models and no large files in Git (largest file 0.8 MB, all files together 7 MB). Every direct Python dependency is in use, and its installed version matches the pinned list.

**Kept on purpose:** failed training runs and the evaluation made before the engine fix (research record), the scene of Phases 1 to 10 and the corridor (regression tests), and the empty `tests/simulation` folder, which the project rules name; the simulation tests themselves are in `godot/tests`.

## 5. Known limitations
- Simulation only, not calibrated against real traffic; no overtaking, pedestrians or driver errors.
- One 2 x 2 network, six training runs per method, one training length; baselines not tuned.
- Checkpoints and exported policies exist only on the development laptop. Without them, a fresh copy offers manual, fixed-time and actuated control until agents are trained.
- Working time was not recorded and could only be estimated.

## 6. Repository
| | |
|---|---|
| Address | <https://github.com/sherwinsyruskaden-code/METROPO> (private) |
| Complete branch | `main`; its latest commit is the final state |
| Pull requests | 1 and 2, both merged; none open |
| Old branches | `phase-0/project-foundation`, `phase-1/godot-foundation`, `phase-2/intersection-network`: contained in or replaced by `main`, kept until the owner decides |
| Licence | none; the owner has not chosen one, so all rights remain reserved |

## 7. Decisions left to the owner
1. Delete the three old branches or keep them.
2. Make the repository public for a portfolio or keep it private.
3. Choose a licence, if others should be allowed to use the code.
4. Add the exported policies (about 2 MB) to the repository, so that learned controllers work in a fresh copy.
5. Back up the checkpoints in `experiments/`.
