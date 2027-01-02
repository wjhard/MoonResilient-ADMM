# MoonResilient-ADMM

**Resilient distributed optimization and adaptive coordination for MoonBit** · 0.7.0 · [中文](README_CN.md)

MoonResilient-ADMM simulates distributed price consensus, measures unsatisfied demand inside each island and tracks recovery after links return. It targets a single continuous resource with separable, strictly convex quadratic costs, node bounds and a balance constraint.

![Vue workbench running the MoonBit plant model](docs/screens/vpp.png)

## Dynamic allocation and fixed-position UDP in 0.7.0

The [experiment archive](results/recordings/README.md) contains 37,400 rounds from three two-host Wi-Fi runs, separate loopback tests and historical data. Across [six matched pairs](results/recordings/wifi-pilot/pairs.csv) using the original timer, binary quotes reduced bidirectional application payload by 70.57% compared with text. Run `node scripts/verify-recordings.mjs` to check the saved measurements offline.

Run `moon run examples/dynamic_irrigation --target js` to follow three pumps through a demand increase, a capacity limit and recovery. `Engine::redispatch` validates all node updates before changing any state and discards outstanding quotes from the previous problem.

Run `node scripts/pilot-test.mjs` with Node.js 24 for 32 trials on two loopback processes. The [experiment guide](docs/PILOT.md) covers lossless binary frames, early reply faults, two timer variants, automatic stopping, simulated membership changes and a 10,000-round endurance run. Real two-host tests require two authorized Wi-Fi devices. The kit checks raw traces separately from the original experiments.

## Paired two-host UDP trials

Run `node scripts/series-test.mjs` to build and exercise the [20-trial kit](docs/SERIES.md) on loopback. The kit compares full prices with lossless repeat markers, checks all 600 updates per trial against the original standard ADMM endpoints and separates injected reply faults from unmodified runs. [Single-trial instructions](docs/UDP.md) remain available.

## 0.6.0 last-hop bypass

In 64 paired 1,000-node simulations with burst loss and 0–4 ticks of delay, 56 Reroute runs passed the final 30 ticks continuously, compared with 35 for Cascade. The counts for the final 100 ticks were 41 and 6. Mean send attempts rose 0.33% over 600 ticks. Both policies used 3,000 edges and at most 1,000 forwarding attempts per tick. These seeds were separate from threshold selection.

Reroute is opt-in. On independent loss it keeps Cascade's behaviour. The offline workbench now compares seven policies. See [conditions, failures and the independent-loss regression](docs/RESULTS_060.md) and [paired records](results/v060/trials.csv). Run `node scripts/stability.mjs --check` to reproduce the comparison.

## 0.5.1 archived controls

On the original 100 seeds from 0.4, Budgeted retained 200 edges and cut mean sends by 20.60% relative to Diverse. It passed 89 deadlines versus 56. Economy limits the same graph to 450 attempts per tick, passing 57 deadlines but sustaining only one final 30-tick window. With 300 edges Cascade passed all 100 deadlines and sustained 91 windows on these seeds. [Details and caveats](docs/RESULTS_051.md). Reproduce with `node scripts/replication.mjs --check`.

## 0.5.0 forwarding budgets and sustained convergence

In 100 paired plant simulations with burst loss and up to four ticks of delay, bounded forwarding on the same 200 edges reduced mean sends by 20.61%. At tick 600, 81 trials passed versus 59 for the original dual-route policy. With 300 edges, Cascade passed 99 trials, including 95 that passed every one of the final 30 ticks. It used 0.04% more sends on average than the original 200-edge policy. These seeds differ from the 0.4 batch.

The 0.5.0 study compared six policies at 100, 500 and 1,000 nodes. At 1,000 nodes Cascade passed 13/16 deadlines and sustained the last 30 ticks in 6/16 trials. The [experiment notes](docs/RESULTS_050.md) separate the [simulation data](results/v050/summary.csv) from local Wi-Fi gateway echoes and the [two-host UDP kit](docs/UDP.md). Run `node scripts/budget.mjs --check` and `node scripts/tails.mjs --check` for reproduction.

## 0.4.0 experiments

At tick 600 the recommended settings passed all 776 clean combinations of eight built-in scenes and 4–100 nodes, up from 694 with the previous settings. Mean send count rose 26.48%. The workbench separates the engine stop flag from independent KKT verification.

A 100-node plant can opt into ring acceleration or extra physical links. With bursts and delay on the same 200-edge graph, the new forwarding policy passed 56 of 100 paired trials at the deadline versus 12 previously. Mean sends rose 51.91%. Neither policy passed the last 30 ticks continuously in any of these trials. [Conditions and limitations](docs/RESULTS_040.md) · [Data](results/v040/summary.csv). Run `node scripts/scale.mjs --check` to reproduce 4,152 records.

## Run locally

