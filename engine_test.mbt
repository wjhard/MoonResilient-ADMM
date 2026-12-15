///|
test "public API clears balance and saves frames" {
  let n : @moonresilient.Node = {
    a: 0.5,
    b: 0.0,
    lo: 0.0,
    hi: 10.0,
    demand: 4.0,
  }
  for algorithm in [@moonresilient.Standard, Event, Adaptive] {
    let engine = @moonresilient.create(
      [n, { ..n, b: 2.0, }],
      @moonresilient.ring(2),
      config={ ..@moonresilient.defaults(), algorithm, },
    )
    let f = engine.run(300)
    assert_true(
      f.converged && f.balance < 0.001 && f.primal < 0.001 && f.dual < 0.001,
    )
    assert_true((f.nodes[0].x - 5.0).abs() < 0.001)
    assert_true(f.received == f.sent)
    assert_true(
      if algorithm == Standard {
        f.sent == 600
      } else {
        f.sent < 250
      },
    )
  }
}

///|
test "isolation reports unmet demand and recovers" {
  let n : @moonresilient.Node = {
    a: 0.5,
    b: 0.0,
    lo: 0.0,
    hi: 6.0,
    demand: 4.0,
  }
  let e = @moonresilient.create(
    [n, n, { ..n, demand: 8.0, }],
    @moonresilient.ring(3),
  )
  e.set_online(2, false)
  let f = e.run(1)
  assert_eq(f.mode, "Local")
  assert_eq(f.shortage, 2.0)
  assert_true((f.unmet - 3.6470588235294112).abs() < 1.0e-10)
  assert_true((e.run(150).unmet - 2.0).abs() < 1.0e-6)
  assert_true(!f.converged)
  e.report(1, 100.0)
  let g = e.run(1)
  assert_eq(g.mode, "Autonomous")
  assert_true(g.nodes[1].trust < 0.5 && g.nodes[2].x == 6.0)
  e.restore()
  assert_eq(e.run(1).mode, "Autonomous")
  let h = e.run(200)
  assert_true(h.converged && h.switches >= 3 && h.unmet < 0.001)
}
