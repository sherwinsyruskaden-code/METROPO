# Technical interview preparation

Questions that may come up and answers grounded in this repository. Learn the reasoning, not the wording: follow-up questions quickly show whether an answer was memorised. Say "I did not measure that" where it is true; several answers below do.

## Thirty-second summary
"METROPO is a 3D traffic simulator with learning traffic lights. The simulation runs in Godot, the learning in PyTorch. I compared one PPO policy copied to four junctions with four agents trained on the grid, independently and with MAPPO. Joint training did not help in my experiment. An early result had suggested it did, but when I repeated it with new training seeds, the effect disappeared."

## Architecture
**Why Godot and not SUMO?** The aim was to build and understand the simulator and to have good 3D without a second program. The price is that I had to prove correctness myself, and results cannot be compared directly with studies that use SUMO.

**Why two languages?** Each side uses the tool that suits it: a real-time engine for the city, Python for learning. They meet only in a small written protocol, so either side can change inside without touching the other.

**Why TCP and JSON instead of shared memory or gRPC?** A round trip takes under 2 ms and one episode needs only 360. Simulating traffic takes most of the time, so a faster channel would gain little. Readable messages helped with debugging and need no additional library.

**How do you know the 3D view shows what was trained?** Both use the same engine class, which contains no drawing code. A test runs it with and without the view and compares a fingerprint of the final state.

**How does the trained network run without Python?** Its weights are exported to JSON and a small GDScript class repeats the matrix calculation. A test compares its outputs with Python's.

**What would limit scaling?** GDScript speed first, since vehicles are calculated one by one; then the text protocol with larger observations.

## Traffic simulation
**How does a vehicle move?** With the Intelligent Driver Model. Acceleration follows from own speed, gap and closing speed. It balances "reach my speed" against "keep my distance".

**How do you prevent collisions at junctions?** A vehicle must claim its path before the stop line. Conflicting paths cannot be claimed together, and there must be space behind the junction. A separate check looks for overlaps, so an error in the rules is noticed.

**Did that check ever find something?** Yes. One collision in 594 episodes: a bus is longer than the right-turn path, so the driver behind lost sight of its tail. I fixed it, added a regression test, measured the effect (0.033% of driving decisions) and repeated the affected training.

**Why a Poisson process?** Independent arrivals are random with a fixed average rate. It creates natural bunches; evenly spaced cars would make control unrealistically easy.

**Why a fixed time step?** With a variable one, results would depend on the computer's speed and nothing could be repeated.

## Neural networks
**What does your network look like?** Two separate networks. The policy has 28 inputs, two layers of 64 tanh units and 6 outputs; the value network has one output. Together 12,487 weights.

**Why so small?** 28 already meaningful inputs need no large model. I did not test other sizes, so I cannot claim that this one is best.

**Why tanh and orthogonal initialisation?** Common choices for PPO with small networks. The last policy layer starts very small, so that the first policy has no strong preference except the intended one for keeping the phase.

**Why no GPU?** The time goes into simulating traffic. For such small networks, moving data to the GPU would hardly pay. That is reasoning; I did not benchmark it.

**What does backpropagation do?** It calculates for every weight how a small change would alter the loss, by applying the chain rule from the output backwards.

## Reinforcement learning
**Why RL and not supervised learning?** There is no list of correct phases to learn from. Only the consequences can be measured, and they come later.

**What are observation, action and reward?** 28 numbers about halted and nearby vehicles, blocked arrivals and the signal; "keep" or "advance by 1 to 5 phases" every 5 s; minus the standing time in that interval.

**Could the agent cheat?** It could have gained by keeping vehicles out, so waiting outside counts too. I also report unserved vehicles, because average travel time alone would hide this.

**Is the problem fully observable?** No. The agent sees neither exact positions nor its neighbours. Strictly it is a partially observable problem, and the network has no memory.

**What is the discount factor?** 0.99 per 5 s step. Rewards about 100 steps ahead, some 8 minutes, still count noticeably.

## PPO and MAPPO
**Explain PPO in a few sentences.** Collect episodes, estimate for each action whether it did better than the critic expected, and make good ones more likely. The clipped ratio removes the incentive to change the policy by more than about 20% per batch, which keeps learning stable.

