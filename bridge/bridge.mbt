///|
pub struct Session {
  priv scene : @sc.Scene
  priv viewer : @mr.Engine
  priv baseline : @mr.Engine
  priv reference : Double
  priv price : Double
  priv config : @mr.Config
  priv channel : @mr.Channel
  priv reference_x : Array[Double]
  priv relaxation : Double
  priv stack : Bool
}

///|
let sessions : Array[Session] = []

///|
fn Session::snapshot(self : Session) -> String {
  let f = self.viewer.frame()
  guard @json.to_json(f) is Object(obj) else {
    abort("frame must be an object")
  }
  obj["standard"] = @json.to_json(self.baseline.frame())
  obj["kkt"] = Json::number(
    @verify.kkt(self.scene.nodes, f.nodes.map(n => n.x), self.price),
  )
  let mut node_error = 0.0
  for n in f.nodes {
    node_error = Double::max(node_error, (n.x - self.reference_x[n.id]).abs())
  }
  obj["max_node_error"] = Json::number(node_error)
  obj["relaxation"] = Json::number(self.relaxation)
  obj["rho"] = Json::number(self.config.rho)
  obj["heartbeat"] = @json.to_json(self.config.policy.heartbeat)
  obj["gap"] = Json::number((f.cost - self.reference).abs())
  Json::object(obj).stringify()
}

///|
#export_name("reset")
pub fn reset(
  scene : Int32,
  n : Int32,
  seed : Int32,
  loss : Double,
  delay : Int32,
  threshold : Double,
  heartbeat : Int32,
  algorithm : Int32,
) -> String {
  setup(scene, n, seed, loss, delay, threshold, heartbeat, algorithm, false, "")
}

///|
#derive(FromJson)
priv struct InputNode {
  a : Double
  b : Double
  lo : Double
  hi : Double
  demand : Double
}

///|
#derive(FromJson)
priv struct InputEdge {
  a : Int32
  b : Int32
}

///|
#derive(FromJson)
priv struct InputScene {
  nodes : Array[InputNode]
  edges : Array[InputEdge]
}

///|
fn custom_scene(raw : String) -> @sc.Scene raise {
  let input : InputScene = @json.from_json(@json.parse(raw))
  let nodes : Array[@mr.Node] = input.nodes.map(n => {
    a: n.a,
    b: n.b,
    lo: n.lo,
    hi: n.hi,
    demand: n.demand,
  })
  let edges : Array[@mr.Edge] = input.edges.map(e => { a: e.a, b: e.b, })
  @mr.validate(nodes)
  ignore(@mr.components(nodes.length(), edges))
  { nodes, edges, unit: "unit", }
}

///|
#export_name("setup")
pub fn setup(
  scene : Int32,
  n : Int32,
  seed : Int32,
  loss : Double,
  delay : Int32,
  threshold : Double,
  heartbeat : Int32,
  algorithm : Int32,
  burst : Bool,
  raw : String,
) -> String {
  session(
    scene, n, seed, loss, delay, threshold, heartbeat, algorithm, burst, raw, false,
  )
}

///|
#export_name("session")
pub fn session(
  scene : Int32,
  n : Int32,
  seed : Int32,
  loss : Double,
  delay : Int32,
  threshold : Double,
  heartbeat : Int32,
  algorithm : Int32,
  burst : Bool,
  raw : String,
  relay : Bool,
) -> String {
  let handle = open_run(
    scene, n, seed, loss, delay, threshold, heartbeat, algorithm, burst, raw, relay,
    relay, 0, false,
  )
  guard handle is Some(s) else { return "invalid" }
  sessions.clear()
  sessions.push(s)
  s.snapshot()
}

///|
#export_name("openRun")
pub fn open_run(
  scene : Int32,
  n : Int32,
  seed : Int32,
  loss : Double,
  delay : Int32,
  threshold : Double,
  heartbeat : Int32,
  algorithm : Int32,
  burst : Bool,
  raw : String,
  relay : Bool,
  rejoin : Bool,
  profile : Int32,
  stack : Bool,
) -> Session? {
  let s = try {
    if scene == 8 {
      custom_scene(raw)
    } else {
      @sc.scene(scene, n)
    }
  } catch {
    _ => return None
  }
  if s.nodes.length() != n {
    return None
  }
  let mode : @mr.Algorithm = match algorithm {
    0 => Standard
    1 => Event
    _ => Adaptive
  }
  let channel : @mr.Channel = if burst {
    { loss, delay, good_bad: 0.08, bad_good: 0.24, burst: 0.95, }
  } else {
    { ..@mr.clean(), loss, delay, }
  }
  let selected = match profile {
    0 => @sc.Legacy
    1 => @sc.Balanced
    2 => @sc.Intensive
    3 => @sc.Shortcuts
    4 => @sc.Diverse
    5 => @sc.Budgeted
    6 => @sc.Triangles
    7 => @sc.Reserve
    8 => @sc.Cascade
    9 => @sc.Economy
    10 => @sc.Reroute
    _ => return None
  }
  let plan = s.plan(
    scene,
    {
      ..@mr.defaults(),
      algorithm: mode,
      channel,
      seed,
      policy: { ..@mr.policy(), threshold, heartbeat, },
    },
    selected,
  ) catch {
    _ => return None
  }
  let config = plan.config
  let graph = plan.scene
  let viewer = plan.start(relay~, rejoin~) catch { _ => return None }
  let baseline = @mr.create(graph.nodes, graph.edges, config={
    ..config,
    algorithm: Standard,
  }) catch {
    _ => return None
  }
  let solution = @verify.solve(graph.nodes) catch { _ => return None }
  Some({
    scene: graph,
    viewer,
    baseline,
    reference: solution.cost,
    reference_x: solution.x,
    price: solution.price,
    config,
    channel,
    relaxation: plan.relaxation,
    stack,
  })
}

///|
/// The JS owner holds this handle. A failed replay cannot replace a running pair.
#export_name("readRun")
pub fn read_run(handle : Session?, advance : Bool) -> String {
  guard handle is Some(s) else { return "invalid" }
  if advance {
    try! s.viewer.step()
    try! s.baseline.step()
  }
  s.snapshot()
}

///|
#export_name("tick")
pub fn tick() -> String {
  read_run(Some(sessions[0]), true)
}

///|
#export_name("fault")
pub fn fault(kind : Int32, a : Int32, b : Int32, value : Double) -> Unit {
  edit_run(Some(sessions[0]), kind, a, b, value)
}

///|
#export_name("editRun")
pub fn edit_run(
  handle : Session?,
  kind : Int32,
  a : Int32,
  b : Int32,
  value : Double,
) -> Unit {
  guard handle is Some(s) else { return }
  let link : @mr.Edge = { a, b, }
  for e in [s.viewer, s.baseline] {
    match kind {
      0 => e.restore()
      1 =>
        if s.stack {
          try! e.adjust_link(link, delay=value.to_int())
        } else {
          try! e.configure(link, { ..s.channel, delay: value.to_int(), })
        }
      2 =>
        if s.stack {
          try! e.adjust_link(link, loss=value)
        } else {
          try! e.configure(link, { ..s.channel, loss: value, })
        }
      3 => try! e.configure(link, s.channel, enabled=false)
      4 => try! e.set_online(a, false)
      5 => try! e.report(a, s.scene.nodes[a].hi + 1.0)
      6 => try! s.scene.cut(e, all=false)
      7 => try! s.scene.cut(e, all=true)
      _ => abort("invalid fault")
    }
  }
}
