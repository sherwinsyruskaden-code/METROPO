# Reinforcement learning guide

From "what is learning" to MAPPO, using METROPO as the example. No previous knowledge is needed. Exact values were read from `configs/training/` and `python/metropo/`.

## 1. Four terms that are often mixed up
- **Machine learning (ML)**: a program finds its rule from data or experience instead of being given the rule.
- **Neural network**: one kind of adjustable rule. Numbers go in, are multiplied by *weights*, added and bent by a simple curve, layer after layer, until numbers come out. Learning means changing the weights.
- **Deep learning (DL)**: machine learning with neural networks of several layers. The networks here have two hidden layers, so they are small examples of it.
- **Reinforcement learning (RL)**: learning by acting. Nobody tells the program the right answer; it tries something, receives a reward and makes well-rewarded behaviour more likely.

**Why RL here?** For a photo one can say "this is a cat". For a junction at 8:03 nobody knows the best phase, and its effect appears only later, perhaps at the neighbour. What can be measured is how much waiting followed. That is exactly the situation RL is made for.

## 2. The loop
```mermaid
flowchart LR
  A["Agent<br/>(policy network)"] -->|"action: which phase"| E["Environment<br/>(junction and traffic)"]
  E -->|"observation: 28 numbers"| A
  E -->|"reward: minus waiting"| A
```

| RL term | In METROPO |
|---|---|
| Agent | the control of one junction |
| Environment | the traffic engine, and for one agent also the other agents |
| State | everything in the simulation. The agent never sees all of it |
| Observation | the 28 numbers it does see |
| Action | keep the phase, or go 1 to 5 places on in the cycle |
| Reward | minus the waiting of the last 5 s |
| Step | 5 s of traffic |
| Episode | 360 steps, 1800 s |
| Return | the sum of rewards of an episode; closer to 0 is better |

### Observation: 28 numbers from 0 to 1
| Numbers | Meaning |
|---|---|
| 8 | halted vehicles on each incoming lane, divided by 20 |
| 8 | vehicles within 50 m of the stop line, per lane, divided by 20 |
| 4 | vehicles that could not enter yet, per approach, divided by 20 |
| 6 | which phase is green (one 1, five 0; this is called *one-hot*) |
| 1 | all lights red just now |
| 1 | how long the green has lasted, divided by 60 s |

All are limited to 1. Networks learn better when inputs have a similar size. Only things that real detectors could supply are included, so the agent has no unfair knowledge.

### Actions: why "keep or advance"
At first an action meant "switch to phase number k". Trying things at random then meant switching constantly, and every switch costs 3 s of red. The agent did not learn. Now action 0 means *keep* and action k means *k places onward in the cycle*. The network starts with a preference for keeping (a bias of 1.5), so early experiments look like sensible signal control and the agent mainly learns **when to end a green**.

### Reward
```
reward = - (vehicle-seconds of standing still in these 5 s, pending vehicles included) / 50
```
Ten vehicles standing the whole time give -1. Pending vehicles are included so that keeping traffic out brings no advantage. During training rewards are also multiplied by 0.1, because very large targets had disturbed learning.

**State space and action space.** The *spaces* are the sets of everything possible. The action space has six elements. The observation space is a 28-dimensional box of continuous numbers, far too large for a table with one row per situation. That is why a network, which can handle situations it has never seen, is needed.

## 3. The two networks
```mermaid
flowchart LR
  O["28 observations"] --> P1["64 tanh"] --> P2["64 tanh"] --> PO["6 preferences<br/>(policy, 'actor')"]
  O --> V1["64 tanh"] --> V2["64 tanh"] --> VO["1 number<br/>(value, 'critic')"]
```

- The **policy network** (actor) decides. Its six outputs become probabilities through *softmax*, which makes them positive and sum to 1.
- The **value network** (critic) judges. It estimates how much reward is still to come from this situation, and is needed only for learning.
- **tanh** is the bending curve between layers, squeezing any number into -1 to 1. Without a bend, several layers would be no more powerful than one.

| | Layers | Weights |
|---|---|---|
| Policy | 28-64-64-6 | 6,406 |
| Value | 28-64-64-1 | 6,081 |
| Together | | 12,487 |

