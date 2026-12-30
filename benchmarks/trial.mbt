///|
/// Single-trial boundary for Node's monotonic timer. All optimization runs in MoonBit.
priv struct Trial {
  scene : @sc.Scene
  engine : @mr.Engine
  config : @mr.Config
  profile : String
  mut recovery : Int32
  mut peak_unmet : Double
  mut peak_shortage : Double
  mut first : Int32
}

///|
let trials : Array[Trial] = []

///|
#export_name("start")
pub fn start(
  profile : String,
  variant : Int32,
  n : Int32,
  seed : Int32,
  threshold : Double,
) -> Unit {
  let base = try! @sc.plant(n)
  let scene = match profile {
    "chain" => { ..base, edges: (try! @sc.factory(n)).edges, }
    "hub" => { ..base, edges: (try! @sc.compute(n)).edges, }
    _ => base
  }
  let channel = match profile {
    "mild" => { ..@mr.clean(), loss: 0.1, delay: 1, }
    "severe" => { ..@mr.clean(), loss: 0.55, delay: 4, }
    "burst" =>
      {
        ..@mr.clean(),
        good_bad: 0.08,
        bad_good: 0.24,
        burst: 0.95,
        loss: 0.01,
      }
    "delay" => { ..@mr.clean(), delay: 5, }
    "recovery" => { ..@mr.clean(), loss: 0.08, delay: 1, }
    _ => @mr.clean()
  }
  let algorithm : @mr.Algorithm = match variant {
    0 => Standard
    1 => Event
    _ => Adaptive
  }
  let initial = {
    ..@mr.defaults(),
    channel,
    algorithm,
    seed,
    policy: { ..@mr.policy(), threshold, },
  }
  // Use historical settings for 0..4. Variant 5 enables burst recovery
  // and exercises the public default constructor on clean paths and rings.
  let config = if variant == 5 {
    try! initial.for_network(n, scene.edges)
  } else if variant == 3 {
    try! initial.tune_topology(n, scene.edges)
  } else if variant == 4 {
    { ..initial, low: 0.45, high: 0.78, }
  } else {
    initial
  }
  let engine = if variant == 5 && (profile == "scale" || profile == "chain") {
    try! @mr.create(scene.nodes, scene.edges)
  } else {
    try! @mr.create(scene.nodes, scene.edges, config~, relay=variant == 5)
  }
  trials.clear()
  trials.push({
    scene,
    engine,
    config: engine.settings(),
    profile,
    recovery: -1,
    peak_unmet: 0.0,
    peak_shortage: 0.0,
    first: -1,
  })
}

///|
#export_name("advance")
pub fn advance(t : Int32) -> Unit {
  let b = trials[0]
  let e = b.engine
  if t == 80 {
    match b.profile {
      "outage" => try! e.configure(b.scene.edges[0], @mr.clean(), enabled=false)
      "partition" | "recovery" => try! b.scene.cut(e, all=false)
      "anomaly" => try! e.report(0, 1000.0)
      _ => ()
    }
  }
  let repair = ["recovery", "anomaly", "outage"].contains(b.profile)
  if t == 160 && repair {
    e.restore()
  }
  let f = try! e.run(1)
  if f.converged && b.first < 0 {
    b.first = t
  }
  if t >= 80 && t < 160 {
    b.peak_unmet = Double::max(b.peak_unmet, f.unmet)
    b.peak_shortage = Double::max(b.peak_shortage, f.shortage)
  }
  if t >= 160 && repair {
    if !f.converged {
      b.recovery = -1
    } else if b.recovery < 0 {
      b.recovery = t - 160
    }
  }
}

///|
#export_name("result")
pub fn result() -> String {
  let b = trials[0]
  let f = b.engine.frame()
  let sol = try! @verify.solve(b.scene.nodes)
  let xs = f.nodes.map(n => n.x)
  let mut violation = 0.0
  for n in f.nodes {
    violation = Double::max(violation, Double::max(n.lo - n.x, n.x - n.hi))
  }
  let obj : Map[String, Json] = Map([])
  obj["timeouts"] = @json.to_json(
    b.engine.audit().filter(x => x.contains("timeout=true")).length(),
  )
  obj["frame"] = @json.to_json(f)
  obj["reference"] = @json.to_json(sol)
  obj["config"] = @json.to_json(b.config)
  obj["scene"] = @json.to_json(b.scene)
  obj["gap"] = Json::number((sol.cost - f.cost).abs())
  obj["kkt"] = Json::number(@verify.kkt(b.scene.nodes, xs, sol.price))
  obj["box"] = Json::number(violation)
  obj["first"] = @json.to_json(b.first)
  obj["recovery"] = @json.to_json(b.recovery)
  obj["peakUnmet"] = Json::number(b.peak_unmet)
  obj["peakShortage"] = Json::number(b.peak_shortage)
  Json::object(obj).stringify()
}

///|
#export_name("trace")
pub fn trace() -> String {
  @json.to_json(trials[0].engine.frame()).stringify()
}
