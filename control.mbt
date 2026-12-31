///|
#derive(Eq, Debug, ToJson)
pub(all) enum Algorithm {
  Standard
  Event
  Adaptive
}

///|
#derive(ToJson)
pub(all) struct Config {
  algorithm : Algorithm
  channel : Channel
  policy : Policy
  rho : Double
  initial : Double
  tolerance : Double
  seed : Int32
  low : Double
  high : Double
  dwell : Int32
}

///|
pub fn defaults() -> Config {
  {
    algorithm: Adaptive,
    channel: clean(),
    policy: policy(),
    rho: 0.7,
    initial: 2.0,
    tolerance: 0.001,
    seed: 42,
    low: 0.30,
    high: 0.40,
    dwell: 6,
  }
}

///|
priv struct Link {
  edge : Edge
  left : Mail
  right : Mail
  mut channel : Channel
  mut enabled : Bool
  mut up : Bool
  mut timeout : Bool
  mut epoch : Int32
  mut silent : Int32
}

///|
fn Link::quality(self : Link) -> Double {
  if !self.up {
    return 0.0
  }
  (self.left.wire.quality + self.right.wire.quality) * 0.5
}

///|
pub struct Engine {
  priv relay : Bool
  priv rejoin : Bool
  priv multipath : Bool
  priv reroute : Bool
  priv mut bypasses : Int32
  priv mut pruned : Int32
  priv side_routes : Map[(Int32, Int32), Array[Mail]]
  priv cascade : Bool
  priv reserve : Bool
  priv extra : Map[(Int32, Int32), Array[Array[Mail]]]
  priv relay_after : Int32?
  priv relay_budget : Int32
  priv mut postponed : Int32
  priv mut reused : Int32
  priv mut adjacency : Array[Array[(Int32, Int32, Mail)]]
  priv launched : Map[(Int32, Int32), Int32]
  priv backups : Map[(Int32, Int32), Array[Mail]]
  priv relaxation : Double
  priv mut connected : Bool
  priv routes : Map[(Int32, Int32), Array[Mail]]
  priv flights : Array[Flight]
  priv mut fast_until : Int32
  priv mut hops : Int32
  priv mut hop_loss : Int32
  priv mut unroutable : Int32
  priv mut expired_copies : Int32
  priv mut superseded : Int32
  priv mut canceled : Int32
  priv core : Solver
  priv cfg : Config
  priv links : Array[Link]
  priv online : Array[Bool]
  priv trust : Array[Double]
  priv active : Array[Bool]
  priv mut labels : Array[Int32]
  priv mut clock : Int32
  priv mut mode : String
  priv mut changed : Int32
  priv mut resyncs : Int32
  priv mut blocked : Int32
  priv mut switches : Int32
  priv mut quality : Double
  priv mut good : Int32
  priv mut opportunities : Int32
  priv mut primal : Double
  priv mut dual : Double
  priv events : Array[String]
}

///|
pub fn create(
  nodes : Array[Node],
  edges : Array[Edge],
  config? : Config,
  relay~ : Bool = true,
  rejoin? : Bool,
  multipath~ : Bool = false,
  relay_budget? : Int32,
  relay_after? : Int32,
  reserve~ : Bool = false,
  cascade~ : Bool = false,
  reroute~ : Bool = false,
  relaxation~ : Double = 1.0,
) -> Engine raise Invalid {
  let c = match config {
    Some(manual) => manual
    None => defaults().for_network(nodes.length(), edges)
  }
  if !relaxation.is_finite() || relaxation <= 0.0 || relaxation >= 2.0 {
    raise Input("relaxation outside (0, 2)")
  }
  if relay_after is Some(age) &&
    (relay_budget is None || age < 1 || age > Int32::min(c.policy.ttl, 12)) {
    raise Input(
      "explicit forwarding age requires a budget and a value in 1..min(ttl,12)",
    )
  }
  if reroute && (reserve || !cascade) {
    raise Input(
      "rerouting requires cascade and cannot share branches with reserve",
    )
  }
  if (reserve || cascade) && (!multipath || relay_budget is None) {
    raise Input(
      "reserve and cascade routes need a budget and multipath forwarding",
    )
  }
  if relay_budget is Some(b) &&
    (b < 0 || c.policy.heartbeat != 1 || c.algorithm != Adaptive) {
    raise Input(
      "budgeted forwarding needs adaptive one-tick transmissions and a nonnegative cap",
    )
  }
  let p = c.policy
  c.channel.validate()
  if !c.tolerance.is_finite() ||
    c.tolerance <= 0.0 ||
    p.heartbeat < 1 ||
    p.heartbeat > 100000 ||
    p.ttl < 1 ||
    p.ttl > 100000 ||
    p.threshold < 0.0 ||
    !p.threshold.is_finite() ||
    !(c.low >= 0.0 && c.low < c.high && c.high <= 1.0) ||
    c.dwell < 0 {
    raise Input("invalid controller options")
  }
  let core = solver(nodes, edges, c.rho, c.initial)
  let links = Array::makei(edges.length(), fn(k) {
    let edge = edges[k]
    let seed = c.seed * 1664525 + k * 104729
    Link::{
      edge,
      left: mailbox(edge.a, seed, link=k),
      right: mailbox(edge.b, seed + 37, link=k),
      channel: c.channel,
      enabled: true,
      up: true,
      timeout: false,
      epoch: 0,
      silent: 0,
    }
  })
  let n = nodes.length()
  let labels = components(n, edges)
  let mode = if edges.is_empty() {
    "Autonomous"
  } else if labels.all(i => i == 0) {
    "Global"
  } else {
    "Local"
  }
  {
    core,
    relay,
    rejoin: rejoin.unwrap_or(relay),
    multipath,
    relay_after,
    relay_budget: relay_budget.unwrap_or(-1),
    adjacency: [],
    postponed: 0,
    reused: 0,
    launched: Map([]),
    backups: Map([]),
    reserve,
    reroute,
    bypasses: 0,
    pruned: 0,
    side_routes: Map([]),
    cascade,
    extra: Map([]),
    relaxation,
    connected: labels.all(i => i == 0),
    routes: Map([]),
    flights: [],
    fast_until: 0,
    hops: 0,
    hop_loss: 0,
    unroutable: 0,
    expired_copies: 0,
    superseded: 0,
    canceled: 0,
    cfg: c,
    links,
    online: Array::make(n, true),
    trust: Array::make(n, 1.0),
    active: Array::make(edges.length(), true),
    labels,
    clock: 0,
    mode,
    changed: -c.dwell,
    resyncs: 0,
    blocked: 0,
    switches: 0,
    quality: 1.0,
    good: 0,
    opportunities: 0,
    primal: 0.0,
    dual: 0.0,
    events: [],
  }
}

