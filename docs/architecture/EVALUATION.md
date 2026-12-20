# Evaluation (Phase 7)

Fair comparison of the fixed-time and actuated baselines with PPO policies from **three independent training seeds** (seeds 1, 2, 3; same config as `docs/architecture/TRAINING.md`). Reproduction commands: `docs/REPRODUCE.md`.

## Protocol
- 5 scenarios x 15 evaluation seeds (1000-1014, never used in training) x 5 controllers = 375 episodes of 1800 s, run through the same environment, reward and metric code. Baselines run inside Godot (`reset` option `controller`); PPO acts greedily.
- Command: `python -m metropo.evaluate --checkpoint ppo_s1=... ppo_s2=... ppo_s3=... --seeds 15 --out experiments/phase7-evaluation`
- Paired comparison: for each evaluation seed the PPO result is differenced against the baseline on the same seed and demand; the three training seeds are pooled (45 pairs per scenario). Intervals are 95% percentile bootstrap intervals (2000 resamples, fixed seed).
- Determinism: re-running recorded baseline and PPO episodes reproduces the stored return, throughput and travel time exactly (`tests/integration/test_evaluation.py`).
- 0 collisions in all 375 episodes.

## Per-training-seed means (return: higher is better; travel s and unserved: lower is better)
```
scenario         controller     return  travel_s  thru_vph   queue  unserved  coll
heavy_balanced   actuated      -2698.5      99.5    1537.5    33.1     136.7     0
heavy_balanced   fixed_time    -2916.3      93.0    1457.7    28.1     160.0     0
heavy_balanced   ppo_s1        -2277.5      86.9    1557.2    26.2     137.1     0
heavy_balanced   ppo_s2        -3015.6      83.0    1369.9    28.5     219.2     0
heavy_balanced   ppo_s3        -1958.3      83.8    1549.7    24.8     125.3     0
light_balanced   actuated        -88.8      32.8     598.4     2.5       6.1     0
light_balanced   fixed_time     -177.6      48.9     595.1     5.0       8.7     0
light_balanced   ppo_s1          -87.9      33.6     598.8     2.5       5.5     0
light_balanced   ppo_s2          -86.6      33.5     596.9     2.4       5.8     0
light_balanced   ppo_s3          -78.4      31.9     596.7     2.2       5.4     0
medium_balanced  actuated       -645.7      73.3    1138.0    16.6      29.1     0
medium_balanced  fixed_time     -950.0      81.5    1122.3    18.6      45.3     0
medium_balanced  ppo_s1         -317.3      48.2    1159.7     8.6      20.9     0
medium_balanced  ppo_s2         -315.3      48.6    1161.6     8.5      17.5     0
medium_balanced  ppo_s3         -285.5      46.2    1168.5     7.9      17.9     0
ns_dominant      actuated       -948.3      70.7    1196.8    16.2      49.9     0
ns_dominant      fixed_time    -1940.7      80.9    1065.9    17.1     105.3     0
ns_dominant      ppo_s1         -338.2      47.8    1258.7     8.5      21.1     0
ns_dominant      ppo_s2         -575.1      57.4    1221.3    11.9      37.1     0
ns_dominant      ppo_s3         -319.6      48.0    1259.9     8.4      18.8     0
rush_profile     actuated       -745.9      77.6     980.3    14.9       9.7     0
rush_profile     fixed_time     -913.4      83.2     931.3    15.8      24.1     0
rush_profile     ppo_s1         -586.9      68.7    1001.6    11.8       6.6     0
rush_profile     ppo_s2         -577.7      67.0     973.3    11.3      11.9     0
rush_profile     ppo_s3         -446.3      62.2     976.8    10.0       6.0     0
```

