///|
/// Deterministic workload shared by two hosts. A prices the centre, B prices
/// independent leaves; B batches their offers into a single datagram.
#derive(ToJson)
priv struct Stage {
  profile : String
  mode : String
  limit : Int32
  n : Int32
  demand : Double
  cap : Double
  event : Bool
}

///|
fn schedule() -> Array[Stage] {
  let base : Stage = {
    profile: "clean",
    mode: "binary",
    limit: 600,
    n: 2,
    demand: 8.0,
    cap: 10.0,
    event: false,
  }
  let stages = []
  for pass in 0..<2 {
    let modes = if pass == 0 {
      ["text", "binary", "lan", "guard"]
    } else {
      ["guard", "lan", "binary", "text"]
    }
    for profile in ["clean", "early", "burst"] {
      for mode in modes {
        stages.push({ ..base, profile, mode, })
      }
    }
  }
  let live = { ..base, mode: "guard", event: true, }
  for
    stage in [
      { ..live, profile: "initial", },
      { ..live, profile: "demand-up", demand: 12.0, },
      { ..live, profile: "derate", demand: 12.0, cap: 4.0, },
      { ..live, profile: "restore", },
      { ..live, profile: "join", n: 4, demand: 16.0, },
      { ..live, profile: "leave", n: 3, demand: 16.0, },
      { ..live, profile: "rejoin", n: 4, demand: 16.0, },
      { ..base, profile: "endurance", mode: "guard", limit: 10000, },
    ] {
    stages.push(stage)
  }
  stages
}

///|
#export_name("pilotPlan")
pub fn pilot_plan() -> String {
  @json.to_json(schedule()).stringify()
}

///|
fn Stage::node(s : Stage, i : Int32) -> @mr.Node {
  {
    a: 0.5,
    b: 2.0 * i.to_double(),
    lo: 0.0,
    hi: if i == 0 {
      s.cap
    } else {
      10.0
    },
    demand: s.demand / s.n.to_double(),
  }
}

///|
priv struct Pilot {
  role : Int32
  id : String
  token : Int32
  stages : Array[Stage]
  mut slot : Int32
  mut round : Int32
  mut quiet : Int32
  mut z : Array[Double]
  mut u : Array[Double]
  mut sent : Bytes
  mut last : Bytes
  mut trace : String
}

///|
let pilots : Array[Pilot] = []

///|
#export_name("pilotStart")
pub fn pilot_start(role : Int32, id : String, token : Int32) -> Unit {
  pilots.clear()
  pilots.push({
    role,
    id,
    token,
    stages: schedule(),
    slot: 0,
    round: 0,
    quiet: 0,
    z: [2.0],
    u: [0.0],
    sent: b"",
    last: b"",
    trace: "",
  })
}

///|
fn Pilot::offers(p : Pilot) -> Array[Double] {
  let stage = p.stages[p.slot]
  if p.role == 0 {
    let mut sum = 0.0
    for i, v in p.z {
      sum += v - p.u[i]
    }
    [try! stage.node(0).local_price(0.7, stage.n - 1, sum)]
  } else {
    Array::makei(stage.n - 1, i => {
      try! stage.node(i + 1).local_price(0.7, 1, p.z[i] + p.u[i])
    })
  }
}

///|
fn Pilot::prefix(p : Pilot) -> String {
  let pad = if p.slot < 9 { "0" } else { "" }
  "MR3/\{p.id}-\{pad}\{p.slot+1}/"
}

///|
fn Pilot::encode(p : Pilot, values : Array[Double]) -> Bytes {
  if p.stages[p.slot].mode == "text" {
    let q : Quote = { source: p.role, round: p.round + 1, price: values[0], }
    @utf8.encode(p.prefix() + @json.to_json(q).stringify())
  } else {
    pack(p.token, p.slot, p.round + 1, p.role, values)
  }
}

