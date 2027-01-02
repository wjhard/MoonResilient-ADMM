# Change log

## 0.7.0 · development

- Add atomic `Engine::redispatch` and the irrigation example. Engine and Session now use abstract declarations with their existing external methods.
- Compare text and full-precision binary UDP frames, replay timing on archived logs, and test dynamic stopping, logical membership changes and early faults. Keep the original single and paired experiments separately runnable.
- Export a live local monitor, offline paired report and CSVs. Continue to accept 0.6.0 workbench recipes.

## 0.6.0 · development

- Add opt-in Reroute to forward around a stalled final link under the Cascade hop cap. Replace superseded pending retries on the same branch. Keep Cascade behaviour on independent links.
- Add two Frame counters and the Plan flag `reroute`. Update exhaustive Profile matches for `Reroute`. Existing create calls retain their previous behaviour.
- Compare 237 paired inputs and separate four causes of missed ticks. Add the seventh workbench policy, expand the scale export to 37 columns and retain 0.5.1 replay support.

## 0.5.1 · development

- Add optional forwarding age and the Economy plant profile. Existing plan constructors use automatic thresholds unless explicitly overridden. Code constructing Plan records or matching Profile variants needs the new field or case.
- [Recheck the archived controls](docs/RESULTS_051.md) and compare forwarding limits on the original 100 seeds. Keep the separate 100-seed low-budget comparison.
- Fix the relay label in independent-loss reports, keep 0.5.0 replay support and add same-seed workbench presets.

## 0.5.0 · development

- Add explicit Budgeted, Triangles, Reserve and Cascade plant profiles. Count attempted hops, reused quotes and deferrals. Preserve the default controller. Exhaustive matches on the public Profile enum must handle four additional variants.
- Compare six policies in the offline worker, including 500 and 1,000 nodes. Export CSV and accept 0.4 replay commands. [Experiments and failure analysis](docs/RESULTS_050.md) include the original deadlines.
- Add a bounded RTT estimator to the two-process UDP kit, a paired report checker and optional Windows Wi-Fi route and gateway measurements. The gateway traces do not measure two-host UDP performance.

## 0.4.0 · development

- Tune the built-in scenarios and add explicit plant experiments for ring acceleration, extra links and two detours. [Scale trials](docs/RESULTS_040.md) include every unmet deadline.
- Check capacity boundaries with compensated sums. Cache physical connectivity until availability changes. Separate forwarding from rejoin acceleration and count rejected detours.
- Give each workbench run a MoonBit handle. Display engine and independent checks separately, retain combined link faults and export versioned replay instructions when full data exceeds 128 MiB.

## 0.3.0 · development

- Adaptive burst recovery uses alternate paths, bounded retries and a temporary full-rate interval after a timed-out link returns. Frames expose relay_hops, relay_lost and relayed. Sent and lost now include forwarding attempts.
- Omitted configurations select settings for long paths and rings. Pass an explicit configuration and relay=false for the earlier direct-only behavior.
- Add paired replay presets, a two-process UDP kit and [5,427 trials](docs/RESULTS_030.md), including 1,000 new burst seeds.

## 0.2.0

- Separate stale prices from link failure. Apply per-edge recovery and selectively reset infeasible islands. Expose blocked directions, streak and resynchronization counts.
- Add optional sparse topology tuning, five allocation examples and hourly battery budget construction.
- Add paired regression data with a pinned 0.1 comparator, six TCP peers and an offline replay workbench with custom graph input and exportable reports.
- The Frame record gained three fields. The low/high defaults are now 0.30/0.40. Old replay inputs are recomputed with the current solver.

## 0.1.0 · local development · 2026-12-15

- Generalized the AdapVPP edge equations to arbitrary sparse graphs with signed demand, explicit capacity errors and an independent reference solver.
- Added directed Markov channels, delay queues, price events, quarantine and three coordination modes. Corrected mode selection on total link loss and added cache-age retries after observing false timeouts.
- Added three applications, MATLAB comparisons, fixed-budget experiments, confidence intervals, the browser workbench and package import checks.

There is no public release or registry tag.
