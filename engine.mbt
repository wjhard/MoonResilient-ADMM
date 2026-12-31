///|
#derive(ToJson)
pub(all) struct Reading {
  id : Int32
  x : Double
  lo : Double
  hi : Double
  demand : Double
  trust : Double
  online : Bool
  cluster : Int32
}

///|
#derive(ToJson)
pub(all) struct Path {
  a : Int32
  b : Int32
  up : Bool
  active : Bool
  quality : Double
}

///|
#derive(ToJson)
pub(all) struct Frame {
  step : Int32
  mode : String
  cost : Double
  demand : Double
  balance : Double
  primal : Double
  dual : Double
  quality : Double
  relay_hops : Int32
  relay_lost : Int32
  relayed : Int32
  relay_unroutable : Int32
  relay_expired : Int32
  relay_superseded : Int32
  relay_canceled : Int32
  relay_postponed : Int32
  relay_reused : Int32
  relay_bypasses : Int32
  relay_pruned : Int32
  relay_budget : Int32
  sent : Int32
  received : Int32
  lost : Int32
  stale : Int32
  latency : Double
  saving : Double
  converged : Bool
  shortage : Double
  excess : Double
  unmet : Double
  surplus : Double
  switches : Int32
  resyncs : Int32
  blocked : Int32
  streak : Int32
  events : Array[String]
  nodes : Array[Reading]
  edges : Array[Path]
}

///|
pub fn Engine::frame(self : Engine) -> Frame {
  let s = self.core
  let net = Array::make(s.nodes.length(), 0.0)
  let bounds = Array::makei(s.nodes.length(), _ => capacity())
  let mut demand = 0.0
  let mut cost = 0.0
  let nodes = Array::makei(s.nodes.length(), fn(i) {
    let n = s.nodes[i]
    let x = s.x[i]
    let cluster = self.labels[i]
    bounds[cluster].add(n)
    net[cluster] += x - n.demand
    demand += n.demand
    cost += n.cost(x)
    Reading::{
      id: i,
      x,
      lo: n.lo,
      hi: n.hi,
      demand: n.demand,
      trust: self.trust[i],
      online: self.admitted(i),
      cluster,
    }
  })
  let mut unmet = 0.0
  let mut surplus = 0.0
  for d in net {
    if d < 0.0 {
      unmet -= d
    } else {
      surplus += d
    }
  }
  let mut sent = self.hops
  let mut relayed = 0
  let mut received = 0
  let mut lost = self.hop_loss
  let mut stale = 0
  let mut latency = 0
  let edges = Array::makei(self.links.length(), fn(k) {
    let l = self.links[k]
    for m in [l.left, l.right] {
      relayed += m.relayed
      sent += m.sent
      received += m.received
      lost += m.lost
      stale += m.stale
      latency += m.latency
    }
    Path::{
      a: l.edge.a,
      b: l.edge.b,
      up: l.up,
      active: self.active[k],
      quality: l.quality(),
    }
  })
  let events = self.events[Int32::max(0, self.events.length() - 32):].to_owned()
  {
    step: self.clock,
    mode: self.mode,
    cost,
    demand,
    balance: (surplus - unmet).abs(),
    primal: self.primal,
    dual: self.dual,
    quality: self.quality,
    relay_hops: self.hops,
    relay_lost: self.hop_loss,
    relay_unroutable: self.unroutable,
    relay_expired: self.expired_copies,
    relay_superseded: self.superseded,
    relay_canceled: self.canceled,
    relay_postponed: self.postponed,
    relay_reused: self.reused,
    relay_bypasses: self.bypasses,
    relay_pruned: self.pruned,
    relay_budget: self.relay_budget,
    relayed,
    sent,
    received,
    lost,
    stale,
    latency: latency.to_double() / Int32::max(received, 1).to_double(),
    saving: if self.opportunities == 0 {
      0.0
    } else {
      1.0 - sent.to_double() / self.opportunities.to_double()
    },
    converged: self.good >= 3,
    shortage: bounds.fold(init=0.0, fn(v, x) { v + Double::max(0.0, x.gap()) }),
    excess: bounds.fold(init=0.0, fn(v, x) { v + Double::max(0.0, -x.gap()) }),
    unmet,
    surplus,
    switches: self.switches,
    resyncs: self.resyncs,
    blocked: self.blocked,
    streak: self.good,
    events,
    nodes,
    edges,
  }
}

///|
/// Run one clock tick. A pair commits only when both directional caches have fresh data.
pub fn Engine::step(self : Engine) -> Unit raise Invalid {
  self.clock += 1
  self.sense()
  let c = self.cfg
  let s = self.core
  s.solve_local(self.active)
  let old = s.pairs.map(p => p.z)
  self.blocked = 0
  if self.relay_budget >= 0 {
    self.refresh()
  }
  if !self.flights.is_empty() {
    self.forward()
  }
  for k, l in self.links {
    if !self.active[k] {
      continue
    }
    self.opportunities += 2
    let policy = if self.clock < self.fast_until {
      { ..c.policy, heartbeat: 1, }
    } else if c.algorithm == Adaptive &&
      (l.quality() < 0.8 || (l.epoch > 0 && self.clock - l.epoch < 32)) {
      { ..c.policy, heartbeat: Int32::min(2, c.policy.heartbeat), }
    } else {
      c.policy
    }
    for m in [l.left, l.right] {
      // The simulated edge observes its own cache age. Count every retry.
      let retry = c.algorithm == Adaptive &&
        self.clock - m.stamp > policy.heartbeat + l.channel.delay
      m.transmit(
        self.clock,
        s.prices[m.source],
        self.clock - l.epoch,
        c.algorithm != Standard && !retry,
        policy,
      )
      if self.relay_budget < 0 {
        self.replicate(k, m)
      }
      if m.deliver(self.clock, c.policy.ttl) {
        self.report(m.source, 0.0 / 0.0)
      }
      if self.clock - m.stamp > c.policy.ttl {
        m.fresh = false
      }
      if m.stamp <= l.epoch ||
        self.clock - m.stamp > c.policy.ttl + c.policy.heartbeat {
        self.blocked += 1
      }
    }
    if l.left.fresh && l.right.fresh {
      let pair = s.pairs[k]
      if self.relaxation == 1.0 {
        pair.update(l.left.cached, l.right.cached)
      } else {
        // Relax against the last committed edge value, never a future sample.
        let a = self.relaxation
        let bias = (1.0 - a) * pair.z
        pair.update(a * l.left.cached + bias, a * l.right.cached + bias)
      }
      l.left.fresh = false
      l.right.fresh = false
    }
  }
  let (r, d) = s.residuals(self.active, old)
  self.primal = r
  self.dual = d
  let mut err = 0.0
  for i, n in s.nodes {
    err += s.x[i] - n.demand
  }
  if self.blocked == 0 &&
    (self.mode == "Global" || s.nodes.length() == 1) &&
    r <= c.tolerance &&
    d <= c.tolerance &&
    err.abs() <= c.tolerance {
    self.good += 1
  } else {
    self.good = 0
  }
}

///|
pub fn Engine::run(
  self : Engine,
  ticks : Int32,
  early~ : Bool = false,
) -> Frame raise Invalid {
  if ticks < 0 {
    raise Input("negative tick count")
  }
  for _ in 0..<ticks {
    self.step()
    if early && self.good >= 3 {
      break
    }
  }
  self.frame()
}
