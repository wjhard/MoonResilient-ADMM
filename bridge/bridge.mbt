///|
priv struct Session {
  scene : @sc.Scene
  viewer : @mr.Engine
  baseline : @mr.Engine
  reference : Double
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
  let s = try! @sc.scene(scene, n)
  let mode : @mr.Algorithm = match algorithm {
    0 => Standard
    1 => Event
    _ => Adaptive
  }
  let channel = { ..@mr.clean(), loss, delay, }
  let config = {
    ..@mr.defaults(),
    algorithm: mode,
    channel,
    seed,
    rho: if scene == 2 {
      5.0
    } else {
      0.7
    },
    policy: { ..@mr.policy(), threshold, heartbeat, },
  }
  let viewer = try! @mr.create(s.nodes, s.edges, config~)
  let baseline = try! @mr.create(s.nodes, s.edges, config={
    ..config,
    algorithm: Standard,
  })
  let solution = try! @verify.solve(s.nodes)
  sessions.clear()
  sessions.push({
    scene: s,
    viewer,
    baseline,
    reference: solution.cost,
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
