///|
#derive(ToJson)
pub(all) struct Solution {
  x : Array[Double]
  cost : Double
  price : Double
  kkt : Double
}

///|
/// Largest absolute balance, box or stationarity violation. Prices use
/// L = cost - price * (sum x - demand). Fixed variables have no price test.
/// Invalid shape or non-finite inputs return positive infinity.
pub fn kkt(
  nodes : Array[@mr.Node],
  x : Array[Double],
  price : Double,
) -> Double {
  let inf = 1.0 / 0.0
  if nodes.length() != x.length() || nodes.is_empty() || !price.is_finite() {
    return inf
  }
  let mut worst = 0.0
  let mut demand = 0.0
  let mut total = 0.0
  for i, n in nodes {
    n.validate() catch {
      _ => return inf
    }
    let y = x[i]
    if !y.is_finite() {
      return inf
    }
    demand += n.demand
    total += y
    let g = 2.0 * n.a * y + n.b - price
    if !g.is_finite() || !total.is_finite() {
      return inf
    }
    if n.lo - y > worst {
      worst = n.lo - y
    }
    if y - n.hi > worst {
      worst = y - n.hi
    }
    if y > n.lo && g > worst {
      worst = g
    }
    if y < n.hi && -g > worst {
      worst = -g
    }
  }
  let imbalance = (total - demand).abs()
  if imbalance > worst {
    imbalance
  } else {
    worst
  }
}

///|
/// Independent price bisection for verification only. Keep the closest
/// representable allocation and fail if rounding prevents balance.
pub fn solve(nodes : Array[@mr.Node]) -> Solution raise @mr.Invalid {
  @mr.validate(nodes)
  let mut left = 1.0 / 0.0
  let mut right = -left
  let mut target = 0.0
  for n in nodes {
    let low = n.b + 2.0 * n.a * n.lo
    let high = n.b + 2.0 * n.a * n.hi
    if low < left {
      left = low
    }
    if high > right {
      right = high
    }
    target += n.demand
  }
  let mut price = left
  let mut best = 1.0 / 0.0
  for i = 0; i < 160; i = i + 1 {
    let p = if i == 0 {
      left
    } else if i == 1 {
      right
    } else {
      (left + right) * 0.5
    }
    let mut total = 0.0
    for n in nodes {
      total += dispatch(n, p)
    }
    let gap = (total - target).abs()
    if gap < best {
      best = gap
      price = p
    }
    if gap == 0.0 {
      break
    }
    if i >= 2 {
      if p == left || p == right {
        break
      }
      if total < target {
        left = p
      } else {
        right = p
      }
    }
  }
  if best > 1.0e-10 * (1.0 + target.abs()) {
    raise @mr.Numeric("reference balance exceeds tolerance")
  }
  let x = nodes.map(n => dispatch(n, price))
  let mut cost = 0.0
  for i, n in nodes {
    cost += n.a * x[i] * x[i] + n.b * x[i]
  }
  { x, cost, price, kkt: kkt(nodes, x, price), }
}

///|
fn dispatch(n : @mr.Node, p : Double) -> Double {
  if p <= n.b + 2.0 * n.a * n.lo {
    n.lo
  } else if p >= n.b + 2.0 * n.a * n.hi {
    n.hi
  } else {
    let y = (p - n.b) / (2.0 * n.a)
    if y < n.lo {
      n.lo
    } else if y > n.hi {
      n.hi
    } else {
      y
    }
  }
}