**What is GAE?** A weighted mix of short and long estimates of the advantage. Lambda 0.95 trades errors of the critic against noise in the outcomes.

**What happens at the end of an episode?** It ends because of a time limit, so I add the critic's estimate of the remaining value instead of assuming zero.

**What was the hardest problem in training?** At first nothing was learned. The value loss used up the shared gradient limit, so the policy barely moved, and free phase choice made exploration switch all the time. Separate limits and "keep or advance" actions solved it. Several settings changed together in those runs, so I cannot give each one's exact share.

**What is the difference between IPPO and MAPPO?** Independent PPO: each agent has its own critic, data and reward. MAPPO: one critic sees all four observations during training, and the reward is half team average. The actors are the same and see only their own junction.

**Why is a central critic supposed to help?** To an independent agent, the learning neighbours make the world change unpredictably. A critic that sees everybody can explain more of what happened.

**Why did it not help?** I do not know for certain. Plausible reasons: a strong starting policy, very different scenarios in one batch, a critic starting from nothing, short training. I did not separate them.

## Research
**What is your main finding?** On this grid, four agents trained together were not shown to beat one copied policy, and MAPPO was not shown to beat independent PPO.

**Is a negative result worth anything?** Yes. The experiment had a plan fixed in advance, fresh seeds and a clear measure. It also corrected my own earlier claim.

**Why was the first conclusion wrong?** I had measured uncertainty over traffic seeds. That tells how accurately three particular runs were measured, not what another training run would do. New runs showed that the spread between runs was larger than the difference between the methods.

**Why is the training run the unit?** The claim is about a *method*. Every run is one attempt of it; more episodes of the same run do not add attempts.

**What is a permutation test?** Shuffle the labels "MAPPO" and "IPPO" over the runs in every possible way and count how often the difference is at least as large as the observed one. With three against three there are only 20 ways, so p can never be below 0.10. I therefore stated in advance that three runs cannot be decisive and added the earlier six as secondary evidence.

**Which controller would you choose?** It depends on the goal: the copied PPO policy for the shortest wait, actuated control for the most vehicles served. Their combined scores are level.

**What about the run with score -0.03?** I kept it. Excluding a bad run afterwards would falsify the average. Drawing actions instead of taking the most likely one made it normal, which shows that the deterministic version was the weak part.

## Difficult questions
**Does this work in real traffic?** I cannot say. There are no pedestrians, overtaking or driver errors, and nothing was calibrated with real data.

**Are your baselines too weak?** They use textbook settings and were not tuned, and I tested no coordinated plan. So I say "these baselines", not "traditional control".

**Is the comparison fair to MAPPO?** Budget, scenarios, actor learning rate and starting policy were equal. But its critic started untrained and I did not tune either method. It compares two packages under one setting.

**You chose the lower learning rate after seeing results. Is that a problem?** For Phase 10, yes: it was chosen after Phase 9 on the same scenarios, which is why I also tested unseen traffic. For the final validation all settings were fixed beforehand.

**The starting policy is your best of three. Does that matter?** Yes. It makes "worse than the start" a stricter hurdle. Compared with all three seeds as a method, no clear difference remains.

**How can you be sure the simulator is right?** I can show that it follows its rules: no collisions in the final 1870 episodes, repeatable results, tests for following, queues and spill-back. I cannot show that it matches real streets.

**What is the weakest part of the project?** The number of training runs. Six per method detect only large differences.

**How long did it take?** Five calendar days. About 21 hours of that were computer training. Working time was only estimated, from session timestamps: [history, section 1](COMPLETE_DEVELOPMENT_HISTORY.md#1-time).

**What did you not build?** Lane changing, pedestrians, turns against oncoming traffic, communication between agents, and comparison with real data.

## Before the interview
1. Start the application, switch controllers on the grid and explain what you see ([runbook](PROJECT_RUNBOOK.md)).
2. Draw the loop "observation, action, reward" and the difference between IPPO and MAPPO from memory.
3. Calculate the 6,406 weights of the policy network by hand.
4. Open `python/metropo/ppo.py` and explain the clipped objective line by line.
5. Explain the bus bug and the withdrawn conclusion in one minute each. They show more than any success number.
