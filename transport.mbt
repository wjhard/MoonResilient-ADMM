///|
/// threshold is an initial absolute price tolerance, decayed with age.
#derive(ToJson)
pub(all) struct Policy {
  threshold : Double
  heartbeat : Int32
  ttl : Int32
}

///|
pub fn policy() -> Policy {
  { threshold: 0.02, heartbeat: 5, ttl: 12, }
}

///|
#derive(Eq)
priv struct Packet {
  sender : Int32
  seq : Int32
  sent : Int32
  value : Double
}

///|
priv struct Envelope {
  via : Bool
  due : Int32
  original : Packet
  packet : Packet
}

///|
priv struct Mail {
  link : Int32
  source : Int32
  wire : Wire
  queue : Array[Envelope]
  mut last_copy : Int32
  mut validated : Bool
  mut direct_stamp : Int32
  mut direct_price : Double
  mut relayed : Int32
  mut last : Int32
  mut advertised : Double
  mut cached : Double
  mut accepted : Int32
  mut stamp : Int32
  mut fresh : Bool
  mut sent : Int32
  mut received : Int32
  mut lost : Int32
  mut stale : Int32
  mut latency : Int32
}

///|
fn mailbox(source : Int32, seed : Int32, link~ : Int32) -> Mail {
  {
    link,
    source,
    wire: wire(seed),
    queue: [],
    last_copy: -2,
    validated: false,
    direct_stamp: 0,
    direct_price: 0.0,
    relayed: 0,
    last: -1,
    advertised: 0.0,
    cached: 0.0,
    accepted: 0,
    stamp: 0,
    fresh: false,
    sent: 0,
    received: 0,
    lost: 0,
    stale: 0,
    latency: 0,
  }
}

///|
fn Mail::flush(self : Mail, t : Int32) -> Unit {
  self.last_copy = -2
  self.validated = false
  self.direct_stamp = 0
  self.last = -1
  self.stamp = t
  self.fresh = false
  self.stale += self.queue.length()
  self.queue.clear()
}

///|
fn Mail::transmit(
  self : Mail,
  t : Int32,
  value : Double,
  age : Int32,
  et : Bool,
  p : Policy,
) -> Unit {
  let threshold = p.threshold / (1.0 + age.to_double() / 20.0)
  if et &&
    self.last >= 0 &&
    t - self.last < p.heartbeat &&
    (value - self.advertised).abs() <= threshold {
    return
  }
  self.last = t
  self.advertised = value
  self.sent += 1
  if self.wire.drop {
    self.lost += 1
    return
  }
  let packet = { sender: self.source, seq: self.sent, sent: t, value, }
  self.queue.push({
    via: false,
    due: t + self.wire.lag,
    original: packet,
    packet,
  })
}

///|
/// Trusted simulator keeps the original immutable frame. No cryptographic protocol.
fn Mail::deliver(self : Mail, t : Int32, ttl : Int32) -> Bool {
  let mut tampered = false
  self.queue.retain(fn(e) {
    if e.due > t {
      return true
    }
    let m = e.packet
    if m.sender != self.source || m != e.original || !m.value.is_finite() {
      tampered = true
      self.stale += 1
    } else if m.seq <= self.accepted || m.sent > t || t - m.sent > ttl {
      self.stale += 1
    } else {
      self.accepted = m.seq
      self.stamp = m.sent
      self.validated = true
      self.cached = m.value
      self.received += 1
      if e.via {
        self.relayed += 1
      } else {
        self.direct_stamp = m.sent
        self.direct_price = m.value
      }
      self.latency += t - m.sent
      self.fresh = true
    }
    false
  })
  tampered
}
