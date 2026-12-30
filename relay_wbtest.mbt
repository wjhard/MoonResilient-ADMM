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
  let split = relay_fixture()
  ignore(lost_quote(split))
  split.configure(split.links[2].edge, clean(), enabled=false)
  split.step()
  assert_true(split.flights.is_empty())
  assert_true(split.alternate(0, 0, 1).is_empty())
  assert_eq(split.hops, 0)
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
