///|
/// Per-direction Markov parameters and a uniform integer delay in [0, delay].
#derive(ToJson)
pub(all) struct Channel {
  good_bad : Double
  bad_good : Double
  loss : Double
  burst : Double
  delay : Int32
}

///|
pub fn clean() -> Channel {
  { good_bad: 0.0, bad_good: 1.0, loss: 0.0, burst: 1.0, delay: 0, }
}

///|
pub fn Channel::validate(self : Channel) -> Unit raise Invalid {
  for p in [self.good_bad, self.bad_good, self.loss, self.burst] {
    if !p.is_finite() || p < 0.0 || p > 1.0 {
      raise Input("channel probability")
    }
  }
  if self.delay < 0 || self.delay > 10000 {
    raise Input("delay out of range")
  }
}

///|
priv struct Wire {
  mut rng : UInt32
  mut bad : Bool
  mut drop : Bool
  mut lag : Int32
  history : Array[Int32]
  mut quality : Double
}

///|
fn wire(seed : Int32) -> Wire {
  {
    rng: seed.reinterpret_as_uint(),
    bad: false,
    drop: false,
    lag: 0,
    history: Array::make(24, 1),
    quality: 1.0,
  }
}

///|
/// Advance each direction three times per clock tick, even during silence or outages.
fn Wire::draw(self : Wire) -> Double {
  self.rng = self.rng + 0x9e3779b9U
  let x = self.rng
  let y = (x ^ (x >> 16)) * 0x85ebca6bU
  let z = (y ^ (y >> 13)) * 0xc2b2ae35U
  (z ^ (z >> 16)).to_double() / 4294967296.0
}

///|
fn Wire::advance(self : Wire, c : Channel, t : Int32, up : Bool) -> Unit {
  let u = self.draw()
  self.bad = if self.bad { u >= c.bad_good } else { u < c.good_bad }
  self.drop = self.draw() < (if self.bad { c.burst } else { c.loss }) || !up
  self.lag = (self.draw() * (c.delay + 1).to_double()).to_int()
  let v = if self.drop { 0 } else { 1 }
  let k = t % self.history.length()
  self.quality = Double::min(
    1.0,
    Double::max(0.0, self.quality + (v - self.history[k]).to_double() / 24.0),
  )
  self.history[k] = v
}