## Paired differences, pooled PPO (3 training seeds) minus baseline
"better" = share of the 45 pairs where PPO was better. Negative differences are good for travel time and unserved vehicles.
```
scenario         metric              vs          mean diff              95% CI  better
heavy_balanced   return              actuated        281.4       [32.2, 514.2]     73%
light_balanced   return              actuated          4.5        [-3.5, 13.7]     47%
medium_balanced  return              actuated        339.7      [307.5, 376.3]    100%
ns_dominant      return              actuated        537.4      [441.1, 629.9]     96%
rush_profile     return              actuated        208.9      [127.4, 286.6]     82%
heavy_balanced   mean_travel_time_s  actuated        -14.9      [-17.2, -12.6]     98%
light_balanced   mean_travel_time_s  actuated          0.2         [-1.4, 1.7]     42%
medium_balanced  mean_travel_time_s  actuated        -25.7      [-27.5, -23.9]    100%
ns_dominant      mean_travel_time_s  actuated        -19.6      [-21.9, -17.2]    100%
rush_profile     mean_travel_time_s  actuated        -11.6       [-14.5, -8.6]     84%
heavy_balanced   vehicles_unserved   actuated         23.9         [6.9, 43.1]     38%
light_balanced   vehicles_unserved   actuated         -0.5         [-1.5, 0.5]     31%
medium_balanced  vehicles_unserved   actuated        -10.4       [-13.8, -7.0]     80%
ns_dominant      vehicles_unserved   actuated        -24.2      [-30.0, -18.3]     84%
rush_profile     vehicles_unserved   actuated         -1.6         [-4.1, 2.1]     62%
heavy_balanced   return              fixed_time      499.2      [231.7, 744.3]     80%
light_balanced   return              fixed_time       93.2       [86.3, 100.3]    100%
medium_balanced  return              fixed_time      644.0      [585.1, 705.2]    100%
ns_dominant      return              fixed_time     1529.7    [1406.9, 1644.8]    100%
rush_profile     return              fixed_time      376.4      [286.8, 453.6]     89%
heavy_balanced   mean_travel_time_s  fixed_time       -8.5       [-10.9, -6.2]     89%
light_balanced   mean_travel_time_s  fixed_time      -15.9      [-17.0, -14.7]    100%
medium_balanced  mean_travel_time_s  fixed_time      -33.9      [-36.1, -31.7]    100%
ns_dominant      mean_travel_time_s  fixed_time      -29.8      [-31.7, -27.5]    100%
rush_profile     mean_travel_time_s  fixed_time      -17.2      [-19.6, -14.8]     96%
heavy_balanced   vehicles_unserved   fixed_time        0.6       [-17.4, 21.8]     62%
light_balanced   vehicles_unserved   fixed_time       -3.2        [-3.8, -2.4]     89%
medium_balanced  vehicles_unserved   fixed_time      -26.5      [-30.7, -22.1]     91%
ns_dominant      vehicles_unserved   fixed_time      -79.6      [-86.1, -72.9]    100%
rush_profile     vehicles_unserved   fixed_time      -16.0      [-20.0, -11.0]     96%
```

## Reading the results
- **Medium, skewed (ns_dominant) and ramping (rush_profile) demand:** PPO is clearly better than both baselines on return and travel time, with intervals that exclude zero. Against the actuated controller: about 26 s lower travel time on medium, 20 s on ns_dominant, 12 s on rush.
- **Light demand:** no difference from actuated (intervals include zero); both beat fixed-time.
- **Heavy demand:** PPO has better return and travel time than actuated, but it leaves about 24 more vehicles unserved at the end (CI excludes zero) and is not better than fixed-time on unserved vehicles. So under saturation PPO lowers the halted-vehicle reward and the travel time of vehicles that finish, but does not increase throughput by much. Return alone would overstate its quality here.
- **Variation between training seeds is large.** Seed 2 is clearly worse than seeds 1 and 3 on heavy and ns_dominant demand (for example heavy unserved 219 vs 137 and 125). A single training seed, as in Phase 6, would have been misleading; report all three.
- The same 5-s decision interval and 6-s minimum green apply to all PPO policies; the actuated controller decides every 0.1 s. Baseline parameters are textbook values and untuned, so "PPO beats the baselines" means these baselines, not an optimised signal plan.

## Limitations
One intersection and one demand family; three training seeds (still few); only the final checkpoint of each run; pooled intervals treat the 45 pairs as independent although three of the policies are evaluated on the same demand seeds (the seed-level effect is shared). Results are specific to this simulator.