Check for the policy: (28+1)x64 + (64+1)x64 + (64+1)x6 = 1856 + 4160 + 390 = 6406. The "+1" is the *bias*, a constant added in each unit.

The networks are separate so that the critic's learning cannot disturb the policy's inner layers. They are small because the input is small, the processor suffices, and a larger model would have made mistakes harder to understand.

## 4. How weights change
1. Calculate a **loss**, a number saying how bad the current behaviour is.
2. Calculate the **gradient**: for every weight, in which direction and how strongly it influences the loss. PyTorch does this automatically (*backpropagation*).
3. Move every weight a small step against its gradient. The step size is the **learning rate**.

**Adam** is the optimiser: it adapts the step for each weight from recent gradients. **Gradient clipping** limits the length of one step (0.5 here), so one unusual batch cannot ruin the network.

## 5. PPO
A plain policy gradient makes actions that worked more likely. Its danger: one large step based on a lucky episode can destroy a good policy, and the following data are then collected by that broken policy. **Proximal Policy Optimisation** (Schulman et al., 2017) limits how far the policy may move per update.

**Step 1, was the action better than expected?** The *advantage* compares what happened with what the critic predicted. A return of -300 can be excellent in heavy traffic; the comparison matters, not the raw number. METROPO uses **Generalised Advantage Estimation** (GAE):

```
delta[t] = reward[t] + gamma * V(next) - V(now)
A[t]     = delta[t] + gamma * lambda * A[t+1]        (from the end backwards)
```
- `gamma = 0.99` (discount): a reward one step later counts 1% less. Effects over roughly 100 steps, about 8 minutes, matter.
- `lambda = 0.95`: a compromise between trusting the critic (stable, possibly wrong) and trusting the actual outcomes (correct on average, noisy).
- The episode ends because time is up, not because traffic ends. So the value of the last situation is included. This is called *bootstrapping*.

**Step 2, the clipped objective.** The ratio `r` is the new probability of an action divided by the old one.
```
policy objective = mean( min( r * A,  clip(r, 0.8, 1.2) * A ) )
```
Once an action has become 20% more likely than when the data were collected, making it still more likely brings nothing. The incentive to overshoot disappears.

**Step 3, everything together.**
```
loss = - policy objective + 0.5 * 0.5 * mean((V - return)^2) - 0.01 * entropy
```
**Entropy** measures how undecided the policy is. The small bonus keeps it trying alternatives.

```
repeat 300 times:
    play 2 episodes with the current policy, drawing actions at random by probability
    calculate advantages with GAE, then normalise them
    repeat 8 times over the collected data, in shuffled groups of 180:
        calculate the loss and its gradients
        clip the gradients of actor and critic SEPARATELY to length 0.5
        take one Adam step
```

**Why PPO?** It handles discrete actions, is stable with little tuning, is short enough to be written and understood by one person, and has a natural multi-agent version ([ADR-0003](../decisions/0003-ppo-as-initial-algorithm.md)). It was written for the project instead of taken from a library, so that every step can be read and tested ([ADR-0012](../decisions/0012-own-ppo-in-pytorch.md)). Implementation: [ppo.py](../../python/metropo/ppo.py).