///|
fn Engine::record(self : Engine, message : String) -> Unit {
  self.events.push("t=\{self.clock} \{message}")
}

///|
pub fn Engine::audit(self : Engine) -> Array[String] {
  self.events.copy()
}

///|
pub fn Engine::configure(
  self : Engine,
  edge : Edge,
  channel : Channel,
  enabled~ : Bool = true,
) -> Unit raise Invalid {
  channel.validate()
  for l in self.links {
    if l.edge == edge || (l.edge.a == edge.b && l.edge.b == edge.a) {
      l.enabled = enabled
      l.channel = channel
      self.record(
        "link \{edge.a}/\{edge.b} enabled=\{enabled} delay=\{channel.delay} loss=\{channel.loss}",
      )
      return
    }
  }
  raise Input("unknown link")
}

///|
/// Change one or both properties without re-enabling a disconnected link.
pub fn Engine::adjust_link(
  self : Engine,
  edge : Edge,
  delay? : Int32,
  loss? : Double,
) -> Unit raise Invalid {
  for l in self.links {
    if l.edge == edge || (l.edge.a == edge.b && l.edge.b == edge.a) {
      let updated = {
        ..l.channel,
        delay: delay.unwrap_or(l.channel.delay),
        loss: loss.unwrap_or(l.channel.loss),
      }
      self.configure(edge, updated, enabled=l.enabled)
      return
    }
  }
  raise Input("unknown link")
}

///|
pub fn Engine::set_online(
  self : Engine,
  id : Int32,
  online : Bool,
) -> Unit raise Invalid {
  if id < 0 || id >= self.online.length() {
    raise Input("unknown node")
  }
  self.online[id] = online
  self.record("node \{id} online=\{online}")
}

///|
/// A simulator authority can re-admit nodes and restore the starting channel configuration.
pub fn Engine::restore(self : Engine) -> Unit {
  for l in self.links {
    l.enabled = true
    l.channel = self.cfg.channel
  }
  self.online.fill(true)
  self.trust.fill(1.0)
  self.record("operator restore")
}

///|
pub fn Engine::report(
  self : Engine,
  id : Int32,
  value : Double,
) -> Unit raise Invalid {
  if id < 0 || id >= self.online.length() {
    self.record("unknown source \{id}")
    raise Input("unknown source")
  }
  let n = self.core.nodes[id]
  if !value.is_finite() ||
    value < n.lo ||
    value > n.hi ||
    (value - self.core.x[id]).abs() > self.cfg.tolerance {
    self.trust[id] = Double::max(0.0, self.trust[id] - 0.65)
    self.record("node \{id} invalid report, trust=\{self.trust[id]}")
  } else if self.trust[id] >= 0.5 {
    self.trust[id] = Double::min(1.0, self.trust[id] + 0.02)
  }
}

///|
fn Engine::admitted(self : Engine, id : Int32) -> Bool {
  self.online[id] && self.trust[id] >= 0.5
}

///|
fn Engine::reset_edge(self : Engine, k : Int32) -> Unit {
  let l = self.links[k]
  l.epoch = self.clock
  l.left.flush(self.clock)
  l.right.flush(self.clock)
  self.core.pairs[k].z = self.core.initial
  self.core.pairs[k].u = 0.0
}

