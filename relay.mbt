///|
/// A copy uses the same sequence and creation tick as the direct packet.
/// Each relay hop uses the directed wire's current outcome, never a future draw.
priv struct Flight {
  owner : (Int32, Int32)?
  target : Mail
  packet : Packet
  route : Array[Mail]
  mut next : Int32
  mut due : Int32
}

///|
/// Shortest active path without the direct edge. A disconnected cut cannot be bridged.
/// The routing search sees membership only, not instantaneous delivery outcomes.
fn Engine::alternate(
  self : Engine,
  avoid : Int32,
  src : Int32,
  dst : Int32,
  exclude? : Array[Mail],
) -> Array[Mail] {
  if self.adjacency.is_empty() {
    self.adjacency = Array::makei(self.online.length(), _ => [])
    for k, l in self.links {
      if self.active[k] {
        self.adjacency[l.edge.a].push((k, l.edge.b, l.left))
        self.adjacency[l.edge.b].push((k, l.edge.a, l.right))
      }
    }
  }
  let queue = [src]
  let parent : Map[Int32, Mail] = Map([])
  let depths = [0]
  let mut head = 0
  while head < queue.length() {
    let u = queue[head]
    let depth = depths[head]
    head += 1
    if depth >= Int32::min(12, self.cfg.policy.ttl) {
      continue
    }
    if exclude is Some(route) && u != src && route.any(m => m.source == u) {
      continue
    }
    for arc in self.adjacency[u] {
      let (k, v, hop) = arc
      if k == avoid || v == src || parent.contains(v) {
        continue
      }
      parent[v] = hop
      if v == dst {
        let path = []
        let mut cur = dst
        while parent.get(cur) is Some(m) {
          path.push(m)
          if path.length() > Int32::min(12, self.cfg.policy.ttl) {
            return []
          }
          cur = m.source
        }
        path.rev_in_place()
        return path
      }
      depths.push(depth + 1)
      queue.push(v)
    }
  }
  []
}

///|
/// For each directed edge there is one deterministic primary route and
/// at most one secondary route excluding that primary. Both expire on cuts.
fn Engine::detour(
  self : Engine,
  k : Int32,
  src : Int32,
  dst : Int32,
  exclude? : Array[Mail],
) -> Array[Mail] {
  let cache = if exclude is None { self.routes } else { self.backups }
  let key = (k, src)
  match cache.get(key) {
    Some(path) => path
    None => {
      let path = self.alternate(k, src, dst, exclude?)
      cache[key] = path
      path
    }
  }
}

///|
/// Only duplicate a real transmission after the destination cache falls behind.
/// The common clock and cache feedback are features of the simulator.
fn Engine::replicate(self : Engine, k : Int32, m : Mail) -> Unit {
  let l = self.links[k]
  let t = self.clock
  let dst = if l.edge.a == m.source { l.edge.b } else { l.edge.a }
  // For explicitly provisioned diversity start before the worst-case lag.
  // This decision uses the cache timestamp and configured lag, never a draw.
  let threshold = if self.multipath && l.channel.delay > 0 {
    self.cfg.policy.heartbeat + l.channel.delay / 2
  } else {
    self.cfg.policy.heartbeat + l.channel.delay
  }
  if !self.relay ||
    self.cfg.algorithm != Adaptive ||
    (!self.multipath && l.channel.good_bad <= 0.0) ||
    m.last != t ||
    t - m.stamp <= threshold ||
    t - m.last_copy < 2 {
    return
  }
  let route = self.detour(k, m.source, dst)
  if route.is_empty() {
    self.unroutable += 1
    return
  }
  m.last_copy = t
  let packet : Packet = {
    sender: m.source,
    seq: m.sent,
    sent: t,
    value: m.advertised,
  }
  self.flights.push({
    owner: None,
    target: m,
    packet,
    route,
    next: 0,
    due: t + 1,
  })
  if self.multipath && l.channel.delay > 0 {
    let backup = self.detour(k, m.source, dst, exclude=route)
    if !backup.is_empty() {
      self.flights.push({
        owner: None,
        target: m,
        packet,
        route: backup,
        next: 0,
        due: t + 1,
      })
    }
  }
}

///|
/// At most one attempt per flight per tick, including hop retries. A new direct
/// delivery supersedes an older flight. The receiver still validates the packet.
fn Engine::forward(self : Engine) -> Unit {
  let t = self.clock
  let mut remaining = self.relay_budget
  self.flights.retain(fn(f) {
    let packet = f.packet
    if t - packet.sent > Int32::min(12, self.cfg.policy.ttl) {
      self.expired_copies += 1
      return false
    }
    if f.target.accepted >= packet.seq {
      self.superseded += 1
      return false
    }
    // Coalesce at the first unsent hop only. A packet already on the wire
    // must still be allowed to arrive before its newer replacement.
    if f.next == 1 &&
      f.next < f.route.length() &&
      f.owner is Some(id) &&
      self.launched.get(id).unwrap_or(0) > packet.sent {
      self.pruned += 1
      self.superseded += 1
      return false
    }
    if t < f.due {
      return true
    }
    if f.next < f.route.length() {
      if remaining == 0 {
        self.postponed += 1
        return true
      }
      if remaining > 0 {
        remaining -= 1
      }
      let wire = f.route[f.next].wire
      self.hops += 1
      if wire.drop {
        self.hop_loss += 1
        return true
      }
      f.next += 1
      f.due = t + wire.lag
      if f.next < f.route.length() {
        f.due += 1
        return true
      }
      if t < f.due {
        return true
      }
    }
    f.target.queue.push({ via: true, due: t, original: packet, packet, })
    false
  })
}

