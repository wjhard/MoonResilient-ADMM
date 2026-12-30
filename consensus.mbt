///|
/// Each undirected edge stores the two scaled duals as +u and -u.
priv struct Pair {
  edge : Edge
  mut z : Double
  mut u : Double
}

///|
fn Pair::update(self : Pair, left : Double, right : Double) -> Unit {
  let (z, u) = pair_step(self.u, left, right)
  self.z = z
  self.u = u
}

///|
priv struct Solver {
  nodes : Array[Node]
  prices : Array[Double]
  x : Array[Double]
  rho : Double
  pairs : Array[Pair]
  initial : Double
}

///|
fn solver(
  nodes : Array[Node],
  edges : Array[Edge],
  rho : Double,
  initial : Double,
) -> Solver raise Invalid {
  validate(nodes)
  ignore(components(nodes.length(), edges))
  if !rho.is_finite() ||
    rho < 1.0e-10 ||
    rho > 1.0e10 ||
    !initial.is_finite() ||
    initial.abs() > 1.0e20 {
    raise Input("penalty or initial price")
  }
  {
    nodes: nodes.copy(),
    prices: Array::make(nodes.length(), initial),
    x: nodes.map(n => n.supply(initial)),
    rho,
    pairs: edges.map(edge => Pair::{ edge, z: initial, u: 0.0, }),
    initial,
  }
}

///|
/// Solve f_i*'(lambda) - demand_i + rho * sum(lambda - z + u) = 0 by active set.
fn Solver::solve_local(
  self : Solver,
  active : Array[Bool],
) -> Unit raise Invalid {
  let degree = Array::make(self.nodes.length(), 0)
  let s = Array::make(self.nodes.length(), 0.0)
  for k, p in self.pairs {
    if active[k] {
      let e = p.edge
      degree[e.a] += 1
      degree[e.b] += 1
      s[e.a] += p.z - p.u
      s[e.b] += p.z + p.u
    }
  }
  for i, n in self.nodes {
    if degree[i] == 0 {
      self.x[i] = n.project(n.demand)
      self.prices[i] = 2.0 * n.a * self.x[i] + n.b
    } else {
      let price = n.local_price(self.rho, degree[i], s[i])
      self.prices[i] = price
      self.x[i] = n.supply(price)
    }
  }
}

///|
/// Live primal disagreement and norm of rho*A^T B delta-z.
fn Solver::residuals(
  self : Solver,
  active : Array[Bool],
  old : Array[Double],
) -> (Double, Double) {
  let dz = Array::make(self.nodes.length(), 0.0)
  let mut r = 0.0
  for k, p in self.pairs {
    if active[k] {
      for i in [p.edge.a, p.edge.b] {
        let d = self.prices[i] - p.z
        r += d * d
        dz[i] += p.z - old[k]
      }
    }
  }
  (r.sqrt(), self.rho * norm(dz))
}

///|
/// Local update for a transport adapter. Sum contains z - u over incident
/// active edges, with the dual sign taken from this node's perspective.
pub fn Node::local_price(
  n : Node,
  rho : Double,
  degree : Int32,
  sum : Double,
) -> Double raise Invalid {
  n.validate()
  if degree <= 0 ||
    !rho.is_finite() ||
    rho < 1.0e-10 ||
    rho > 1.0e10 ||
    !sum.is_finite() {
    raise Input("invalid edge aggregate")
  }
  let w = rho * degree.to_double()
  let v = n.demand + rho * sum
  let free = (v + n.b / (2.0 * n.a)) / (w + 1.0 / (2.0 * n.a))
  let raw = (free - n.b) / (2.0 * n.a)
  let price = if raw < n.lo || raw > n.hi {
    (v - n.project(raw)) / w
  } else {
    free
  }
  if !price.is_finite() || price.abs() > 1.0e50 {
    raise Numeric("price diverged")
  }
  price
}

///|
/// Commit a fresh pair from the local endpoint's perspective.
pub fn pair_step(u : Double, own : Double, remote : Double) -> (Double, Double) {
  ((own + remote) * 0.5, u + (own - remote) * 0.5)
}