///|
fn Engine::sense(self : Engine) -> Unit raise Invalid {
  let t = self.clock
  let c = self.cfg
  let mut q = 0.0
  let mut changed = false
  let live : Array[Edge] = []
  for k, l in self.links {
    let e = l.edge
    let up = l.enabled && self.admitted(e.a) && self.admitted(e.b)
    for m in [l.left, l.right] {
      m.wire.advance(l.channel, t, up)
    }
    // Simulated probe outcomes exist even when price transmission is suppressed.
    // Do not confuse an expired price with a bidirectional outage.
    l.silent = if up && l.left.wire.drop && l.right.wire.drop {
      Int32::min(16, l.silent + 1)
    } else {
      0
    }
    // A one-way delivery stall gets two quality windows for probe retries.
    let timeout = c.algorithm == Adaptive &&
      up &&
      (
        (
          l.silent >= 16 &&
          (
            self.relay_budget < 0 ||
            t - l.left.stamp > c.policy.ttl ||
            t - l.right.stamp > c.policy.ttl
          )
        ) ||
        t - l.left.stamp > Int32::max(48, c.policy.ttl + c.policy.heartbeat) ||
        t - l.right.stamp > Int32::max(48, c.policy.ttl + c.policy.heartbeat)
      )
    let expired = if l.timeout {
      up &&
      (
        l.silent > 0 ||
        l.left.wire.quality < c.high ||
        l.right.wire.quality < c.high ||
        l.channel.delay > c.policy.ttl
      )
    } else {
      timeout && self.active[k]
    }
    if l.up != (up && !expired) {
      changed = true
      self.record(
        "link \{e.a}/\{e.b} reachable=\{up && !expired} timeout=\{expired}",
      )
    }
    // For two probe windows after a burst outage, refresh the entire active graph.
    // A reset changes the local prices of neighbors beyond the rejoining edge.
    if self.rejoin && l.timeout && up && !expired && l.channel.good_bad > 0.0 {
      self.fast_until = t + 2 * l.left.wire.history.length()
    }
    l.timeout = expired
    l.up = up && !expired
    if l.up {
      live.push(e)
    }
    q += l.quality()
  }
  self.quality = if self.links.is_empty() {
    0.0
  } else {
    q / self.links.length().to_double()
  }
  // Link availability is the only input to physical connectivity.
  // The effective graph below also depends on controller decisions.
  if changed {
    self.connected = components(self.online.length(), live).all(i => i == 0)
  }
  let connected = self.connected
  let elapsed = t - self.changed >= c.dwell
  let forced = live.is_empty() ||
    (
      c.algorithm == Adaptive &&
      self.links.all(l => l.quality() < c.low * 0.5) &&
      (!connected || elapsed || self.mode != "Global")
    )
  let desired = if forced {
    "Autonomous"
  } else if c.algorithm != Adaptive {
    if connected {
      "Global"
    } else {
      "Local"
    }
  } else if self.mode == "Autonomous" && (!elapsed || self.quality < c.low) {
    "Autonomous"
  } else if elapsed && self.quality < c.low * 0.5 && connected {
    "Autonomous"
  } else if !connected {
    "Local"
  } else if self.mode == "Global" {
    if elapsed && self.quality < c.low {
      "Local"
    } else {
      "Global"
    }
  } else if elapsed && self.quality >= c.high {
    "Global"
  } else {
    "Local"
  }
  if desired != self.mode {
    self.record(
      "\{self.mode} -> \{desired} connected=\{connected} quality=\{self.quality}",
    )
    self.mode = desired
    self.changed = t
    self.switches += 1
    changed = true
  }
  let effective : Array[Edge] = []
  let touched : Array[Int32] = []
  for k, l in self.links {
    let active = l.up &&
      desired != "Autonomous" &&
      (
        desired != "Local" ||
        c.algorithm != Adaptive ||
        l.quality() >= c.low * 0.5
      )
    if self.active[k] != active {
      changed = true
      touched.push(self.labels[l.edge.a])
      touched.push(self.labels[l.edge.b])
      self.reset_edge(k)
    }
    self.active[k] = active
    if active {
      effective.push(l.edge)
    }
  }
  if changed {
    // The supervisor already computes component feasibility for telemetry.
    // A long infeasible island can carry unbounded price state into a merge.
    if !touched.is_empty() {
      self.canceled += self.flights.length()
      self.flights.clear()
      self.routes.clear()
      self.backups.clear()
      self.side_routes.clear()
      self.extra.clear()
      self.adjacency.clear()
      self.launched.clear()
      let flagged = Array::make(self.labels.length(), false)
      for id in touched {
        flagged[id] = true
      }
      let bounds = Array::makei(self.labels.length(), _ => capacity())
      for i, n in self.core.nodes {
        let id = self.labels[i]
        bounds[id].add(n)
      }
      for k, l in self.links {
        let id = self.labels[l.edge.a]
        if self.active[k] && flagged[id] && bounds[id].gap() != 0.0 {
          self.reset_edge(k)
        }
      }
    }
    self.labels = components(self.online.length(), effective)
    self.resyncs += 1
    self.good = 0
    self.record("resync active links=\{effective.length()}")
  }
}
