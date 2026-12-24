# Traffic simulation guide

What happens inside the engine, and why. Code: `godot/scripts/simulation/traffic_sim.gd`. Earlier notes: [TRAFFIC_ENGINE](../architecture/TRAFFIC_ENGINE.md), [CITY_NETWORK](../architecture/CITY_NETWORK.md), [SIGNAL_CONTROL](../architecture/SIGNAL_CONTROL.md).

METROPO is a **microscopic** simulation: every vehicle is calculated on its own. (A macroscopic one treats traffic like a fluid.) Queues and jams are not programmed anywhere; they appear because individual drivers brake.

## 1. The road network
- **Lane**: a line with a direction, a length and a speed limit. Every road has two lanes per direction, each 3.5 m wide.
- **Connection**: a path across a junction, from one lane to another. Straight, left or right.
- **Junction**: the area where connections meet, with one set of signals.
- **Route**: what a vehicle follows: lane, connection, lane, connection, ... until it leaves the city.

The first networks describe one junction completely in a file. City networks are shorter: a file lists junction positions and which are linked, and the program generates the rest (up to 16 junctions).

```mermaid
flowchart LR
  N0([entry]) --> I0
  N1([entry]) --> I1
  W0([entry]) --> I0
  E1([entry]) --> I1
  I0["I0<br/>north-west"] <-->|146 m road| I1["I1<br/>north-east"]
  I0 <-->|146 m| I2["I2<br/>south-west"]
  I1 <-->|146 m| I3["I3<br/>south-east"]
  I2 <-->|146 m| I3
  W2([entry]) --> I2
  S2([entry]) --> I2
  E3([entry]) --> I3
  S3([entry]) --> I3
```

**A road between two junctions is one single lane object** in each direction and lane: the exit of the first junction *is* the approach of the second. Because of this, a queue at the second junction physically fills the road back to the first. The earlier corridor (Phases 8 to 10) used three separate simulations and passed vehicles on after a fixed 25 s; it needed a special rule to imitate this effect.

## 2. Time: the 0.1 s step
Everything moves in fixed steps of 0.1 s, whatever the frame rate. If the step length followed the frame rate, a slower computer would produce different traffic. Visual mode simply performs as many steps as real time requires and draws vehicles at positions interpolated between the last two.

One step, in this order:

```mermaid
flowchart TB
  A[1. New vehicles arrive] --> B[2. Vehicles near a junction ask for their path]
  B --> C[3. Every driver chooses an acceleration]
  C --> D[4. Speeds and positions change]
  D --> E[5. Vehicles pass to their next lane or connection; finished ones leave]
  E --> F[6. Cleared paths are released; statistics]
  F --> G[7. Collision check]
  G --> H[8. Signal clocks advance]
  H --> A
```

All accelerations are calculated **before** anything moves. Otherwise the result would depend on the order in which vehicles are stored.

## 3. How a driver behaves: the Intelligent Driver Model
The Intelligent Driver Model (IDM, Treiber, Hennecke and Helbing, 2000) gives each driver's acceleration from three things: own speed, distance to what is ahead, and how fast that distance shrinks.

```
desired gap  s* = s0 + max(0, v*T + v*dv / (2*sqrt(a*b)))
acceleration    = a * ( 1 - (v/v0)^4 - (s*/s)^2 )
```

| Symbol | Meaning | Value (car) |
|---|---|---|
| v, v0 | speed, wished speed | v0 = 13.9 m/s (50 km/h), +-10% per driver |
| s | gap to the vehicle ahead, bumper to bumper | measured |
| dv | closing speed | measured |
| s0 | gap when standing | 2 m |
| T | time gap | 1.5 s |
| a, b | acceleration, comfortable braking | 2.0 and 3.0 m/s² |

Read it as two opposing wishes. `1 - (v/v0)^4` is "I want to go faster" and fades as the wished speed is reached. `(s*/s)^2` is "I am too close" and grows quickly as the gap shrinks below what the driver wants. The acceleration is limited to at most `a` and at least -9 m/s² (an emergency stop).

**Why IDM?** It has few parameters with a physical meaning, it avoids collisions in ordinary following, and it reproduces stop-and-go waves without extra rules. Lane changing is a separate model and was left out.

Two additions make it work in a city. A **red light** is treated as a standing vehicle at the stop line. For a **slower section ahead** (left turn 6 m/s, right turn 5, straight across 11) the wished speed is reduced early enough to brake comfortably. Drivers look up to 150 m ahead.

### Vehicle types on city networks
| Type | Share | Type | Share |
|---|---|---|---|
| Sedan | 30% | Truck (8.6 m) | 5% |
| Hatchback | 20% | Bus (11.8 m) | 4% |
| SUV | 20% | Motorcycle | 5% |
| Taxi | 6% | Scooter (1.9 m) | 4% |
| Van | 6% | | |

