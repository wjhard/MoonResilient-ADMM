///|
/// Explicit experiments for the built-in plant. Shortcuts and Diverse add the same physical links.
#derive(Eq, Debug)
pub(all) enum Profile {
  Legacy
  Balanced
  Intensive
  Shortcuts
  Diverse
}

///|
pub(all) struct Plan {
  scene : Scene
  config : @mr.Config
  relaxation : Double
  multipath : Bool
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
    return { scene: self, config: tuned, relaxation: 1.0, multipath: false, }
  }
  if id != 0 || n < 20 || self.edges != @mr.ring(n) {
    raise @mr.Input(
      "experimental profiles require a plant ring of at least 20 nodes",
    )
  }
  let policy = { ..config.policy, heartbeat: 1, }
  if profile == Shortcuts || profile == Diverse {
    let edges = self.edges.copy()
    let stride = n.to_double().sqrt().to_int()
    for i in 0..<n {
      edges.push({ a: i, b: (i + stride) % n, })
    }
    return {
      multipath: profile == Diverse,
      scene: { ..self, edges, },
      config: { ..config, policy, rho: 3.0, },
      relaxation: 1.0,
    }
  }
  let delay = config.channel.delay > 0
  let gain = if delay { 0.30 } else { 0.45 }
  let alpha = if delay { 1.3 } else { 1.6 }
  {
    scene: self,
    multipath: false,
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
    multipath=self.multipath,
    relay~,
    rejoin=rejoin.unwrap_or(relay),
  )
}