///|
/// Positive persistence is needed for a past failure to predict another.
/// Read the configured final link, not the hidden Markov state or current draw.
fn Engine::persistent_leg(self : Engine, leg : Mail) -> Bool {
  let c = self.links[leg.link].channel
  c.good_bad > 0.0 &&
  c.bad_good > 0.0 &&
  c.good_bad + c.bad_good < 1.0 &&
  c.burst > c.loss
}

///|
/// B has a validated quote from A for D. When B -> D stalls, use B -> C -> D.
/// Look only at previous probe samples. No read of current loss or delay.
fn Engine::offer_side(
  self : Engine,
  k : Int32,
  m : Mail,
  branch : Int32,
  via : Array[Mail],
  dst : Int32,
) -> Unit {
  let age = self.clock - m.stamp
  if via.length() != 2 || age < 7 || !self.persistent_leg(via[1]) {
    return
  }
  let probes = via[1].wire.history
  let missed = probes[(self.clock - 1) % probes.length()] == 0
  let prior = probes[(self.clock - 2) % probes.length()] == 0
  if !missed || (age == 7 && !prior) {
    return
  }
  let key = (k * 2 + branch, m.source)
  let path = match self.side_routes.get(key) {
    Some(saved) => saved
    None => {
      let temp : Array[Mail] = []
      for v in self.adjacency[via[1].source] {
        let (_, c, bc) = v
        if c == m.source || c == dst {
          continue
        }
        for w in self.adjacency[c] {
          let (_, d, cd) = w
          if d == dst {
            temp.push(via[0])
            temp.push(bc)
            temp.push(cd)
            break
          }
        }
        if temp.length() > 0 {
          break
        }
      }
      self.side_routes[key] = temp
      temp
    }
  }
  let before = self.reused
  self.offer_cached(k, m, branch + 2, path)
  if self.reused > before {
    self.bypasses += 1
  }
}

///|
/// Each active source transmits the same price to every neighbor on every
/// tick in this mode. Reuse a validated price from a previous tick.
/// The prefix has already been charged. Cascading may reuse a relayed price,
/// but must never refresh its origin tick or use a reset stamp.
fn Engine::offer_cached(
  self : Engine,
  k : Int32,
  m : Mail,
  branch : Int32,
  route : Array[Mail],
) -> Unit {
  if route.length() < 2 {
    return
  }
  let first = route[0]
  if !first.validated {
    return
  }
  let stamp = if self.cascade { first.stamp } else { first.direct_stamp }
  let age = self.clock - stamp
  let key = (k * 4 + branch, m.source)
  if stamp <= m.stamp ||
    stamp <= self.links[k].epoch ||
    age < 1 ||
    age + route.length() - 2 > Int32::min(self.cfg.policy.ttl, 12) ||
    self.launched.get(key).unwrap_or(0) >= stamp {
    return
  }
  let seq = m.sent - (age - 1)
  if seq <= m.accepted {
    return
  }
  self.launched[key] = stamp
  self.reused += 1
  let packet : Packet = {
    sender: m.source,
    seq,
    sent: stamp,
    value: if self.cascade {
      first.cached
    } else {
      first.direct_price
    },
  }
  self.flights.push({
    owner: if self.reroute && (branch >= 2 || self.persistent_leg(route[1])) {
      Some(key)
    } else {
      None
    },
    target: m,
    packet,
    route,
    next: 1,
    due: self.clock,
  })
}

///|
fn Engine::refresh(self : Engine) -> Unit {
  if !self.relay || self.relay_budget <= 0 {
    return
  }
  let n = self.links.length()
  for i in 0..<n {
    let k = (i + self.clock) % n
    let l = self.links[k]
    if !self.active[k] || l.epoch >= self.clock - 1 {
      continue
    }
    for m in [l.left, l.right] {
      let age = self.clock - m.stamp
      let trigger = if self.relay_after is Some(after) {
        after
      } else if self.cascade && l.channel.delay > 0 && l.channel.good_bad > 0.0 {
        6
      } else if l.channel.delay == 0 ||
        self.links.length() >= 3 * self.online.length() {
        7
      } else {
        5
      }
      if age < Int32::min(trigger, self.cfg.policy.ttl) {
        continue
      }
      let dst = if m.source == l.edge.a { l.edge.b } else { l.edge.a }
      let key = (k, m.source)
      let route = self.detour(k, m.source, dst)
      if route.is_empty() {
        self.unroutable += 1
        continue
      }
      self.offer_cached(k, m, 0, route)
      if self.multipath {
        let backup = self.detour(k, m.source, dst, exclude=route)
        self.offer_cached(k, m, 1, backup)
        if self.reroute {
          self.offer_side(k, m, 0, route, dst)
          self.offer_side(k, m, 1, backup, dst)
        }
        if self.reserve && age >= 9 && !backup.is_empty() {
          let paths = match self.extra.get(key) {
            Some(paths) => paths
            None => {
              let used = route + backup
              let third = self.alternate(k, m.source, dst, exclude=used)
              let paths = if third.is_empty() {
                []
              } else {
                [third, self.alternate(k, m.source, dst, exclude=used + third)]
              }
              self.extra[key] = paths
              paths
            }
          }
          for j, path in paths {
            self.offer_cached(k, m, 2 + j, path)
          }
        }
      }
    }
  }
}
