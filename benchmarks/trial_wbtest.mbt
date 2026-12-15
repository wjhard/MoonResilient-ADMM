///|
test "paired trials keep failures and match independent KKT in the ideal case" {
  for
    profile in [
      "ideal", "mild", "severe", "burst", "delay", "partition", "outage", "anomaly",
      "recovery", "chain", "hub",
    ] {
    start(profile, 2, 6, 1009, 0.02)
    for i in 1..<=600 {
      advance(i)
    }
    let f = trials[0].engine.frame()
    assert_true(
      result().contains("\"kkt\"") && trace().contains("\"step\":600"),
    )
    assert_true(f.nodes.all(n => n.x >= n.lo && n.x <= n.hi))
    if profile == "partition" {
      assert_true(!f.converged && f.mode == "Local")
    }
    if profile == "ideal" {
      let s = trials[0].scene
      let oracle = @verify.solve(s.nodes)
      assert_true(
        f.converged &&
        @verify.kkt(s.nodes, f.nodes.map(n => n.x), oracle.price) < 0.001,
      )
    }
  }
}

///|
test "fixed budget counts actual directed opportunities" {
  start("ideal", 0, 6, 1, 0.02)
  for i in 1..<=100 {
    advance(i)
  }
  let standard = trials[0].engine.frame()
  start("ideal", 1, 6, 1, 0.02)
  for i in 1..<=100 {
    advance(i)
  }
  assert_eq(standard.sent, 1200)
  assert_true(trials[0].engine.frame().sent < standard.sent)
}
