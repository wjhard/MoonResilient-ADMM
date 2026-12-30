///|
test "one disabled edge does not erase unrelated edge history" {
  let n : Node = { a: 0.5, b: 0.0, lo: 0.0, hi: 9.0, demand: 4.0, }
  let edges = ring(6)
  let e = create([n, n, n, n, { ..n, b: 2.0, }, n], edges)
  ignore(e.run(80))
  let untouched = e.core.pairs[3]
  let previous = untouched.z
  assert_true((previous - e.core.initial).abs() > 0.5)
  e.configure(edges[0], clean(), enabled=false)
  e.clock += 1
  e.sense()
  assert_eq(untouched.z, previous)
  assert_true(e.links[3].left.last > 0)
  assert_eq(e.links[0].left.last, -1)
  assert_true(e.links[0].left.queue.is_empty())
  assert_eq(e.frame().resyncs, 1)
}

///|
test "silent outage expires within 16 ticks independently of cache ttl" {
  let n : Node = { a: 0.5, b: 0.0, lo: 0.0, hi: 9.0, demand: 4.0, }
  let edges = ring(6)
  let e = create(Array::make(6, n), edges, config={
    ..defaults(),
    policy: { ..policy(), ttl: 48, },
  })
  ignore(e.run(100))
  e.configure(edges[0], { ..clean(), loss: 1.0, })
  let f = e.run(16)
  assert_true(!f.edges[0].up && f.mode == "Global")
  e.restore()
  assert_true(e.run(100).edges[0].active)
}

///|
test "noisy but connected ring survives sustained loss" {
  let n : Node = { a: 0.08, b: 0.4, lo: 0.0, hi: 18.0, demand: 16.0, }
  let m : Node = { a: 0.06, b: 0.65, lo: 0.0, hi: 24.0, demand: 9.0, }
  let b : Node = { a: 0.15, b: 2.5, lo: -14.0, hi: 14.0, demand: 7.0, }
  let e = create(
    [n, m, b, { ..n, hi: 21.0, }, { ..m, hi: 25.0, }, b],
    ring(6),
    config={
      ..defaults(),
      seed: 1009,
      channel: { ..clean(), loss: 0.55, delay: 4, },
    },
  )
  let f = e.run(600)
  assert_true(f.converged && f.mode == "Global" && f.sent < 7200)
}

///|
test "infeasible island after long separation does not poison rejoin" {
  let n : Node = { a: 0.5, b: 0.0, lo: 0.0, hi: 10.0, demand: 15.0, }
  let m = { ..n, demand: 1.0, }
  let edges = ring(4)
  let e = create([n, n, m, m], edges)
  e.configure(edges[1], clean(), enabled=false)
  e.configure(edges[3], clean(), enabled=false)
  let split = e.run(5000)
  assert_eq(split.shortage, 10.0)
  assert_true(!split.converged)
  e.restore()
  let joined = e.run(600)
  assert_true(joined.converged && joined.balance < 0.001)
}
