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
/// Positive means shortage, negative means unavoidable surplus.
pub fn deficit(nodes : Array[Node]) -> Double raise Invalid {
  if nodes.is_empty() {
    raise Input("empty problem")
  }
  let mut d = 0.0
  let mut lo = 0.0
  let mut hi = 0.0
  for n in nodes {
    n.validate()
    d += n.demand
    lo += n.lo
    hi += n.hi
  }
  if d > hi {
    d - hi
  } else if d < lo {
    d - lo
  } else {
    0.0
  }
}

///|
pub fn validate(nodes : Array[Node]) -> Unit raise Invalid {
  let d = deficit(nodes)
  if d != 0.0 {
    raise Infeasible(d)
  }
}
