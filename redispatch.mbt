///|
/// Start a new allocation at the same tick, keeping node identities and links.
/// Validate the complete replacement before mutating state. Invalidate old
/// messages and project the last allocation into the new box. The next step
/// recomputes residuals. Connectivity, trust and cumulative counters survive.
pub fn Engine::redispatch(
  self : Engine,
  nodes : Array[Node],
) -> Unit raise Invalid {
  let s = self.core
  guard nodes.length() == s.nodes.length() else {
    raise Input("redispatch requires one entry for each existing node")
  }
  validate(nodes)
  for i, n in nodes {
    s.nodes[i] = n
    s.x[i] = n.project(s.x[i])
    s.prices[i] = s.initial
  }
  self.canceled += self.flights.length()
  self.flights.clear()
  self.launched.clear()
  for k, _ in self.links {
    self.reset_edge(k)
  }
  self.primal = 0.0
  self.dual = 0.0
  self.blocked = 0
  self.good = 0
  self.resyncs += 1
  self.record("redispatch nodes=\{nodes.length()}")
}
