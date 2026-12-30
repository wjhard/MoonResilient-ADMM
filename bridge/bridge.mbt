///|
priv struct Session {
  scene : @sc.Scene
  viewer : @mr.Engine
  baseline : @mr.Engine
  reference : Double
  price : Double
  config : @mr.Config
  channel : @mr.Channel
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
  let s = try {
    if scene == 8 {
      custom_scene(raw)
    } else {
      @sc.scene(scene, n)
    }
  } catch {
    _ => return "invalid"
  }
  if s.nodes.length() != n {
    return "invalid"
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
  let config = try! s.recommended(scene, {
    ..@mr.defaults(),
    algorithm: mode,
    channel,
    seed,
    policy: { ..@mr.policy(), threshold, heartbeat, },
  })
  let viewer = try! @mr.create(s.nodes, s.edges, config~, relay~)
  let baseline = try! @mr.create(s.nodes, s.edges, config={
    ..config,
    algorithm: Standard,
  })
  let solution = @verify.solve(s.nodes) catch { _ => return "invalid" }
  sessions.clear()
  sessions.push({
    scene: s,
    viewer,
    baseline,
    reference: solution.cost,
    price: solution.price,
    config,
    channel,
  })
  sessions[0].snapshot()
}

///|
#export_name("tick")
pub fn tick() -> String {
  let s = sessions[0]
  try! s.viewer.step()
  try! s.baseline.step()
  s.snapshot()
}

///|
#export_name("fault")
pub fn fault(kind : Int32, a : Int32, b : Int32, value : Double) -> Unit {
  let s = sessions[0]
  let link : @mr.Edge = { a, b, }
  for e in [s.viewer, s.baseline] {
    match kind {
      0 => e.restore()
      1 => try! e.configure(link, { ..s.channel, delay: value.to_int(), })
      2 => try! e.configure(link, { ..s.channel, loss: value, })
      3 => try! e.configure(link, s.channel, enabled=false)
      4 => try! e.set_online(a, false)
      5 => try! e.report(a, s.scene.nodes[a].hi + 1.0)
      6 => try! s.scene.cut(e, all=false)
      7 => try! s.scene.cut(e, all=true)
      _ => abort("invalid fault")
    }
  }
}
