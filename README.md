# MoonResilient-ADMM

**Resilient distributed optimization and adaptive coordination for MoonBit** · 0.1.0 · [中文](README_CN.md)

MoonResilient-ADMM simulates distributed price consensus, measures unsatisfied demand inside each island and tracks recovery after links return. It targets a single continuous resource with separable, strictly convex quadratic costs, node bounds and a balance constraint.

![Vue workbench running the MoonBit plant model](docs/screens/vpp.png)

## Run locally

Install [MoonBit](https://www.moonbitlang.com/download/) and Git. These examples use the local checkout. No Mooncakes version has been published. Run from the directory containing `moon.mod`.

```sh
moon version --all
moon test
moon run examples/virtual_power_plant
moon run examples/edge_resource_allocation
moon run examples/industrial_iot
```

Each command emits 600 JSON lines. Read the final balance together with `mode`, `unmet`, `shortage` and `converged`. Zero net imbalance can conceal a shortage in one island and an equal surplus in another.

| Example | Problem | Disturbance | Final balance error |
|---|---|---|---:|
| [Power](results/figures/virtual_power_plant.svg) | PV, wind and one-hour battery dispatch, 6 nodes | Light and heavy losses, partition, blackout, repair | 6.78 × 10⁻⁷ kW |
| [Compute](results/figures/edge_resource_allocation.svg) | Fractional vCPU capacity, 8 nodes | Degraded link and dispatcher isolation | 1.68 × 10⁻¹⁰ vCPU |
| [Factory](results/figures/industrial_iot.svg) | Bandwidth with minimum reservations, 10 nodes | Burst loss, split, anomalous report, isolation and recovery | 1.92 × 10⁻⁴ Mbps |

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

Across 30 mildly impaired seeds, Adaptive used 1,775.3 directed sends on average versus 7,200 for Standard. Both passed all 30 final checks. Under severe impairment Standard passed 30 and Adaptive passed none. Full results cover 1,515 fixed-budget trials including failed runs. [Protocol, intervals and data](docs/BENCHMARKS.md) · [model boundaries](docs/LIMITATIONS.md).

![Success and 95% Wilson intervals](results/figures/monte-carlo.png)

Run `node scripts/check.mjs` for the four backends, scenarios, MATLAB fixture comparison and an external ZIP import. The native target needs a working C toolchain. The consumer test uses Python 3 from the system or Windows launcher. For the UI, run `npm test` and `npm run build` in `dashboard`. Windows wrappers include `scripts/test.ps1` and `scripts/reproduce.ps1`. [Verification](docs/VERIFICATION.md) · [architecture](docs/ARCHITECTURE.md) · [contributing](CONTRIBUTING.md).

## Origin and release status

A MoonBit port and generalization of [AdapVPP](https://github.com/wjhard/AdapVPP-distributed-control). The [migration record](docs/MIGRATION.md) distinguishes the original code, newly implemented protocol and reference fixtures. The author confirms ownership of the source work and experiments. This port is distributed under the [MIT License](LICENSE). Third-party components retain their own licenses. [Publication checks](docs/PUBLISH.md). The package archive omits the web app, experiment files and release materials. Relative links to these assets require the full checkout.