**What went wrong first.** The value loss was so much larger than the policy loss that, with one shared clipping limit, it used up nearly the whole step, and the policy hardly moved. Clipping both networks separately solved that. The settings changed at the same time are listed in [TRAINING_AND_EXPERIMENTS](TRAINING_AND_EXPERIMENTS.md#phase-6-single-junction-ppo).

## 6. From one agent to four
**Shared PPO** is the single-junction policy, copied unchanged to every junction. Each copy sees only its own junction. There was no training on the grid at all. Reusing a policy in a situation it was not trained in is called *zero-shot*.

**Independent PPO (IPPO)** gives each junction its own actor, critic, optimiser, data and reward. To each agent, the other three are simply part of the traffic. The difficulty: the others change while it learns, so the same action can have a different effect next week. This is called *non-stationarity*.

**MAPPO** (multi-agent PPO, Yu et al., 2022) uses *centralised training with decentralised execution*. During training one critic sees all four junctions and can judge "this went badly because of the neighbour". Each actor still sees only its own junction, so nothing has to be exchanged when the policies are used.

```mermaid
flowchart TB
  subgraph IPPO["Independent PPO"]
    o1[obs 1: 28] --> a1[actor 1]
    o1 --> c1[critic 1]
    o2[obs 2: 28] --> a2[actor 2]
    o2 --> c2[critic 2]
    n1["... and the same for 3 and 4"]
  end
  subgraph MAPPO["MAPPO"]
    m1[obs 1] --> b1[actor 1]
    m2[obs 2] --> b2[actor 2]
    m3[obs 3] --> b3[actor 3]
    m4[obs 4] --> b4[actor 4]
    m1 & m2 & m3 & m4 --> cc["one critic<br/>112 inputs, 4 outputs<br/>training only"]
  end
```

| | Independent PPO | MAPPO |
|---|---|---|
| Actors | 4 x (28-64-64-6) | the same |
| Critic | 4 x (28-64-64-1) | 1 x (112-128-128-4), 31,492 weights |
| Reward of an agent | its own | half its own, half the mean of all four |
| Critic at the start | trained in Phase 6 | new, knows nothing |
| First 4 updates | critics only | critic only |

All actors start as copies of the same single-junction policy (*warm start*). The first updates train only the critic, because advantages from an untrained critic would push good actors in random directions.

MAPPO differs from IPPO in **two** ways here, critic and reward. The experiment therefore compares two packages and cannot say which part causes a difference. Implementation: [mappo.py](../../python/metropo/mappo.py); design: [ADR-0014](../decisions/0014-spillback-and-mappo-design.md), [ADR-0019](../decisions/0019-four-agent-training.md).

## 7. All settings
| Setting | Single PPO | Corridor IPPO | Corridor MAPPO | Grid IPPO | Grid MAPPO |
|---|---|---|---|---|---|
| Updates x episodes | 300 x 2 | 100 x 2 | 100 x 2 | 50 x 6 | 50 x 6 |
| Learning rate, actor | 7e-4 | 3e-4 | 3e-4 (Phase 10: 1e-4) | 1e-4 | 1e-4 |
| Learning rate, critic | 7e-4 | 3e-4 | 1e-3 | 1e-3 | 1e-3 |
| Critic-only updates | 0 | 0 | 5 | 4 | 4 |
| Minibatch | 180 | 180 | 180 | 360 | 360 |
| Start | random | single PPO | single PPO | single PPO | single PPO |

The same everywhere: gamma 0.99, lambda 0.95, clip 0.2, entropy 0.01, value weight 0.5, gradient limit 0.5, 8 passes per batch, reward scale 0.1, Adam with eps 1e-5, two PyTorch threads.

These are ordinary starting values, adjusted by a few short runs on one junction. No systematic search was made, for any method.

## 8. Drawing actions or taking the best one
In **training** the action is drawn at random by probability; that is how alternatives are discovered. In the **evaluation** the most likely action is taken (*greedy*), which makes runs exactly repeatable. These are two different behaviours of the same network. If "keep" has 40% and three other actions 20% each, greedy *always* keeps, while drawing switches 60% of the time.

In this project that mattered: one MAPPO run scored -0.08 greedy and +0.28 with drawn actions on the same traffic, and its training curve gave no warning. See [the findings](FINAL_RESULTS_AND_RESEARCH_FINDINGS.md#4-greedy-and-drawn-actions).

## 9. Is it really learning?
Signs that were checked: entropy falls from 1.79 (= ln 6, pure guessing) as the policy decides; the policy beats both baselines on unseen traffic seeds; the change per update (approximate KL divergence, a distance between two policies) stays small; GAE gives the result of a calculation by hand in a unit test.

## Check your understanding
1. Why is the return compared with a prediction instead of used directly?
2. What would the agent learn if pending vehicles were left out of the reward?
3. Why does MAPPO not need communication between junctions when it is used?
4. Why can a policy with a good training curve fail in a greedy test?

Answers: sections 5, 2, 6 and 8.
