///|
test "redispatch is atomic, resets convergence and preserves topology, clock and counters" {
  let n : Node = { a: 0.5, b: 0.0, lo: 0.0, hi: 10.0, demand: 4.0, }
  let e = create([n, { ..n, b: 2.0, }], ring(2), config={
    ..defaults(),
    algorithm: Standard,
    tolerance: 1.0e-10,
  })
  let first = e.run(200, early=true)
  assert_true(first.converged)
  let before = @json.to_json(first)
  for bad in [[n], [n, { ..n, demand: 18.0, }], [n, { ..n, a: 0.0, }]] {
    let rejected = try {
      e.redispatch(bad)
      false
    } catch {
      _ => true
    }
    assert_true(rejected)
    assert_true(@json.to_json(e.frame()) == before)
  }
  let nodes = [{ ..n, hi: 4.0, demand: 6.0, }, { ..n, b: 2.0, demand: 6.0, }]
  e.redispatch(nodes)
  nodes[0] = n
  let f = e.frame()
  assert_false(f.converged)
  assert_eq(f.sent, first.sent)
  assert_eq(f.step, first.step)
  assert_eq(f.nodes[0].x, 4.0)
  assert_eq(f.demand, 12.0)
  let g = e.run(600, early=true)
  assert_true(g.converged && (g.nodes[1].x - 8.0).abs() < 1.0e-9)
  assert_true(g.step < first.step + 600)
}

///|
test "new demand invalidates delayed mail even on inactive edges" {
  let n : Node = { a: 0.5, b: 0.0, lo: 0.0, hi: 10.0, demand: 4.0, }
  let e = create([n, n, n], ring(3))
  e.set_online(2, false)
  e.step()
  let link = e.links[0]
  let mail = link.left
  mail.wire.lag = 5
  mail.transmit(e.clock, 9.0, 1, false, e.cfg.policy)
  let queued = mail.queue.length()
  assert_true(queued > 0)
  let stale = mail.stale
  e.redispatch([n, n, { ..n, demand: 6.0, }])
  assert_eq(mail.stale, stale + queued)
  assert_false(e.frame().nodes[2].online)
  for l in e.links {
    assert_eq(l.epoch, e.clock)
    assert_true(l.left.queue.is_empty() && l.right.queue.is_empty())
  }
}
