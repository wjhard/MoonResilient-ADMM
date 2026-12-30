# Architecture

![Model inputs, MoonBit engine, independent verifier and consumers](../results/figures/arch-overview.svg)

The simulation runs in one process. Each optimization update uses the node's coefficients, demand share and incident edge state. A supervisor sees the network, chooses active links and computes global diagnostics. This split makes packet faults reproducible while keeping experiment controls and diagnostic sums out of the local cost equation. It assumes a common clock, shared edge state and a trusted supervisor.

## Packages and boundaries

| Package or directory | Responsibility |
|---|---|
| [Root library](../moon.pkg) | Owns the validated model and all mutable engine state. There is no dependency on the reference solver. |
| [scenarios](../scenarios/scenes.mbt) | Builds eight allocation problems. Demo schedules inject channel and node faults before selected steps. |
| [examples](../examples/) | Eight executable clients emit frame histories as JSON lines. |
| [verification](../verification/reference.mbt) | Solves the same model by independent scalar bisection and checks KKT signs. |
| [bridge](../bridge/bridge.mbt) | Compiles to an ES module. The browser calls setup, tick and fault. One session holds the selected engine and a separate standard engine. |
| [dashboard](../dashboard/simulation.js) | Vue renders snapshots and exports frames, compact replay commands and text summaries. |
| [benchmarks](../benchmarks/trial.mbt) | MoonBit runs trials. [Node](../scripts/paired.mjs) builds two versions, checks paired inputs and records every endpoint. |
| [crosscheck](../crosscheck/main.mbt) | Repeats a pinned five-node problem. [The comparator](../scripts/compare.mjs) reads MATLAB results only after receiving the MoonBit output. |

The browser bridge computes a reference cost at reset for display. At every tick both engines run independently with the same external inputs. The benchmark calls the reference solver after iteration. Neither client passes the result into `create` or `Engine.step`.

The [UDP kit](UDP.md) exchanges prices between two MoonBit endpoints with idempotent responses. The separate [loopback test](../scripts/loopback.mjs) exercises the same local price and pair primitives across six processes over TCP. It tests a synchronized Standard solver with a scheduled logical edge outage. The workbench and paired benchmarks continue to run in process.

## One clock tick

![Core files and execution order](../results/figures/arch-modules.svg)

1. [Control](../control.mbt) advances both [channel](../channel.mbt) directions of every configured edge and checks reachability. [Graph traversal](../graph.mbt) gives physical connectivity. The mode determines which links remain active.
2. The engine recomputes component labels when needed. Changed edges and affected infeasible components discard history. Unrelated edges keep their queues, prices and multipliers. The model and cumulative counters survive.
3. [Consensus](../consensus.mbt) accumulates each endpoint's signed incident terms. Nodes solve against the previous edge state. A disconnected node projects its demand into its own box.
4. [Relay](../relay.mbt) advances alternate-path copies on burst channels. [Transport](../transport.mbt) attempts transmissions and consumes due packets. A pair updates only after both mailboxes have valid unconsumed data. The latest valid datum can replace an older unconsumed one.
5. [Engine](../engine.mbt) measures disagreement, movement and balance. A frame copies node and edge readings on request. It carries the last 32 events. Use `audit()` for the full event list.

![Two ticks with different arrival times](../results/figures/arch-sequence.svg)

At tick k both endpoints send. Only the left packet arrives immediately. At k + 1 the right packet arrives before the left sample expires. The edge can now update once, even if the left endpoint sends nothing new. The next solve reads that update. This diagram illustrates a possible sequence without claiming a measured latency.

## Operational limits

A topology has a fixed set of potential edges for the life of an engine. Configure individual links or isolate and restore nodes at runtime. Create a new engine for a new set of nodes, bounds or potential edges. Communication isolation leaves physical capacity in place. A generator outage that removes capacity needs a different model.

With V nodes and E configured links, a graph pass visits O(V + E) entries, assuming expected constant-time map operations. Each step also scans pending envelopes on active directions. If B is the total number buffered, the work per tick is O(V + E + B). Queues grow with the configured delay. The event log and any client-side frame history add memory over time. Long runs need their own retention policy and must stay within the engine's signed 32-bit counters.

For numerical definitions and transition precedence see [Algorithms](ALGORITHMS.md). To redraw all four diagrams in PNG (300 dpi), SVG and PDF, install Matplotlib and run `py -3.12 -s scripts/architecture.py` on Windows or `python3 scripts/architecture.py` on Unix. The drawing script checks label overlaps and canvas bounds.