///|
fn Pilot::decode(p : Pilot, raw : Bytes) -> Array[Double] {
  let s = p.stages[p.slot]
  let side = 1 - p.role
  if s.mode == "text" {
    let str = @utf8.decode(raw) catch { _ => return [] }
    let prefix = p.prefix()
    guard str.has_prefix(prefix) else { return [] }
    let q : Quote = @json.from_json(
      @json.parse(str[prefix.length():].to_owned()),
    ) catch {
      _ => return []
    }
    guard q.source == side &&
      q.round == p.round + 1 &&
      q.price.is_finite() &&
      q.price.abs() <= 100.0 else {
      return []
    }
    [q.price]
  } else {
    unpack(
      raw,
      p.token,
      p.slot,
      p.round + 1,
      side,
      if side == 0 {
        1
      } else {
        s.n - 1
      },
    )
  }
}

///|
#derive(ToJson)
priv struct Observation {
  slot : Int32
  round : Int32
  x : Array[Double]
  primal : Double
  dual : Double
  balance : Double
  done : Bool
}

///|
/// Every endpoint sees the same transmitted prices and the public test
/// fixture. No optimum or reference allocation is supplied to the controller.
fn Pilot::commit(p : Pilot, centre : Double, leaves : Array[Double]) -> Unit {
  let s = p.stages[p.slot]
  let dz = Array::make(s.n, 0.0)
  let mut disagreement = 0.0
  let x = [s.node(0).supply(centre)]
  let mut sum = x[0]
  for i, v in leaves {
    let (next, u) = @mr.pair_step(p.u[i], centre, v)
    dz[i + 1] = next - p.z[i]
    dz[0] += dz[i + 1]
    disagreement += (centre - next) * (centre - next) + (v - next) * (v - next)
    p.z[i] = next
    p.u[i] = u
    x.push(s.node(i + 1).supply(v))
    sum += x[i + 1]
  }
  p.round += 1
  let primal = disagreement.sqrt()
  let dual = 0.7 * @mr.norm(dz)
  let balance = (sum - s.demand).abs()
  if primal < 1.0e-10 && dual < 1.0e-10 && balance < 1.0e-10 {
    p.quiet += 1
  } else {
    p.quiet = 0
  }
  let done = p.round == s.limit || (s.event && p.quiet >= 5)
  p.trace = @json.to_json(Observation::{
    slot: p.slot,
    round: p.round,
    x,
    primal,
    dual,
    balance,
    done,
  }).stringify()
  if done {
    p.slot += 1
    p.round = 0
    p.quiet = 0
    if p.slot < p.stages.length() {
      let next = p.stages[p.slot]
      if !s.event || !next.event || s.n != next.n {
        p.z = Array::make(next.n - 1, 2.0)
        p.u = Array::make(next.n - 1, 0.0)
      }
    }
  }
}

///|
#export_name("pilotOffer")
pub fn pilot_offer() -> Bytes {
  let p = pilots[0]
  guard p.role == 0 && p.slot < p.stages.length() else { return b"" }
  p.encode(p.offers())
}

///|
/// 0 = reject, 1 = fresh, 2 = replay the saved reply. The cache spans
/// stage boundaries, including the final packet of the entire run.
#export_name("pilotRead")
pub fn pilot_read(raw : Bytes) -> Int32 {
  let p = pilots[0]
  guard raw.length() > 0 && raw.length() <= 256 else { return 0 }
  if p.role == 1 && raw == p.last {
    return 2
  }
  guard p.slot < p.stages.length() else { return 0 }
  let values = p.decode(raw)
  guard !values.is_empty() else { return 0 }
  let own = p.offers()
  p.last = raw
  if p.role == 1 {
    p.sent = p.encode(own)
    p.commit(values[0], own)
  } else {
    p.commit(own[0], values)
  }
  1
}

///|
#export_name("pilotReply")
pub fn pilot_reply() -> Bytes {
  pilots[0].sent
}

///|
#export_name("pilotTrace")
pub fn pilot_trace() -> String {
  pilots[0].trace
}
