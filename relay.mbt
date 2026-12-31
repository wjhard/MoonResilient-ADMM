///|
/// A copy uses the same sequence and creation tick as the direct packet.
/// Each relay hop uses the directed wire's current outcome, never a future draw.
priv struct Flight {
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
  let n = self.online.length()
  let adj : Array[Array[(Int32, Mail)]] = Array::makei(n, _ => [])
  for k, l in self.links {
    if k != avoid && self.active[k] {
      adj[l.edge.a].push((l.edge.b, l.left))
      adj[l.edge.b].push((l.edge.a, l.right))
    }
  }
  // Block internal vertices of the first detour. Its first source is shared.
  if exclude is Some(route) {
    for m in route {
      if m.source != src {
        adj[m.source].clear()
      }
    }
  }
  let queue = [src]
  let parent : Array[Mail?] = Array::make(n, None)
  let mut head = 0
  while head < queue.length() {
    let u = queue[head]
    head += 1
    for arc in adj[u] {
      let (v, hop) = arc
      if v == src || parent[v] is Some(_) {
        continue
      }
      parent[v] = Some(hop)
      if v == dst {
        let path = []
        let mut cur = dst
        while parent[cur] is Some(m) {
          path.push(m)
          if path.length() > Int32::min(12, self.cfg.policy.ttl) {
            return []
          }
          cur = m.source
        }
        path.rev_in_place()
        return path
      }
      queue.push(v)
    }
  }
  []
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
  let key = (k, m.source)
  let route = match self.routes.get(key) {
    Some(existing) => existing
    None => {
      let path = self.alternate(k, m.source, dst)
      self.routes[key] = path
      path
    }
  }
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
  self.flights.push({ target: m, packet, route, next: 0, due: t + 1, })
  if self.multipath && l.channel.delay > 0 {
    let backup = match self.backups.get(key) {
      Some(path) => path
      None => {
        let path = self.alternate(k, m.source, dst, exclude=route)
        self.backups[key] = path
        path
      }
    }
    if !backup.is_empty() {
      self.flights.push({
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
    if t < f.due {
      return true
    }
    if f.next < f.route.length() {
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
