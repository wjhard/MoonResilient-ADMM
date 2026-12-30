# Library reference · 0.2.0

The root package is `wjhard/moonresilient-admm`. Use an explicit `@mr` alias. [Generated signatures](../pkg.generated.mbti) reflect the installed compiler. The library has no browser, Node, MATLAB or Python dependency.

## Use from a second module

Create a parent directory containing the library in `MoonResilient` and your module in `consumer`. In the parent `moon.work` set `members = ["MoonResilient", "consumer"]`. In `consumer/moon.mod` use the following dependency. The workspace resolves it locally. There is no registry release.

```text
name = "example/probe"
import { "wjhard/moonresilient-admm@0.2.0" }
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
| `create(nodes,edges,config?)` | Copies local records and constructs an engine. Pass all potential edges at creation. Enable or disable them later. To change node membership or coefficients, construct another engine. |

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

Use `let config = try! @mr.defaults().tune_topology(n, edges)` before creation to opt in. A connected simple path or ring with at least four nodes uses span n−1 or floor(n/2), respectively. The starting penalty is multiplied by 1.4 × min(100, span). For spans of at least 20 the maximum heartbeat is capped at 2. Other valid graphs keep the supplied configuration. The heuristic is specific to similarly scaled problems. Validate a fresh graph rather than repeatedly tuning a previously scaled configuration.

`Node::local_price(rho,degree,sum)` accepts a positive active degree and the sum of signed incident terms. `pair_step(u,own,remote)` returns the new edge price and signed dual for one endpoint. The TCP example uses both primitives. The caller must establish message order and freshness before applying a pair update.

## Controls and queries

- `step()` advances once. `run(ticks,early=false)` returns a Frame, optionally stopping after three consecutive qualifying ticks. A zero budget returns the present measurement. `frame()` takes a fresh snapshot. Avoid early exit when future faults are scheduled.
- `configure(edge,channel,enabled=true)` replaces both directional channel configurations of a registered edge. `set_online(id,false)` removes communications only. `report(id,value)` evaluates a claim against the simulated allocation, penalizing invalid reports. `restore()` restores default connectivity, starting channels and full trust. The next tick recomputes connectivity. Accumulated counters survive.
- `audit()` returns all logged events. A frame has the latest 32. The library is synchronous and mutable. Use a separate engine per run.
- `Frame.nodes` contains `id,x,lo,hi,demand,trust,online,cluster`. Group by `cluster` and sum `x-demand` for each local balance. `edges` gives `a,b,up,active,quality`. A reachable edge may be excluded from coordination.
- `step,mode,switches,quality,events,resyncs,blocked,streak` describe the clock and supervisor. Resyncs count supervisor transitions that invalidate the stop streak. Blocked counts active directions lacking a sufficiently recent post-epoch price. Streak counts consecutive qualifying ticks. Mode values are Global, Local and Autonomous. `primal,dual,balance,cost,demand,converged` describe the optimization. `unmet,surplus` sum the respective component imbalances. `shortage,excess` use capacity bounds. The former include transient error, the latter measure structural infeasibility.
- `sent,received,lost,stale` count attempts, accepted packets, simulated drops and rejected or flushed packets. The difference is in flight. `latency` averages accepted delays. `saving` is one minus attempts divided by active directed transmission opportunities, or zero before any opportunity. Transmission frequency is its complement when opportunities exist. See [paired comparison](RESULTS_020.md) for a different denominator.
- `@verify.solve(nodes)` returns `x,cost,price,kkt`. `@verify.kkt(nodes,x,price)` checks box limits, balance and marginal costs with the correct bound signs. An invalid argument returns positive infinity. Use after the run.

## Failure handling

`Invalid` has `Input(String)`, `Infeasible(Double)` and `Numeric(String)` variants. The last covers price divergence, distance overflow and unreachable reference precision. Use `try ... catch` with all three cases on untrusted data. The fixed-input examples use `try!`, which aborts on bad input. After a numerical exception discard that engine. A run reaching its budget returns the measured state with `converged=false` if the stop test failed. A partition can leave global balance at zero while local needs remain unmet. Inspect mode, groups, deficits and the event log together.
