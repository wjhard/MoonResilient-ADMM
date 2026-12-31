///|
#export_name("trial")
pub fn trial(
  n : Int32,
  signal : String,
  seed : Int32,
  strategy : String,
  ticks : Int32,
) -> String {
  evaluate(n, signal, seed, strategy, ticks)
}

///|
/// Replay the archived 100-node experiment under a specified per-tick cap.
/// The graph, rho, heartbeat and deadline stay fixed across the sweep.
#export_name("studyCap")
pub fn study_cap(
  seed : Int32,
  cap : Int32,
  cascade : Bool,
  age : Int32,
) -> String {
  evaluate(100, "combo", seed, "budget", 600, cap~, cascade~, age~)
}

///|
fn evaluate(
  n : Int32,
  signal : String,
  seed : Int32,
  strategy : String,
  ticks : Int32,
  cap? : Int32,
  cascade~ : Bool = false,
  age~ : Int32 = 0,
) -> String {
  let plant = try! @sc.plant(n)
  let channel = match signal {
    "clean" => @mr.clean()
    "mild" => { ..@mr.clean(), loss: 0.1, delay: 1, }
    "severe" => { ..@mr.clean(), loss: 0.55, delay: 4, }
    "burst" =>
      { loss: 0.01, good_bad: 0.08, bad_good: 0.24, burst: 0.95, delay: 0, }
    "combo" =>
      { loss: 0.01, good_bad: 0.08, bad_good: 0.24, burst: 0.95, delay: 4, }
    _ => abort("unknown channel")
  }
  let profile = match strategy {
    "economy" => @sc.Economy
    "shortcuts" => @sc.Shortcuts
    "diverse" => @sc.Diverse
    "budget" => @sc.Budgeted
    "cascade" => @sc.Cascade
    "reserve" => @sc.Reserve
    "triangles" | "triangle_standard" => @sc.Triangles
    _ => abort("unknown scheme")
  }
  let config = {
    ..@mr.defaults(),
    channel,
    seed,
    algorithm: if strategy == "triangle_standard" {
      @mr.Standard
    } else {
      @mr.Adaptive
    },
  }
  let plan = try! plant.plan(0, config, profile)
  let plan = match cap {
    Some(limit) =>
      {
        ..plan,
        relay_budget: Some(limit),
        cascade,
        relay_after: if age > 0 {
          Some(age)
        } else {
          None
        },
      }
    None => plan
  }
  let budget = plan.relay_budget.unwrap_or(-1)
  let e = try! plan.start()
  let sol = try! @v.solve(plant.nodes)
  let mut first = 0
  let mut steady = 0
  let mut valid = 0
  let mut stale = 0
  let mut longest = 0
  let mut drops = 0
  let mut last = 0
  let mut max_hops = 0
  let mut emitted = 0
  let mut tail_pass = 0
  for t in 1..<=ticks {
    let f = try! e.run(1)
    let kkt = if f.converged || t == ticks {
      @v.kkt(plant.nodes, f.nodes.map(x => x.x), sol.price)
    } else {
      -1.0
    }
    let pass = f.mode == "Global" && f.converged && kkt <= 0.001
    max_hops = Int32::max(max_hops, f.relay_hops - last)
    last = f.relay_hops
    if f.blocked > 0 {
      stale += 1
    }
    if pass && t > ticks - 100 {
      tail_pass += 1
    }
    if pass {
      if first == 0 {
        first = t
        emitted = f.sent
      }
      valid += 1
      steady += 1
      longest = Int32::max(steady, longest)
    } else {
      if steady > 0 {
        drops += 1
      }
      steady = 0
    }
    if t == ticks {
      let reason = if pass {
        "pass"
      } else if f.mode != "Global" {
        "partition"
      } else if f.blocked > 0 {
        "stale"
      } else if kkt > 0.001 ||
        f.balance > 0.001 ||
        f.primal > 0.001 ||
        f.dual > 0.001 {
        "numeric"
      } else {
        "streak"
      }
      return "\{n},\{signal},\{seed},\{strategy},\{ticks},\{e.settings().rho},\{budget},\{max_hops},\{first},\{emitted},\{valid},\{steady},\{longest},\{drops},\{stale},\{reason},\{f.sent},\{last},\{f.relayed},\{f.relay_reused},\{f.relay_postponed},\{f.relay_expired},\{f.relay_superseded},\{f.resyncs},\{f.blocked},\{f.balance},\{f.primal},\{f.dual},\{kkt},\{tail_pass},\{plan.scene.edges.length()}"
    }
  }
  abort("empty budget")
}
