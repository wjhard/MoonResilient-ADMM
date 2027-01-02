# MoonResilient-ADMM

Native MoonBit simulation of distributed resource allocation on sparse graphs with delay, loss, partition and recovery. Each node owns its quadratic cost, bounds and demand share. The optimization problem has one scalar resource balance.

## Changing demand in 0.7.0

Use `engine.redispatch(nodes)` with one updated node per existing index. Invalid or infeasible updates raise `Invalid` and leave the previous state intact. A valid change projects the last allocations into the new bounds, clears in-flight prices and resets edge variables. It preserves the topology, channel state, clock and cumulative counters. Call `step` or `run` to obtain fresh residuals. Run `moon run examples/dynamic_irrigation --target js` in the source tree to see how three pumps share a changing flow target. UDP test utilities are distributed separately from the library.

## Last-hop bypass in 0.6.0

On Adaptive plant rings of at least 20 nodes, Reroute can forward a validated quote around a stalled final link. It uses the same 3n edges and n forwarding attempts per tick as Cascade. A newer quote can replace a pending retry on the same branch. The original timestamp and lifetime still apply. This opt-in policy uses the configured burst model, simulated probe history and shared cache ages. On independent channels it follows Cascade. Count every hop in `sent` when comparing traffic.

## Communication budgets in 0.5.1

Economy uses a degree-four graph with 2n undirected edges for n nodes, sends on every active directed edge and caps total forwarding at floor(n/2) per tick. With 100 nodes that is at most 450 send attempts per tick. This experimental profile reduces traffic at the cost of shorter runs of consecutive successful checks. Use Cascade when additional links and a larger send budget are available.

## Plans in 0.5

The scenarios package offers Legacy and Balanced settings for the built-in models. For the plant ring, Intensive uses relaxed pair updates and sends every tick. Shortcuts and Diverse require extra physical connections. Each option has a different communication cost. The engine stop flag checks residuals, balance and cache freshness. Use the verification package separately for an independent KKT check.

For plants with at least 20 nodes, Budgeted caps forwarding at two attempts per node on average each tick. Triangles, Reserve and Cascade each add a second set of shortcuts and share a graph-wide budget equal to the node count. Select these profiles explicitly. In Adaptive mode they send directly on every active directed edge every tick. Frames report cumulative forwarding attempts, reused quotes and deferred attempts. The simulator observes cache timestamps and membership.

## Import

In your moon.pkg file use an explicit alias.

```text
import { "wjhard/moonresilient-admm" @mr }
pkgtype(kind: "executable")
```

## Two-node example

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

The allocations approach 5 and 3. Inspect f.converged, f.balance and f.unmet together. A disconnected network can have zero net imbalance and unmet local demand. Handle Invalid for external inputs instead of using try! as in this fixed example.

Select Standard, Event or Adaptive with the algorithm field of defaults(). The scenarios subpackage provides eight models including charging, storage and bandwidth. With no configuration, create selects starting parameters for paths and rings with at least ten nodes. The settings method exposes them. Explicit configurations are respected. Adaptive burst recovery can be disabled with relay=false. Sent counts include relay hops. Inspect blocked, streak and resyncs when diagnosing stale messages or changes in connectivity. The verification subpackage independently solves the bounded quadratic model and checks KKT conditions. The root library does not call the verifier.

[API](https://github.com/wjhard/MoonResilient-ADMM/blob/main/docs/API.md) · [Algorithms](https://github.com/wjhard/MoonResilient-ADMM/blob/main/docs/ALGORITHMS.md) · [Examples](https://github.com/wjhard/MoonResilient-ADMM/tree/main/examples) · [Limits](https://github.com/wjhard/MoonResilient-ADMM/blob/main/docs/LIMITATIONS.md) · [MIT](https://github.com/wjhard/MoonResilient-ADMM/blob/main/LICENSE)
