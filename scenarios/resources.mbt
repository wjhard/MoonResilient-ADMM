///|
/// Synthetic resource budgets on rings. The cost is a quadratic penalty for
/// departing from a preferred allocation, up to an irrelevant constant.
fn preference(
  weight : Double,
  preferred : Double,
  lo : Double,
  hi : Double,
  share : Double,
) -> @mr.Node {
  { a: weight, b: -2.0 * weight * preferred, lo, hi, demand: share, }
}

///|
/// Charging stalls with nonzero minimum power and different departure priorities.
pub fn charging(n : Int32) -> Scene raise @mr.Invalid {
  if n < 4 {
    raise @mr.Input("charging needs at least four stalls")
  }
  let nodes = Array::makei(n, fn(i) {
    let urgent = i % 3 == 0
    preference(
      if urgent {
        0.55
      } else {
        0.18
      },
      if urgent {
        7.0
      } else {
        5.0
      },
      1.5,
      7.0,
      4.0,
    )
  })
  { nodes, edges: @mr.ring(n), unit: "kW", }
}

///|
/// Hourly, unit efficiency. Positive power discharges. Each battery stores
/// 0..20 kWh, with a bidirectional converter rated at 6 kW.
pub fn storage(
  energy : Array[Double],
  total : Double,
) -> Scene raise @mr.Invalid {
  let n = energy.length()
  if n < 4 || energy.any(x => !x.is_finite() || x < 0.0 || x > 20.0) {
    raise @mr.Input("expected at least four batteries and 0..20 kWh each")
  }
  let nodes = energy.map(x => {
    preference(
      0.3,
      (x - 10.0) * 0.2,
      Double::max(-6.0, x - 20.0),
      Double::min(6.0, x),
      total / n.to_double(),
    )
  })
  @mr.validate(nodes)
  { nodes, edges: @mr.ring(n), unit: "kW", }
}

///|
pub fn campus(n : Int32) -> Scene raise @mr.Invalid {
  if n < 4 {
    raise @mr.Input("campus needs at least four buildings")
  }
  let nodes = Array::makei(n, fn(i) {
    let critical = i % 3 == 0
    preference(
      if critical {
        0.6
      } else {
        0.15
      },
      if critical {
        24.0
      } else {
        14.0
      },
      if critical {
        16.0
      } else {
        5.0
      },
      25.0,
      13.0,
    )
  })
  { nodes, edges: @mr.ring(n), unit: "kW", }
}

///|
/// Fractional quotas. Resources can shift across rack boundaries.
pub fn cloud(n : Int32) -> Scene raise @mr.Invalid {
  if n < 4 {
    raise @mr.Input("cloud needs at least four tenants")
  }
  let nodes = Array::makei(n, fn(i) {
    let quota = if i % 2 == 0 { 8.0 } else { 18.0 }
    preference(0.2 + 0.1 * (i % 3).to_double(), quota, 2.0, quota, 10.0)
  })
  { nodes, edges: @mr.ring(n), unit: "vCPU", }
}

///|
/// Shared downlink with telemetry reservations and image traffic.
pub fn aerial(n : Int32) -> Scene raise @mr.Invalid {
  if n < 4 {
    raise @mr.Input("aerial needs at least four radios")
  }
  let nodes = Array::makei(n, fn(i) {
    if i % 3 == 0 {
      preference(0.32, 8.0, 2.0, 9.0, 4.0)
    } else {
      preference(0.20, 3.0, 1.0, 5.0, 4.0)
    }
  })
  { nodes, edges: @mr.ring(n), unit: "Mbps", }
}

///|
/// Recommended starting configuration for the bundled synthetic examples.
pub fn Scene::recommended(
  self : Scene,
  id : Int32,
  config : @mr.Config,
  legacy~ : Bool = false,
) -> @mr.Config raise @mr.Invalid {
  let n = self.nodes.length()
  if id == 2 {
    if !legacy && n >= 10 {
      let hb = if n >= 45 { 1 } else { Int32::min(2, config.policy.heartbeat) }
      return {
        ..config,
        rho: 0.55 * n.to_double(),
        policy: { ..config.policy, heartbeat: hb, },
      }
    }
    return { ..config, rho: 5.0, }
  }
  if id == 1 || id == 8 {
    return config
  }
  if !legacy && (id == 0 || id == 5) && n >= 7 {
    let base = if id == 0 { config } else { { ..config, rho: 0.25, } }
    let tuned = base.tune_topology(n, self.edges)
    let limit = if id == 5 && n >= 80 { 1 } else { 2 }
    return {
      ..tuned,
      policy: {
        ..tuned.policy,
        heartbeat: Int32::min(limit, tuned.policy.heartbeat),
      },
    }
  }
  if self.nodes.length() >= 10 {
    let base = if id == 0 { config } else { { ..config, rho: 0.25, } }
    base.tune_topology(self.nodes.length(), self.edges)
  } else {
    config
  }
}
