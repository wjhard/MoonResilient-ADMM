# Library reference · 0.6.0

The root package is `wjhard/moonresilient-admm`. Use an explicit `@mr` alias. [Generated signatures](../pkg.generated.mbti) reflect the installed compiler. The library has no browser, Node, MATLAB or Python dependency.

## Reroute in 0.6

For an Adaptive plant ring of at least 20 nodes, select `@sc.Reroute` in `Scene::plan`. This uses Cascade's graph, penalty, heartbeat and cap. For custom graphs, set `reroute=true`, `cascade=true`, `multipath=true` and a nonnegative `relay_budget` with Adaptive and heartbeat 1. Leave `reserve` off. An eligible two-hop branch needs another active triangle to bypass its final link. Only a final link with persistent burst loss enables this behaviour. Its configured transition rates must both be positive, sum to less than one and have `burst > loss`. On uniformly independent links the policy follows Cascade, including retry handling. The bypass requires a destination age of seven ticks with two consecutive past misses or at least eight ticks with a miss in the previous slot. Changing `relay_after` can postpone eligibility.

`Frame.relay_bypasses` counts new bypass copies within `relay_reused`. `Frame.relay_pruned` counts pending copies replaced by a newer launch on the same branch within `relay_superseded`. Neither counter measures actual sends. Use `sent` and `relay_hops` for that. The decision relies on simulated probe history and cache timestamps. See [the paired trials](RESULTS_060.md).

Existing calls to `create` default to `reroute=false`. Exhaustive matches on `Profile` need a `Reroute` case. If constructing records by hand, add `reroute` to `Plan` and the two counters to `Frame`.

## Use from a second module

Create a parent directory containing the library in `MoonResilient` and your module in `consumer`. In the parent `moon.work` set `members = ["MoonResilient", "consumer"]`. In `consumer/moon.mod` use the following dependency. The workspace resolves it locally. This example resolves the workspace dependency.

```text
name = "example/probe"
import { "wjhard/moonresilient-admm@0.6.0" }
```

In `consumer/moon.pkg` declare the root package. For numerical verification also import `"wjhard/moonresilient-admm/verification" @verify`.

```text
import { "wjhard/moonresilient-admm" @mr }
pkgtype(kind: "executable")
```

Save this as `consumer/main.mbt`, then run `moon run . --target js` from that module. [The consumer test](../scripts/consumer.mjs) checks the two-node allocation from a freshly packaged ZIP in an isolated workspace.

```moonbit
fn main {
  let a : @mr.Node = {a:0.5,b:0.0,lo:0.0,hi:10.0,demand:4.0}
  let edges = try! @mr.ring(2)
  let config = { ..@mr.defaults(), seed:7, algorithm:@mr.Adaptive }
  let engine = try! @mr.create([a,{..a,b:2.0}],edges,config~)
  let first = try! engine.run(300)
  println(first.nodes[0].x)
  try! engine.configure(edges[0],@mr.clean(),enabled=false)
  try! engine.step()
  println(engine.frame().mode)
  engine.restore()
  let final_frame = try! engine.run(300,early=true)
  println(final_frame.converged)
}
```

## Model and graph

| Operation | Inputs and output |
|---|---|
| `Node` | Public record of doubles `a,b,lo,hi,demand`. Cost `a x² + b x`. Demand shares may be signed. `cost(x)`, `project(x)` and `supply(price)` are low-level arithmetic. Call `validate()` on external records. |
| `deficit(nodes)`, `validate(nodes)` | Reject an empty list and invalid coefficients. Deficit is positive for a shortage, negative for forced excess. Validation rejects either sign. Each field must be finite, magnitude ≤ 10¹⁰, `a ≥ 10⁻¹⁰` and `lo ≤ hi`. |
| `norm(x)`, `distance(x,y)` | Euclidean norm for finite, scaled inputs. Distance rejects size mismatch and nonfinite result. Raw norm and cost propagate IEEE overflow. |
| `Edge`, `ring(n)` | Node ID is its zero-based index in the array. Each undirected `{a,b}` appears once. Empty and singleton rings have no edge. The two-node ring has one. |
| `components(n,edges)` | Returns the lowest ID in the component of each vertex. Rejects invalid IDs, loops and parallel edges. Empty graph returns an empty array. |
| `create(nodes,edges,config?,relay?,rejoin?,multipath?,relaxation?)` | Copies local records and constructs an engine. Pass all potential edges at creation. Enable or disable them later. To change node membership or coefficients, construct another engine. |

## Configuration