The single-junction networks of Phases 3 to 10 use cars of 4.5 m only.

## 4. Where vehicles come from: Poisson arrivals
Real cars do not arrive every 12 seconds exactly. A **Poisson process** models independent random arrivals: only the average rate is fixed. The program draws the waiting time until the next arrival from an exponential distribution. At 300 vehicles per hour the average is 12 s, but two may come within one second and then none for half a minute. These random bunches are what makes signal control difficult.

For demand that changes over time (rush hour), arrivals are drawn at the highest rate and then some are discarded at random so that the remaining ones follow the current rate. This method is called *thinning*.

If the entry road is full, the arrival waits outside the network as **pending**. Pending vehicles count in the queue, in the reward and in the "unserved" number. Without that, a controller could look good by keeping traffic out.

## 5. Junctions: how crashes are prevented
Each pair of connections is compared once, geometrically:

| Relation | Meaning |
|---|---|
| none | paths far apart, or both from the same lane |
| merge | both end in the same lane |
| cross | the lines cross |
| near | they do not cross but pass closer than 2.0 m |

The "near" rule exists because of a bug: opposite left turns do not cross as lines but pass about 1.2 m apart, less than a car is wide. A long random test found the collisions.

**Claims.** Before crossing the stop line, the front vehicle of a lane must *claim* its connection. It gets the claim only if

1. its movement has green,
2. no vehicle holds a claim on a conflicting connection, and
3. on city networks, the road behind the junction has free space for its own length plus 3 m.

Without a claim it stops at the line. The claim is returned when its rear is at least 0.5 m beyond the junction. The third rule is the real-life "do not enter unless you can clear the junction".

**Why claims, if signals already separate conflicts?** A slow vehicle may still be inside when the light changes. Claims keep the next movement waiting until the junction is really clear, so safety does not depend on perfect signal timing.

**Independent check.** After each step another piece of code tests for overlapping vehicles. It shares no logic with the rules above, so it can notice when they fail. It once did, in 1 of 594 evaluation episodes: see [ENGINE_FIX_AUDIT](../architecture/ENGINE_FIX_AUDIT.md) and [the history](COMPLETE_DEVELOPMENT_HISTORY.md#phase-15-four-agents-on-the-grid).

## 6. Queues and spill-back
A vehicle slower than 0.5 m/s counts as **halted**; the queue is the number of halted plus pending vehicles, sampled every second. When a road between junctions is full, rule 3 holds back vehicles at the junction before it. The queue has *spilled back*. This is the main reason why neighbouring junctions affect one another, and why coordination could matter at all.

## 7. Traffic signals
Every junction has six phases:

| Phase | Green for |
|---|---|
| NS through | north and south, straight and right |
| N protected / S protected | one approach, including its left turn |
| EW through | east and west, straight and right |
| E protected / W protected | one approach, including its left turn |

"Protected" means that no opposing traffic moves, so a left turn is safe. Between two phases all lights are red for 3 s. (The 3D view shows the first 2 s as amber; the engine knows only red.)

| Controller | Rule |
|---|---|
| Manual | You choose |
| Fixed-time | Greens of 25, 10, 10, 25, 10 and 10 s plus 6 x 3 s all red: a 108 s cycle, whatever happens |
| Actuated | Looks at the last 35 m before the line. Minimum green 6 s, ends the green after 3 s without a vehicle or after 35 s, skips phases nobody needs |
| Learned | A network chooses every 5 s, minimum green 6 s |

Fixed-time and actuated settings are textbook values and were not tuned, which limits what "better than the baseline" means.

## 8. What is measured
| Metric | Definition | Trap |
|---|---|---|
| Travel time | entry to exit, average of vehicles that **finished** | Improves when hard cases never finish |
| Waiting time | seconds below 0.1 m/s, vehicles that finished | same |
| Queue | halted plus pending, average over time | |
| Throughput | finished vehicles per hour | |
| Unserved | still inside or outside waiting at the end | Must be read with travel time |
| Collisions | overlaps found by the independent check | Must be 0 |

## 9. Repeatability
All randomness comes from seeded generators. Vehicle types and later turns use their own generator, so adding types does not change when vehicles arrive. A fingerprint of the complete state (`state_hash`) is used in tests: the same seed must give the same fingerprint, and the enlarged city engine must still reproduce the fingerprints recorded for the first engine.

## 10. What is not modelled
No overtaking or lane changing, no pedestrians or cyclists as traffic (people in the 3D view are decoration), no turning against oncoming traffic, no driver errors, no weather. Nothing was calibrated against measured traffic. The simulation is internally consistent; it is not a prediction for a real street.
