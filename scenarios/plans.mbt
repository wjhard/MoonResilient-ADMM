///|
/// Explicit experiments for the built-in plant. Each profile declares its physical graph and send policy.
#derive(Eq, Debug)
pub(all) enum Profile {
  Legacy
  Balanced
  Intensive
  Shortcuts
  Diverse
  Budgeted
  Triangles
  Reserve
  Cascade
  Economy
  Reroute
}

///|
pub(all) struct Plan {
  scene : Scene
  config : @mr.Config
  relaxation : Double
  reroute : Bool
  cascade : Bool
  reserve : Bool
  multipath : Bool
  relay_budget : Int32?
  relay_after : Int32?
}

///|
/// These are experimental starting settings for the built-in synthetic scenes.
/// Neither the optimizer nor this planner has access to the verification package.
pub fn Scene::plan(
  self : Scene,
  id : Int32,
  config : @mr.Config,
  profile : Profile,
) -> Plan raise @mr.Invalid {
  let n = self.nodes.length()
  let tuned = self.recommended(id, config, legacy=profile == Legacy)
  if profile == Legacy || profile == Balanced {
    return {
      scene: self,
      config: tuned,
      relaxation: 1.0,
      reroute: false,
      cascade: false,
      reserve: false,
      multipath: false,
      relay_after: None,
      relay_budget: None,
    }
  }
  if id != 0 || n < 20 || self.edges != @mr.ring(n) {
    raise @mr.Input(
      "experimental profiles require a plant ring of at least 20 nodes",
    )
  }
  let policy = { ..config.policy, heartbeat: 1, }
  if profile != Intensive {
    let edges = self.edges.copy()
    let stride = n.to_double().sqrt().to_int()
    for i in 0..<n {
      edges.push({ a: i, b: (i + stride) % n, })
    }
    let dense = profile == Triangles ||
      profile == Reserve ||
      profile == Cascade ||
      profile == Reroute
    if dense {
      // Each ring edge and shortcut now has two-hop alternatives.
      for i in 0..<n {
        edges.push({ a: i, b: (i + stride + 1) % n, })
      }
    }
    let low_budget = profile == Economy
    let bounded = low_budget || profile == Budgeted || dense
    let gain = if dense { 0.13 } else { 0.24 }
    let floor = if dense { 2.0 } else { 3.0 }
    let rho = if bounded {
      Double::max(floor, gain * n.to_double().sqrt())
    } else {
      3.0
    }
    let cap = if bounded && config.algorithm == @mr.Adaptive {
      Some(if low_budget { n / 2 } else if dense { n } else { 2 * n })
    } else {
      None
    }
    return {
      relay_after: if low_budget && cap is Some(_) {
        Some(Int32::min(8, policy.ttl))
      } else {
        None
      },
      reroute: profile == Reroute && config.algorithm == @mr.Adaptive,
      cascade: (low_budget || profile == Cascade || profile == Reroute) &&
      config.algorithm == @mr.Adaptive,
      reserve: profile == Reserve && config.algorithm == @mr.Adaptive,
      multipath: profile != Shortcuts,
      relay_budget: cap,
      scene: { ..self, edges, },
      config: { ..config, policy, rho, },
      relaxation: 1.0,
    }
  }
  let delay = config.channel.delay > 0
  let gain = if delay { 0.30 } else { 0.45 }
  let alpha = if delay { 1.3 } else { 1.6 }
  {
    scene: self,
    reroute: false,
    cascade: false,
    reserve: false,
    multipath: false,
    relay_after: None,
    relay_budget: None,
    config: { ..config, policy, rho: gain * n.to_double(), },
    relaxation: if config.algorithm == @mr.Adaptive {
      alpha
    } else {
      1.0
    },
  }
}

///|
/// Bind the exact graph, controller and forwarding policy together.
pub fn Plan::start(
  self : Plan,
  relay~ : Bool = true,
  rejoin? : Bool,
) -> @mr.Engine raise @mr.Invalid {
  @mr.create(
    self.scene.nodes,
    self.scene.edges,
    config=self.config,
    relaxation=self.relaxation,
    cascade=self.cascade,
    reroute=self.reroute,
    reserve=self.reserve,
    multipath=self.multipath,
    relay_budget?=self.relay_budget,
    relay_after?=self.relay_after,
    relay~,
    rejoin=rejoin.unwrap_or(relay),
  )
}