Start with `@mr.defaults()` and update fields using record spread. Time is a discrete step.

| Key | Default | Domain and meaning |
|---|---|---|
| algorithm | Adaptive | Standard sends every active tick. Event checks price change or heartbeat. Adaptive also retries aging caches, detects timeouts and filters weak edges. |
| rho, initial | 0.7, 2 | Finite penalty in [10⁻¹⁰,10¹⁰] and initial price of magnitude ≤ 10²⁰ |
| tolerance | 0.001 | Positive finite limit for each residual, balance and report discrepancy |
| seed | 42 | Signed 32-bit seed. Keep edge order fixed for replay. |
| low, high, dwell | 0.30, 0.40, 6 | 0 ≤ low < high ≤ 1 and nonnegative tick count. Loss of connectivity can force immediate degradation. |
| policy | `policy()` | Initial absolute threshold 0.02, heartbeat 5, ttl 12. Finite nonnegative threshold, integer ages 1 to 100000. |
| channel | `clean()` | Good-to-bad `good_bad=0`, bad-to-good `bad_good=1`, good loss `loss=0`, bad loss `burst=1`, maximum delay `delay=0`. Probabilities in [0,1], uniform integer delay up to 10000. |

## Sparse topology tuning

`create(nodes, edges)` now calls `defaults().for_network(n, edges)`. It selects a starting penalty and heartbeat for connected simple paths and cycles with at least ten nodes. Inspect `engine.settings()` to see the selected configuration. Explicit `config` values win. For custom settings call `my_config.for_network(n, edges)` once before creation. The lower-level `tune_topology` works from four nodes.

Span is n−1 on a path and floor(n/2) on a cycle. The initial penalty is multiplied by 1.4 × min(100, span). Heartbeat caps are 2 for spans 20–79 and 1 from 80. The heuristic assumes comparable coefficient scales. Do not tune a previously scaled configuration.

Pass `relay=false` to disable burst copies and the post-timeout full-rate interval. With the default options both features apply only to Adaptive on channels with positive `good_bad`. Explicit `rejoin` and `multipath` settings are described below. A timed-out burst link returning to service triggers 48 full-rate ticks across the active graph.

`Node::local_price(rho,degree,sum)` accepts a positive active degree and the sum of signed incident terms. `pair_step(u,own,remote)` returns the new edge price and signed dual for one endpoint. The TCP example uses both primitives. The caller must establish message order and freshness before applying a pair update.

## Controls and queries

- `step()` advances once. `run(ticks,early=false)` returns a Frame, optionally stopping after three consecutive qualifying ticks. A zero budget returns the present measurement. `frame()` takes a fresh snapshot. Avoid early exit when future faults are scheduled.
- `configure(edge,channel,enabled=true)` replaces both directional channel configurations of a registered edge. `set_online(id,false)` removes communications only. `report(id,value)` evaluates a claim against the simulated allocation, penalizing invalid reports. `restore()` restores default connectivity, starting channels and full trust. The next tick recomputes connectivity. Accumulated counters survive.
- `audit()` returns all logged events. A frame has the latest 32. The library is synchronous and mutable. Use a separate engine per run.
- `Frame.nodes` contains `id,x,lo,hi,demand,trust,online,cluster`. Group by `cluster` and sum `x-demand` for each local balance. `edges` gives `a,b,up,active,quality`. A reachable edge may be excluded from coordination.
- `step,mode,switches,quality,events,resyncs,blocked,streak` describe the clock and supervisor. Resyncs count supervisor transitions that invalidate the stop streak. Blocked counts active directions lacking a sufficiently recent post-epoch price. Streak counts consecutive qualifying ticks. Mode values are Global, Local and Autonomous. `primal,dual,balance,cost,demand,converged` describe the optimization. `unmet,surplus` sum the respective component imbalances. `shortage,excess` use capacity bounds. The former include transient error, the latter measure structural infeasibility.
- `sent` and `lost` include relay hops and retries. `relay_hops` and `relay_lost` isolate that cost. `received` counts end-to-end acceptances, including `relayed` copies. `stale` counts rejected/flushed mailbox packets. These counters do not form a packet conservation equation when relaying is active. `latency` averages accepted delays. `saving` is one minus attempts divided by active directed transmission opportunities, zero before any opportunity. It may be negative with relays. The [paired comparison](RESULTS_030.md) uses the actual Standard send count.
- `@verify.solve(nodes)` returns `x,cost,price,kkt`. `@verify.kkt(nodes,x,price)` checks box limits, balance and marginal costs with the correct bound signs. An invalid argument returns positive infinity. Use after the run.

