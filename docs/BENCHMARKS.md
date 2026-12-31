# Archived 0.1.0 simulation results

See [0.5 communication budgets](RESULTS_050.md), [0.4 scale and delay tests](RESULTS_040.md), [0.3 burst recovery](RESULTS_030.md) and [0.2 paired tests](RESULTS_020.md). The commands and links below describe [the original checkout](https://github.com/wjhard/MoonResilient-ADMM/tree/ac4a172). Reproduce the 0.1 suite only from that version.

The test answers two questions. At an equal tick budget, how many directed price transmissions were attempted, and how often did the allocation pass a global numerical check? Fewer sends can coincide with a failed allocation.

## Protocol

[MoonBit](../benchmarks/trial.mbt) constructs the problem and runs all updates. [The driver](../scripts/run.mjs) rotates method order, warms up each method, records a monotonic elapsed time and saves every endpoint. Wall time includes 600 MoonBit ticks with telemetry and JS calls. It excludes setup, post-run bisection and serialization. RSS is process-wide, including Node, previous trials and retained traces. [Run metadata](../results/logs/run.json) records the peak, CPU, software, seed formula and UTC timestamps. No per-node memory claim follows.

The 6-node case uses the plant ring, 64 kW total demand, penalty 0.7, initial price 2, threshold 0.02, heartbeat 5, TTL 12 and tolerance 0.001. All methods share the same allocation problem, graph ordering, externally injected faults and per-direction channel draws for each seed. Draws advance on suppressed transmissions too. Standard attempts both directions of every active edge. All methods hold state until both sides have fresh data, respect disabled edges and reset on changes. Only Adaptive uses quality hysteresis, timeouts and early retries. Internal active graphs can therefore differ.

| Profile | Change from clean ring |
|---|---|
| mild / severe | Independent loss 0.10 / 0.55, maximum uniform lag 1 / 4 |
| burst | Good to Bad 0.08, reverse 0.24, conditional loss 0.01 / 0.95 |
| delay | Uniform integer lag 0 to 5 |
| outage / anomaly | Disable the first link / quarantine node 0 by an invalid report at tick 80. Restore at 160. |
| partition / recovery | Cut all edges crossing the index midpoint at tick 80. Partition stays split. Recovery restores at 160 with loss 0.08 and maximum lag 1 throughout. |
| chain / hub | Same plant inputs on a path / ring with extra spokes to node 0 |
| scale | 5, 10, 20, 50, 100 nodes on clean rings. Five repetitions per method for timings. |
| sensitivity | Mild with thresholds 0, 0.002, 0.01, 0.02, 0.05 and 0.2. The 0.02 row is shared with the main run. |

There are 1,515 measured trials in 63 groups. All non-scale groups use 30 seeds, `1009 + 7919 i` for i from 0 through 29. Deterministic profiles repeat the same numerical experiment and inform timing only. For each primary profile and method, the first seed is also replayed separately with a full trace and an endpoint equality assertion.

## Outcomes

Success requires the final engine flag, global mode and maximum KKT violation ≤ 0.001 against an independently computed price. Entries show successes out of 30 and mean sends over **all** runs. The table includes failures.

| Profile | Standard | Event | Adaptive |
|---|---:|---:|---:|
| Ideal | 30 · 7200 | 30 · 1596 | 30 · 1596 |
| Mild | 30 · 7200 | 30 · 1628.3 | 30 · 1775.3 |
| Severe | 30 · 7200 | 0 · 1694.3 | 0 · 1535.2 |
| Burst | 30 · 7200 | 7 · 1654.3 | 0 · 3050.7 |
| Delay | 30 · 7200 | 30 · 1623.5 | 30 · 1623.5 |
| Permanent split | 0 · 5116 | 0 · 1270 | 0 · 1270 |
| Recovery | 30 · 6880 | 20 · 1856.7 | 27 · 2012.1 |

Mild Adaptive used 75.34% fewer sends than paired Standard. After a repaired split the mean time to sustained convergence among recovered runs was 121.8 ticks for Standard, 372.2 for Event and 343.37 for Adaptive. Three Adaptive and ten Event runs never achieved sustained convergence by the deadline. On severe and burst channels the standard baseline was much more reliable. The Adaptive log shows repeated timeouts and graph-wide restarts. On clean scale tests Adaptive passed only at 5 nodes. Increasing the tick budget or tuning the penalty would be a different experiment.

The first implementation at `e3c77eb` passed only 8/30 mild Adaptive trials. Commit `4ad5329` added cache-age retries and repeated the suite. The same seeds were used for tuning and evaluation. These results measure performance on the development workloads. The factory penalty was chosen from [six exploratory runs](../results/logs/factory-tuning.csv) at a common 600-tick budget. That change applies to the industrial demo only.

## Read or reproduce

Run `pwsh -File scripts/reproduce.ps1` on the documented machine, or `node scripts/run.mjs` followed by `python scripts/figures.py` in an environment with [the plotting dependencies](../scripts/requirements.txt). These commands refresh generated files. Timing, memory and render metadata vary. The archived [trial rows](../results/raw/trials.jsonl) contain each problem, config, reference, frame and runtime. [Traces](../results/raw/traces.jsonl) contain per-tick progress for seed 1009. Separate files in the same directory contain the three demo histories.

[Compact CSV](../results/summary/comparison.csv) · [Full statistics](../results/summary/statistics.csv) · [Analysis](../scripts/analyze.py). Scalar columns have sample SD and two-sided 95% Student t intervals on means. Success has a 95% Wilson interval. A deterministic repetition does not provide evidence about random impairments. `gap` is absolute objective difference even for infeasible iterates. `maxViolation` includes box, balance and summed component imbalances. `first` counts the first stop indication anywhere. `recovery` measures ticks from restoration to the start of the last uninterrupted convergence streak through tick 600. Raw −1 denotes absence, excluded only from those conditional time averages. `pairedSaving` uses the corresponding standard send count. `saving` uses actual active opportunities, so a disabled link never counts as a suppressed event.

[Residuals](../results/figures/convergence.svg) · [Cost](../results/figures/objective.svg) · [Sends](../results/figures/communication.svg) · [Wilson intervals](../results/figures/monte-carlo.svg) · [Repair](../results/figures/recovery.svg) · [Scaling](../results/figures/scale.svg) · [Sensitivity](../results/figures/sensitivity.svg) · [Topology](../results/figures/topology.svg)