Install [MoonBit](https://www.moonbitlang.com/download/) and Git. These examples use the local checkout. Run from the directory containing `moon.mod`.

```sh
moon version --all
moon test
moon run examples/virtual_power_plant
moon run examples/edge_resource_allocation
moon run examples/industrial_iot
moon run examples/ev_charging
moon run examples/battery_storage
moon run examples/campus_power
moon run examples/cloud_quota
moon run examples/aerial_bandwidth
```

Each command emits 600 JSON lines. Read the final balance together with `mode`, `unmet`, `shortage` and `converged`. Zero net imbalance can conceal a shortage in one island and an equal surplus in another.

| Example | Problem | Disturbance | Final balance error |
|---|---|---|---:|
| [Power](examples/virtual_power_plant) | PV, wind and one-hour battery dispatch, 6 nodes | Light and heavy losses, partition, blackout, repair | 3.36 × 10⁻⁷ kW |
| [Compute](examples/edge_resource_allocation) | Fractional vCPU capacity, 8 nodes | Degraded link and dispatcher isolation | 2.12 × 10⁻¹² vCPU |
| [Factory](examples/industrial_iot) | Bandwidth with minimum reservations, 10 nodes | Burst loss, split, anomalous report, isolation and recovery | 8.78 × 10⁻¹² Mbps |

These are seed 42 simulations. Solver iterations do not advance physical time. The 40 kWh battery starts at 55% SOC. A single one-hour interval with unit efficiency and SOC bounds of 20–90% gives ±14 kW. The compute example divides continuous capacity. It does not assign indivisible jobs.

## Use the library

Add the local dependency via [moon.work and moon.pkg](docs/API.md). With the alias `@mr` this example finds allocations near 5 and 3.

```moonbit
fn main {
  let a : @mr.Node = {a:0.5,b:0.0,lo:0.0,hi:10.0,demand:4.0}
  let edges = try! @mr.ring(2)
  let engine = try! @mr.create([a,{..a,b:2.0}],edges)
  let f = try! engine.run(300)
  println(f.nodes[0].x)
  println(f.nodes[1].x)
}
```

Use `create` with `defaults()` to select Standard, Event or Adaptive. Call `configure` for individual link settings and `step` for interactive use. See [public signatures](pkg.generated.mbti), [failure handling](docs/API.md) and [mathematical derivation](docs/ALGORITHMS.md). An independent bisection and KKT checker lives in `verification`. The optimizer has no import of that package.

## Inspect a live run

With Node 24 and npm, run `npm ci` then `npm run dev` inside `dashboard`. Windows users can run `pwsh -File scripts/start.ps1` from the root. Vite builds a MoonBit ES module, then serves the Vue interface on loopback. Pause, select a link, inject loss or disable it, restore the network, then export JSON. [Walkthrough and screenshots](docs/DEMO_GUIDE.md).

## Evidence

In 1,000 additional six-node burst trials, Adaptive 0.3 passed 992 at tick 600, compared with 966 for 0.2 and 981 for Standard. It sent 27.28% more price messages than 0.2 and 37.49% fewer than Standard, counting each relay hop. [Results and eight failures](docs/RESULTS_030.md) · [previous study](docs/RESULTS_020.md) · [limits](docs/LIMITATIONS.md).

When `config` is omitted, `create` selects settings for long paths and rings. All four tested clean rings and paths (10, 20, 50 and 100 plant nodes) passed at tick 600. The 100-node path used every transmission opportunity. Explicit settings are respected. Run `node scripts/resilience.mjs --check` to reproduce 5,427 rows, and `node scripts/udp.mjs` to build and check the [two-peer UDP kit](docs/UDP.md).

### Archived 0.1 and 0.2 comparison

![Success and message attempts](results/v020/paired.png)

Run `node scripts/paired.mjs --check` from a full clone to check 4,860 rows. The six-peer TCP integration test in `node scripts/loopback.mjs` uses synchronous Standard ADMM. The lossy benchmarks run in-process. Build a self-contained HTML workbench with `npm run offline` in dashboard. Import the [example recipe](dashboard/example-replay.json) to reproduce a partition and reconnect.

Run `node scripts/check.mjs` for the four backends, scenarios, MATLAB fixture comparison and an external ZIP import. The native target needs a working C toolchain. The consumer test uses Python 3 from the system or Windows launcher. For the UI, run `npm test` and `npm run build` in `dashboard`. Windows wrappers include `scripts/test.ps1` and `scripts/reproduce.ps1`. [Verification](docs/VERIFICATION.md) · [architecture](docs/ARCHITECTURE.md) · [contributing](CONTRIBUTING.md).

## Origin and release status

A MoonBit port and generalization of [AdapVPP](https://github.com/wjhard/AdapVPP-distributed-control). The [migration record](docs/MIGRATION.md) distinguishes the original code, newly implemented protocol and reference fixtures. The author confirms ownership of the source work and experiments. This port is distributed under the [MIT License](LICENSE). Third-party components retain their own licenses. [Publication checks](docs/PUBLISH.md). The package archive omits the web app, experiment files and release materials. Relative links to these assets require the full checkout.
