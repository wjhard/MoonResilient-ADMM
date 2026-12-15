# Cross-check against MATLAB

The ideal standard ADMM run agrees with AdapVPP over all 346 iterations saved by MATLAB. Across 1,730 scalar observations, the largest absolute difference was 7.11 × 10⁻¹⁴ MW, including decimal CSV rounding. This tests the sparse edge update on one input. The weak-channel protocols and stop rules differ.

## Repeat the comparison

Run from the repository root with MoonBit and Node on PATH. The first command uses the saved MATLAB run. The second requires a working native toolchain and refreshes [comparison.json](../results/matlab/comparison.json) after all four runs pass.

```sh
node scripts/compare.mjs
node scripts/compare.mjs js wasm wasm-gc native --save
```

To regenerate the MATLAB files, use a clean sibling checkout named `reference` at [e1699b9](https://github.com/wjhard/AdapVPP-distributed-control/tree/e1699b9fc95ecc8fa5ca8dbef0837c4613c26b5c). For a new checkout only, run the first two commands below. MATLAB requires its own license. On Windows use `matlab -wait -batch` to wait for completion.

```sh
git clone https://github.com/wjhard/AdapVPP-distributed-control.git ../reference
git -C ../reference checkout --detach e1699b9fc95ecc8fa5ca8dbef0837c4613c26b5c
matlab -batch "addpath('scripts'); crosscheck"
node scripts/compare.mjs js wasm wasm-gc native --save
```

[The MATLAB driver](../scripts/crosscheck.m) checks the revision and working tree. It calls the original solver functions directly. Running the old top-level analyses would write into the reference checkout. The driver writes only [standard.csv](../results/matlab/standard.csv) and [crosscheck.json](../results/matlab/crosscheck.json) in this project. The latter contains configuration, seeds, UTC time and the separate economic dispatch solution.

## What the check measures

The new test fixes the demand at 150 MW, split equally among five controllable nodes. It uses the original six undirected links, cost coefficients and capacity limits, initial price 2 and penalty 1. This is a numerical regression case with a ±30 MW storage box. It has no time series or dynamic storage constraint.

[The MoonBit executable](../crosscheck/main.mbt) runs 400 steps without early exit, then calls the independent reference package. [The comparator](../scripts/compare.mjs) checks the inputs, each overlapping step, delivered message counts and the independent solutions. It requires errors below 10⁻⁹ for the saved trajectory, both centralized allocations, centralized objective difference and MoonBit reference KKT residual. It requires the final distributed balance error and maximum difference from the MATLAB centralized solution to be below 10⁻⁴ MW.

On 2026-12-15, MATLAB R2025a (25.1.0.2943329), moon 0.1.20261207 and Node 24.16.0 produced the following results. JS, Wasm, Wasm GC and Native agreed to the precision shown.

| Quantity | Value |
|---|---:|
| MATLAB reference cost | 293.52266287337176 |
| Maximum difference between centralized allocations | 1.42 × 10⁻¹⁴ MW |
| Absolute difference between centralized costs | 1.14 × 10⁻¹³ |
| MoonBit reference KKT residual in double precision | 0 |
| MoonBit distributed balance residual at step 400 | 5.65 × 10⁻⁹ MW |
| Maximum absolute node error at step 400 against MATLAB reference | 4.00 × 10⁻⁶ MW |

## Additional MATLAB runs

These single runs reached the original MATLAB stopping conditions. The four robust runs exercise the old event and buffering logic. They are separate from the MoonBit benchmarks.

| MATLAB method | Delay steps | Loss | Outage steps | Seed | Steps | Max node error vs MATLAB reference (MW) |
|---|---:|---:|---|---:|---:|---:|
| Standard | 0 | 0 | none | 20260702 | 346 | 2.17 × 10⁻⁵ |
| Robust | 0 | 0 | none | 20260703 | 385 | 4.55 × 10⁻⁶ |
| Robust | 2 | 20% | none | 20260704 | 357 | 5.80 × 10⁻⁶ |
| Robust | 5 | 50% | none | 20260705 | 797 | 2.03 × 10⁻⁵ |
| Robust | 2 | 20% | 100 through 200 | 20260706 | 479 | 1.03 × 10⁻⁵ |

MATLAB stops on a small step in allocation, balance and the spread of free marginal costs. Counting to 400 in MoonBit allows a comparison through the full MATLAB trace without assuming identical stopping times.
