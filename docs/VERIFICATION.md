# Verification record · 2026-12-15

The Windows run used Moon 0.1.20261207 (454d7df), moonc v1.0.0-rc2+ca74ebe6d, moonrun 0.1.20261207, Node 24.16.0, npm 11.13.0, Python 3.12, MATLAB R2025a, Git 2.54.0.windows.1 and GitHub CLI 2.96.0. The root module uses the standard library only. [Local output](../results/logs/local-check.txt) has machine paths replaced with placeholders.

## Recheck

```sh
moon fmt --check
node scripts/check.mjs
cd dashboard
npm ci
npm test
npm run build
```

To include browser checks install Python Playwright and Chromium in a separate environment, then run `python test/browser.py` inside the dashboard directory. The test serves the production bundle on loopback. The local Windows command is `py -3.12 test/browser.py`. On this machine only the plotting commands use `-s` to avoid a broken user-site NumPy installation. The browser needs user-site greenlet.

| Check | Local observation |
|---|---|
| `moon check`, `moon build` and `moon test` | Wasm, Wasm GC, JS and Native each passed 28 tests. These are the same tests on four backends. |
| `moon coverage analyze -- -f full_summary` | [577/637 coverage points](../results/summary/coverage.txt), 90.58%. Standalone application and MATLAB comparison entry points run separately and have no hits in unit coverage. |
| Independent client | `node scripts/consumer.mjs` generated a local ZIP, rejected forbidden paths, extracted it to a fresh workspace, imported the root package from a second module and checked a known allocation on JS and Wasm. The archived pre-release log predates the addition of the MIT license and repository URL. |
| Demo executables | All three emitted 600 frames, entered degraded operation and returned to a converged global state. |
| Frontend | Three JS tests exercised generated exports. Production build and headless Chromium regression checked controls, faults, restoration, JSON export, widths from 390 to 1920 px and console errors. |
| Hosted CI | [Workflow](../.github/workflows/verify.yml) present. [Hosted runs](https://github.com/wjhard/MoonResilient-ADMM/actions/workflows/verify.yml) are tracked separately. |

## Numerical evidence

The [constructed KKT test](../verification/topologies_wbtest.mbt) uses 27 combinations of node count, graph and method. It constructs the allocation and local costs from an assigned price of 3, including active bounds and a fixed resource. The test requires allocation norm error and KKT violation below 10⁻⁵ after 4,000 ticks. Other tests cover invalid values, capacity endpoints, malformed graphs, delayed arrivals, duplicates, stale packets, heartbeat, mode hysteresis, trust and recovery.

[MATLAB comparison](CROSSCHECK.md) covers 346 synchronized steps of the original ideal standard case across five nodes. The maximum absolute error was 7.11 × 10⁻¹⁴ MW on each of the four backends. The new 600-tick workloads use their own inputs. They do not inherit that result.

An independent replay from a Git archive of `78d59a5` ran `pwsh -File scripts/reproduce.ps1`. Parsed JSON records matched in order across 1,515 endpoints, 19,800 trace observations and 1,800 scene frames after removing only process RSS and elapsed milliseconds. [Benchmark protocol](BENCHMARKS.md) describes failed trials, denominator choices and confidence intervals.
