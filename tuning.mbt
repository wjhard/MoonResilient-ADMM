///|
/// Choose conservative defaults for long paths and cycles. An explicit
/// configuration passed to create is always used as supplied.
pub fn Config::for_network(
  self : Config,
  count : Int32,
  edges : Array[Edge],
) -> Config raise Invalid {
  if count < 10 {
    return self
  }
  self.tune_topology(count, edges)
}

///|
/// Actual settings, including the automatically selected initial penalty.
pub fn Engine::settings(self : Engine) -> Config {
  self.cfg
}

///|
/// Opt-in starting penalty for homogeneous sparse paths and rings.
/// The caller supplies the model scale via rho. Other topologies are unchanged.
/// This is a heuristic, not a convergence certificate.
pub fn Config::tune_topology(
  self : Config,
  count : Int32,
  edges : Array[Edge],
) -> Config raise Invalid {
  let labels = components(count, edges)
  if count < 4 || !labels.all(id => id == 0) {
    return self
  }
  let degrees = Array::make(count, 0)
  for edge in edges {
    degrees[edge.a] += 1
    degrees[edge.b] += 1
  }
  if degrees.any(d => d > 2) {
    return self
  }
  // A path has roughly twice the longest shortest path of the matching ring.
  let span = if edges.length() == count { count / 2 } else { count - 1 }
  let gain = Int32::min(100, span).to_double() * 1.4
  // On long paths the slowest mode still exceeds the dual tolerance
  // with two-tick updates. Prefer the full rate there.
  let policy = if span >= 80 {
    { ..self.policy, heartbeat: 1, }
  } else if span >= 20 {
    { ..self.policy, heartbeat: Int32::min(2, self.policy.heartbeat), }
  } else {
    self.policy
  }
  { ..self, rho: self.rho * gain, policy, }
}
