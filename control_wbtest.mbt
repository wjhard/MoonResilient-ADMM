///|
test "dwell and hysteresis prevent immediate return on partial recovery" {
  let n : Node = { a: 0.5, b: 0.0, lo: 0.0, hi: 10.0, demand: 2.0, }
  let e = create([n, n], ring(2), config={
    ..defaults(),
    low: 0.6,
    high: 0.9,
    dwell: 8,
  })
  let edge : Edge = { a: 0, b: 1, }
  e.configure(edge, { ..clean(), loss: 1.0, })
  assert_eq(e.run(10).mode, "Local")
  e.restore()
  assert_eq(e.run(7).mode, "Local")
  assert_eq(e.run(18).mode, "Global")
  assert_eq(e.frame().switches, 2)
}

///|
test "expiry isolates failed path and probes allow recovery" {
  let n : Node = { a: 0.5, b: 0.0, lo: 0.0, hi: 10.0, demand: 2.0, }
  let e = create([n, n, n], ring(3))
  e.configure({ a: 0, b: 1, }, { ..clean(), loss: 1.0, })
  let f = e.run(25)
  assert_true(!f.edges[0].up && f.lost >= 3)
  e.restore()
  let g = e.run(200)
  assert_true(g.edges[0].up && g.converged)
}

///|
test "validate options, infeasibility, unknown nodes" {
  let n : Node = { a: 0.5, b: 0.0, lo: 0.0, hi: 10.0, demand: 2.0, }
  for
    c in [
      { ..defaults(), rho: 0.0, },
      { ..defaults(), low: 0.9, },
      { ..defaults(), policy: { ..policy(), ttl: 0, }, },
    ] {
    assert_true((Some(create([n], [], config=c)) catch { _ => None }) is None)
  }
  assert_true(
    (Some(create([{ ..n, demand: 20.0, }], [])) catch { _ => None }) is None,
  )
  let e = create([n], [])
  assert_true((Some(e.report(-1, 0.0)) catch { _ => None }) is None)
  assert_true(e.run(3).converged)
  assert_eq(e.audit().length(), 1)
}

///|
test "no active edges implies autonomy even on a physical partition" {
  let n : Node = { a: 0.5, b: 0.0, lo: 0.0, hi: 10.0, demand: 2.0, }
  let e = create([n, n, n], ring(3), config={
    ..defaults(),
    channel: { ..clean(), loss: 1.0, },
  })
  e.set_online(2, false)
  let f = e.run(20)
  assert_true(f.edges.all(p => !p.active))
  assert_eq(f.mode, "Autonomous")
}

///|
test "short losses should not repeatedly reset an otherwise healthy ring" {
  let nodes = Array::makei(6, fn(_) {
    Node::{ a: 0.5, b: 0.0, lo: 0.0, hi: 5.0, demand: 2.0, }
  })
  let e = create(nodes, ring(6), config={
    ..defaults(),
    seed: 1009,
    channel: { ..clean(), loss: 0.1, delay: 1, },
  })
  ignore(e.run(600))
  assert_eq(e.audit().length(), 0)
}
