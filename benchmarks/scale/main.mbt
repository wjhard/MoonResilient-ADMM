///|
fn measure(
  id : Int32,
  n : Int32,
  signal : String,
  seed : Int32,
  variant : String,
) -> Unit raise @mr.Invalid {
  let scene = @sc.scene(id, n)
  let channel = match signal {
    "mild" => { ..@mr.clean(), loss: 0.1, delay: 1, }
    "severe" => { ..@mr.clean(), loss: 0.55, delay: 4, }
    "burst" =>
      {
        ..@mr.clean(),
        loss: 0.01,
        good_bad: 0.08,
        bad_good: 0.24,
        burst: 0.95,
      }
    "combo" =>
      { loss: 0.01, good_bad: 0.08, bad_good: 0.24, burst: 0.95, delay: 4, }
    _ => @mr.clean()
  }
  let profile = match variant {
    "legacy" => @sc.Legacy
    "intensive" => @sc.Intensive
    "diverse" => @sc.Diverse
    "shortcuts" | "shortcut_standard" => @sc.Shortcuts
    _ => @sc.Balanced
  }
  let standard = variant == "standard" || variant == "shortcut_standard"
  let plan = scene.plan(
    id,
    {
      ..@mr.defaults(),
      channel,
      seed,
      algorithm: if standard {
        @mr.Standard
      } else {
        @mr.Adaptive
      },
    },
    profile,
  )
  let cfg = plan.config
  let e = plan.start()
  let sol = @v.solve(scene.nodes)
  let mut hit = 0
  let mut hit_sent = 0
  let mut engine = 0
  let mut initial_err = -1.0
  let mut ok300 = false
  let mut streak = 0
  let mut losses = 0
  let mut valid = 0
  let mut max_err = 0.0
  for t in 1..<=600 {
    let f = e.run(1)
    let go = f.converged && f.mode == "Global"
    let kkt = if go || t == 600 {
      @v.kkt(scene.nodes, f.nodes.map(node => node.x), sol.price)
    } else {
      -1.0
    }
    if go && engine == 0 {
      engine = t
      initial_err = kkt
    }
    let pass = go && kkt <= 0.001
    if pass {
      valid += 1
      if hit == 0 {
        hit = t
        hit_sent = f.sent
      }
      streak += 1
    } else {
      if streak > 0 {
        losses += 1
      }
      streak = 0
    }
    if t == 300 {
      ok300 = pass
    }
    if t == 600 {
      for node in f.nodes {
        max_err = Double::max(max_err, (node.x - sol.x[node.id]).abs())
      }
      let reason = if pass {
        "pass"
      } else if f.mode != "Global" {
        "partition"
      } else if f.blocked > 0 {
        "stale"
      } else if f.primal > 0.001 ||
        f.dual > 0.001 ||
        f.balance > 0.001 ||
        kkt > 0.001 {
        "numeric"
      } else {
        "streak"
      }
      println(
        "\{id},\{n},\{signal},\{seed},\{variant},\{plan.scene.edges.length()},\{cfg.rho},\{cfg.policy.heartbeat},\{plan.relaxation},\{engine},\{initial_err},\{hit},\{hit_sent},\{ok300},\{pass},\{valid},\{streak},\{losses},\{reason},\{f.sent},\{f.relay_hops},\{f.relayed},\{f.blocked},\{f.resyncs},\{f.balance},\{f.primal},\{f.dual},\{kkt},\{max_err},\{f.relay_unroutable},\{f.relay_expired},\{f.relay_superseded},\{f.relay_canceled}",
      )
    }
  }
}

///|
fn main {
  println(
    "scene,n,channel,seed,variant,edges,rho,heartbeat,relaxation,engine_first,first_kkt,first,first_sent,pass300,pass600,valid_steps,final_streak,dropouts,reason,sent,hops,accepted,blocked,resyncs,balance,primal,dual,kkt,max_node_error,no_route,expired,superseded,canceled",
  )
  for id in 0..<8 {
    for n in 4..<=100 {
      for variant in ["legacy", "balanced"] {
        try! measure(id, n, "clean", 42, variant)
      }
    }
  }
  for signal in ["mild", "severe", "burst", "combo"] {
    for i in 60000..<60100 {
      for
        variant in [
          "standard", "balanced", "intensive", "shortcut_standard", "shortcuts",
        ] {
        try! measure(0, 100, signal, 1009 + 7919 * i, variant)
      }
    }
  }
  // Disjoint from profile development and the first comparison.
  for signal in ["severe", "combo"] {
    for i in 70000..<70100 {
      for variant in ["shortcut_standard", "shortcuts", "diverse"] {
        try! measure(0, 100, signal, 1009 + 7919 * i, variant)
      }
    }
  }
}