## 0.4 options

Import the scenarios package as `@sc` to use the workbench settings. With `let s = try! @sc.plant(100)`, construct `let p = try! s.plan(0, @mr.defaults(), @sc.Balanced)` and `let engine = try! p.start()`. Legacy keeps the old scene settings. Intensive keeps the ring and updates every tick. Shortcuts and Diverse add an undirected edge from each node to its neighbor at offset floor(sqrt(n)). Those three experiments require a plant ring of at least 20 nodes. Inspect `p.scene.edges`, `p.config`, `p.relaxation` and `p.multipath` before comparing results.

- `create` accepts optional `relaxation` in (0,2), default 1. The update of a fresh pair uses α times each cached price plus (1−α) times the last committed edge value. The live residual continues to use the actual price. The independent verifier is never called by the engine. `run(early=true)` tests the engine flag alone.
- `relay` controls forwarding. `rejoin` controls the temporary full rate after a burst timeout and defaults to the value of relay. Explicit `multipath=true` permits replication on independent-loss channels and a second internally disjoint detour under delay. The two routes carry the original sequence and creation tick. A cut clears both route caches.
- `relay_unroutable` counts eligible attempts without any feasible detour. The in-flight counters `relay_expired`, `relay_superseded` and `relay_canceled` describe expiry, arrival of an equal or newer price and removal after topology changes. They exclude later mailbox rejections.
- `adjust_link` changes loss and/or delay without resetting other fields or enabling a disabled link. `configure` still replaces the entire channel. Capacity checks use compensated sums and a rounding allowance of two binary64 machine epsilons times the larger absolute total at the relevant bound.

## 0.6.0 forwarding age

Use `@sc.Economy` on the plant ring to keep the Budgeted graph and ρ. It selects Adaptive cascading when the requested algorithm is Adaptive, with a global cap of floor(n/2) hops per tick and a forwarding trigger at cache age min(8, ttl). It does not alter the message lifetime. Pattern matches need an Economy case. If constructing Plan records explicitly, provide the optional-valued field `relay_after` or use Scene::plan.

For custom graphs `create(..., relay_budget=50, multipath=true, cascade=true, relay_after=8)` requires an Adaptive config with heartbeat 1. The trigger must be between 1 and min(ttl, 12). Omit it for the automatic age threshold. An explicit threshold requires a budget.

## 0.5 bounded forwarding

The plant profiles below require at least 20 nodes on the original ring. For `n` nodes the additional offsets are `s=floor(sqrt(n))` and optionally `s+1`. The limit applies to actual forwarding attempts per tick in Adaptive mode. A Standard or Event plan keeps the selected graph but does not use the relay budget.

| Profile | Offsets | Edges | Limit | Forwarding |
|---|---|---:|---:|---|
| Budgeted | 1, s | 2n | 2n | two alternate paths using direct receipts |
| Triangles | 1, s, s+1 | 3n | n | two paths using direct receipts |
| Reserve | 1, s, s+1 | 3n | n | up to two additional paths when cache age reaches nine |
| Cascade | 1, s, s+1 | 3n | n | allow a previously validated relay receipt at an intermediate node |

Use `let p = try! s.plan(0, @mr.defaults(), @sc.Cascade)` and `let e = try! p.start()`. The optional `create` argument `relay_budget` accepts a nonnegative integer with Adaptive and heartbeat 1. Omission preserves the earlier policy. Zero selects the bounded controller and disables new forwarding. `reserve=true` and `cascade=true` each require an explicit budget and `multipath=true`. Plans use these flags separately. Pattern matches on Profile need to cover the four new variants.

`Frame.relay_budget` is the per-tick cap or −1 for no cap. `relay_reused` counts flights launched from an existing quote. `relay_postponed` counts pending attempts deferred for lack of budget, including repeat deferrals. A forwarded hop is charged even when lost. Direct messages are counted separately within total `sent`. Quotations forwarded through a cache retain their original creation tick. The simulator has shared access to cache age and membership. See [experiment details](RESULTS_050.md) for the cost of this assumption.

## Failure handling

`Invalid` has `Input(String)`, `Infeasible(Double)` and `Numeric(String)` variants. The last covers price divergence, distance overflow and unreachable reference precision. Use `try ... catch` with all three cases on untrusted data. The fixed-input examples use `try!`, which aborts on bad input. After a numerical exception discard that engine. A run reaching its budget returns the measured state with `converged=false` if the stop test failed. A partition can leave global balance at zero while local needs remain unmet. Inspect mode, groups, deficits and the event log together.
