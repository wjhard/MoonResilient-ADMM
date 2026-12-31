///|
/// One strictly convex local objective a*x*x + b*x and a signed demand share.
#derive(ToJson)
pub(all) struct Node {
  a : Double
  b : Double
  lo : Double
  hi : Double
  demand : Double
}

///|
#derive(Debug)
pub(all) suberror Invalid {
  Input(String)
  Numeric(String)
  Infeasible(Double)
}

///|
pub fn Node::validate(self : Node) -> Unit raise Invalid {
  for v in [self.a, self.b, self.lo, self.hi, self.demand] {
    if !v.is_finite() || v.abs() > 1.0e10 {
      raise Input("non-finite or excessive coefficient")
    }
  }
  if self.a < 1.0e-10 || self.lo > self.hi {
    raise Input("curvature or bounds")
  }
}

///|
pub fn Node::cost(self : Node, x : Double) -> Double {
  (self.a * x + self.b) * x
}

///|
pub fn Node::project(self : Node, x : Double) -> Double {
  if x < self.lo {
    self.lo
  } else if x > self.hi {
    self.hi
  } else {
    x
  }
}

///|
pub fn Node::supply(self : Node, price : Double) -> Double {
  self.project((price - self.b) / (2.0 * self.a))
}

///|
pub fn norm(xs : Array[Double]) -> Double {
  xs.fold(init=0.0, fn(s, x) { s + x * x }).sqrt()
}

///|
pub fn distance(x : Array[Double], y : Array[Double]) -> Double raise Invalid {
  if x.length() != y.length() {
    raise Input("size mismatch")
  }
  let value = norm(Array::makei(x.length(), i => x[i] - y[i]))
  if !value.is_finite() {
    raise Numeric("distance overflow")
  }
  value
}

///|
// Compensated sums preserve small signed shares when large ones cancel.
priv struct Total {
  mut sum : Double
  mut correction : Double
}

///|
fn total() -> Total {
  { sum: 0.0, correction: 0.0, }
}

///|
fn Total::add(self : Total, x : Double) -> Unit {
  let next = self.sum + x
  self.correction += if self.sum.abs() >= x.abs() {
    self.sum - next + x
  } else {
    x - next + self.sum
  }
  self.sum = next
}

///|
fn Total::value(self : Total) -> Double {
  self.sum + self.correction
}

///|
priv struct Capacity {
  demand : Total
  low : Total
  high : Total
}

///|
fn capacity() -> Capacity {
  { demand: total(), low: total(), high: total(), }
}

///|
fn Capacity::add(self : Capacity, n : Node) -> Unit {
  self.demand.add(n.demand)
  self.low.add(n.lo)
  self.high.add(n.hi)
}

///|
/// Only allow last-bit roundoff at the relevant boundary. No unit-sized
/// absolute floor and no use of the optimizer's stopping tolerance.
fn Capacity::gap(self : Capacity) -> Double {
  let d = self.demand.value()
  let bound = if d > self.high.value() {
    self.high.value()
  } else if d < self.low.value() {
    self.low.value()
  } else {
    return 0.0
  }
  let err = d - bound
  let roundoff = 4.440892098500626e-16 * Double::max(d.abs(), bound.abs())
  if err.abs() <= roundoff {
    0.0
  } else {
    err
  }
}

///|
/// Positive means shortage, negative means unavoidable surplus.
pub fn deficit(nodes : Array[Node]) -> Double raise Invalid {
  if nodes.is_empty() {
    raise Input("empty problem")
  }
  let bounds = capacity()
  for n in nodes {
    n.validate()
    bounds.add(n)
  }
  bounds.gap()
}

///|
pub fn validate(nodes : Array[Node]) -> Unit raise Invalid {
  let d = deficit(nodes)
  if d != 0.0 {
    raise Infeasible(d)
  }
}
