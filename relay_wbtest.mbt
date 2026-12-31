///|
fn relay_fixture(ttl~ : Int32 = 12) -> Engine raise Invalid {
  let node : Node = { a: 0.5, b: 0.0, demand: 2.0, lo: 0.0, hi: 4.0, }
  create(Array::make(4, node), ring(4), config={
    ..defaults(),
    policy: { ..policy(), ttl, },
    channel: { ..clean(), good_bad: 0.01, burst: 0.0, },
  })
}

///|
fn lost_quote(e : Engine) -> Mail {
  e.clock = 6
  let m = e.links[0].left
  m.wire.drop = true
  m.transmit(6, 3.0, 6, false, e.cfg.policy)
  e.replicate(0, m)
  m
}

///|
test "alternate path respects directed loss and forwards at most one hop per tick" {
  let e = relay_fixture()
  let m = lost_quote(e)
  assert_eq(e.flights.length(), 1)
  assert_eq(e.flights[0].route.map(h => h.source), [0, 3, 2])
  let first = e.links[3].right.wire
  first.drop = true
  e.clock = 7
  e.forward()
  assert_eq(e.hop_loss, 1)
  first.drop = false
  first.lag = 1
  for t in 8..<=11 {
    e.clock = t
    e.forward()
    ignore(m.deliver(t, 12))
    if t < 11 {
      assert_eq(m.received, 0)
    }
  }
  assert_eq(m.stamp, 6)
  assert_eq(m.received, 1)
  assert_eq(m.relayed, 1)
  assert_eq(e.frame().sent, 5)
  assert_eq(e.frame().lost, 2)
  assert_eq(m.cached, 3.0)
}

///|
test "no forwarding across a cut or past a direct successor" {
  let e = relay_fixture()
  let m = lost_quote(e)
  m.wire.drop = false
  m.transmit(7, 4.0, 7, false, e.cfg.policy)
  ignore(m.deliver(7, 12))
  e.clock = 8
  e.forward()
  assert_true(e.flights.is_empty())
  assert_eq(m.cached, 4.0)
  assert_eq(e.hops, 0)
  assert_eq(e.frame().relay_superseded, 1)
  let split = relay_fixture()
  ignore(lost_quote(split))
  split.configure(split.links[2].edge, clean(), enabled=false)
  split.step()
  assert_true(split.flights.is_empty())
  assert_true(split.alternate(0, 0, 1).is_empty())
  assert_eq(split.hops, 0)
  assert_eq(split.frame().relay_canceled, 1)
}

///|
test "copy lifetime includes hop delays and cannot refresh expired prices" {
  let e = relay_fixture(ttl=3)
  let m = lost_quote(e)
  e.links[3].right.wire.lag = 1
  for t in 7..<=10 {
    e.clock = t
    e.forward()
    ignore(m.deliver(t, 3))
  }
  assert_true(e.flights.is_empty())
  assert_eq(m.received, 0)
  assert_eq(m.stamp, 0)
}

///|
test "explicit configurations, hubs and disconnected graphs retain supplied penalties" {
  let nodes = Array::make(10, Node::{
    a: 1.0,
    b: 0.0,
    demand: 2.0,
    lo: 0.0,
    hi: 4.0,
  })
  let edges = ring(10)
  let manual = { ..defaults(), rho: 0.9, }
  assert_eq(create(nodes, edges, config=manual).settings().rho, 0.9)
  edges.push({ a: 0, b: 4, })
  assert_eq(create(nodes, edges).settings().rho, defaults().rho)
  assert_eq(create(nodes, []).settings().rho, defaults().rho)
}

///|
test "two detours use distinct internal vertices and both respect cuts" {
  let a : Node = { a: 0.5, b: 0.0, demand: 1.0, lo: 0.0, hi: 2.0, }
  let edges : Array[Edge] = [
    { a: 0, b: 1, },
    { a: 0, b: 2, },
    { a: 2, b: 1, },
    { a: 0, b: 3, },
    { a: 3, b: 1, },
  ]
  let e = create(Array::make(4, a), edges, multipath=true, config={
    ..defaults(),
    channel: { ..clean(), delay: 4, loss: 0.55, },
    policy: { ..policy(), heartbeat: 1, },
  })
  let first = e.alternate(0, 0, 1)
  let second = e.alternate(0, 0, 1, exclude=first)
  assert_eq(first.map(m => m.source), [0, 2])
  assert_eq(second.map(m => m.source), [0, 3])
  let m = lost_quote(e)
  assert_eq(e.flights.length(), 2)
  e.configure(edges[3], clean(), enabled=false)
  e.step()
  assert_true(e.alternate(0, 0, 1, exclude=first).is_empty())
  assert_eq(m.relayed, 0)
}

///|
test "relaxation range and explicit independent recovery switches" {
  let a : Node = { a: 0.5, b: 0.0, demand: 1.0, lo: 0.0, hi: 2.0, }
  for alpha in [0.0, 2.0, 0.0 / 0.0] {
    assert_true(
      (Some(create([a], [], relaxation=alpha)) catch { _ => None }) is None,
    )
  }
  let e = create([a], [], relay=false, rejoin=true)
  assert_true(!e.relay && e.rejoin)
}

///|
test "a 14-node ring records the missing route without phantom transmissions" {
  let n : Node = { a: 0.5, b: 0.0, lo: 0.0, hi: 4.0, demand: 2.0, }
  let e = create(Array::make(14, n), ring(14), config={
    ..defaults(),
    channel: { ..clean(), good_bad: 0.08, },
  })
  ignore(lost_quote(e))
  assert_eq(e.frame().relay_unroutable, 1)
  assert_eq(e.frame().sent, 1)
  assert_eq(e.frame().relay_hops, 0)
}
