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

///|
test "a hard forwarding limit counts even dropped hops" {
  let node : Node = { a: 0.5, b: 0.0, lo: 0.0, hi: 2.0, demand: 1.0, }
  let e = create(Array::make(4, node), ring(4), relay_budget=1, config={
    ..defaults(),
    policy: { ..policy(), heartbeat: 1, },
  })
  for _ in 0..<3 {
    ignore(e.run(1))
  }
  let route = e.alternate(0, 0, 1)
  route[1].wire.drop = true
  for i in 1..<=3 {
    e.flights.push({
      owner: None,
      target: e.links[0].left,
      packet: { sender: 0, seq: 10 + i, sent: 2, value: 1.0, },
      route,
      next: 1,
      due: 3,
    })
  }
  e.forward()
  assert_eq(e.hops, 1)
  assert_eq(e.hop_loss, 1)
  assert_eq(e.postponed, 2)
  e.clock = 16
  e.forward()
  assert_eq(e.hops, 1)
  assert_eq(e.expired_copies, 3)
}

///|
test "budget settings require the same price on every outgoing edge per tick" {
  let a : Node = { a: 0.5, b: 0.0, lo: 0.0, hi: 4.0, demand: 2.0, }
  let cfg = { ..defaults(), policy: { ..policy(), heartbeat: 1, }, }
  for
    c in [
      defaults(),
      { ..cfg, algorithm: Standard, },
      { ..cfg, algorithm: Event, },
    ] {
    assert_true(
      (Some(create([a], [], config=c, relay_budget=1)) catch { _ => None })
      is None,
    )
  }
  assert_true(
    (Some(create([a], [], config=cfg, relay_budget=-1)) catch { _ => None })
    is None,
  )
  assert_true(
    (Some(create([a], [], config=cfg, reserve=true)) catch { _ => None })
    is None,
  )
  for cap in [0, 1, 3] {
    let e = create(
      Array::make(5, a),
      ring(5),
      config={ ..cfg, channel: { ..clean(), loss: 0.48, delay: 2, }, },
      relay_budget=cap,
    )
    let mut previous = 0
    for _ in 0..<200 {
      let f = e.run(1)
      assert_true(f.relay_hops - previous <= cap)
      assert_eq(f.sent, e.opportunities + f.relay_hops)
      previous = f.relay_hops
    }
    if cap == 0 {
      assert_eq(e.reused, 0)
    } else {
      assert_true(e.hops > 0)
    }
  }
}

///|
test "reused first hop preserves original time and sequence despite a delayed arrival" {
  let a : Node = { a: 0.5, b: 0.0, lo: 0.0, hi: 4.0, demand: 2.0, }
  let edges = ring(3)
  let e = create(
    Array::make(3, a),
    edges,
    config={ ..defaults(), policy: { ..policy(), heartbeat: 1, }, },
    relay_budget=1,
  )
  let route = e.alternate(0, 0, 1)
  let target = e.links[0].left
  let first = route[0]
  target.wire.drop = true
  for t in 1..<=6 {
    target.transmit(t, t.to_double(), t, false, e.cfg.policy)
    first.wire.lag = 2
    first.transmit(t, t.to_double(), t, false, e.cfg.policy)
    ignore(first.deliver(t, 12))
  }
  e.clock = 7
  e.offer_cached(0, target, 0, route)
  e.offer_cached(0, target, 0, route)
  assert_eq(e.reused, 1)
  assert_eq(e.flights.length(), 1)
  assert_eq(e.flights[0].packet.seq, 4)
  assert_eq(e.flights[0].packet.sent, 4)
  e.forward()
  ignore(target.deliver(7, 12))
  assert_eq(target.cached, 4.0)
  assert_eq(target.stamp, 4)
  assert_eq(e.hops, 1)
  e.reset_edge(0)
  e.offer_cached(0, target, 1, route)
  assert_true(e.flights.is_empty())
  first.flush(7)
  assert_eq(first.direct_stamp, 0)
}

///|
test "cascade keeps the age of an accepted relay and never forwards a reset stamp" {
  let a : Node = { a: 0.5, b: 0.0, lo: 0.0, hi: 4.0, demand: 2.0, }
  let e = create(
    Array::make(3, a),
    ring(3),
    config={ ..defaults(), policy: { ..policy(), heartbeat: 1, }, },
    relay_budget=1,
    multipath=true,
    cascade=true,
  )
  let path = e.alternate(0, 0, 1)
  let target = e.links[0].left
  target.sent = 8
  let first = path[0]
  let packet : Packet = { sender: 0, seq: 4, sent: 4, value: 3.25, }
  first.queue.push({ due: 8, via: true, original: packet, packet, })
  ignore(first.deliver(8, 12))
  assert_eq(first.direct_stamp, 0)
  e.clock = 9
  e.offer_cached(0, target, 0, path)
  assert_eq(e.flights.length(), 1)
  assert_true(e.flights[0].packet == packet)
  e.clock = 17
  e.forward()
  assert_eq(e.expired_copies, 1)
  e.offer_cached(0, target, 1, path)
  assert_true(e.flights.is_empty())
  first.flush(16)
  target.sent = 16
  e.offer_cached(0, target, 1, path)
  assert_true(e.flights.is_empty())
}

///|
test "an explicit forwarding age must be inside the lifetime and requires a budget" {
  let a : Node = { a: 0.5, b: 0.0, lo: 0.0, hi: 4.0, demand: 2.0, }
  let cfg = { ..defaults(), policy: { ..policy(), heartbeat: 1, ttl: 9, }, }
  for age in [0, 10] {
    assert_true(
      (Some(create([a], [], config=cfg, relay_budget=1, relay_after=age)) catch {
        _ => None
      })
      is None,
    )
  }
  assert_true(
    (Some(create([a], [], config=cfg, relay_after=8)) catch { _ => None })
    is None,
  )
  let e = create(
    Array::make(3, a),
    ring(3),
    config=cfg,
    relay_budget=1,
    relay_after=8,
  )
  e.configure(e.links[0].edge, { ..clean(), loss: 1.0, })
  ignore(e.run(7))
  assert_eq(e.hops, 0)
  ignore(e.run(1))
  assert_eq(e.hops, 1)
}

///|
fn stalled_leg() -> Engine raise Invalid {
  let a : Node = { a: 0.5, b: 0.0, lo: 0.0, hi: 2.0, demand: 1.0, }
  let edges : Array[Edge] = [
    { a: 0, b: 1, },
    { a: 0, b: 2, },
    { a: 2, b: 1, },
    { a: 2, b: 3, },
    { a: 3, b: 1, },
  ]
  let e = create(
    Array::make(4, a),
    edges,
    config={ ..defaults(), policy: { ..policy(), heartbeat: 1, }, },
    multipath=true,
    cascade=true,
    reroute=true,
    relay_budget=2,
  )
  ignore(e.run(8))
  e.clock = 9
  let persistent = { ..clean(), good_bad: 0.08, bad_good: 0.24, burst: 0.95, }
  e.configure(e.links[0].edge, persistent)
  e.configure(e.links[2].edge, persistent)
  let m = e.links[0].left
  m.stamp = 1
  m.accepted = 1
  let w = e.links[2].left.wire
  w.drop = true
  w.history[8] = 0
  e
}

///|
test "a stalled final hop can use the other side of a triangle without a new source transmission" {
  let e = stalled_leg()
  let m = e.links[0].left
  e.refresh()
  e.forward()
  assert_eq(m.accepted, 1)
  e.clock += 1
  e.forward()
  ignore(m.deliver(e.clock, 12))
  assert_eq(m.accepted, 8)
  assert_eq(m.stamp, 8)
  assert_eq(m.relayed, 1)
  assert_eq(e.hops, 4)
}

///|
test "rerouting requires past evidence, ignores the current draw and stops on a cut" {
  let e = stalled_leg()
  let w = e.links[2].left.wire
  let m = e.links[0].left
  m.stamp = 2
  e.refresh()
  assert_eq(e.bypasses, 0)
  w.history[7] = 0
  w.drop = false
  e.refresh()
  assert_eq(e.bypasses, 1)
  e.refresh()
  assert_eq(e.bypasses, 1)
  assert_eq(e.flights.length(), 2)
  e.configure(e.links[3].edge, clean(), enabled=false)
  // Inspect the cut before a new quote can take the still active B -> D link.
  e.clock += 1
  e.sense()
  assert_true(e.flights.is_empty())
  assert_true(e.side_routes.is_empty())
  assert_eq(e.canceled, 2)
  assert_eq(m.relayed, 0)
}

///|
test "only unsent retries on the same branch are replaced" {
  let e = stalled_leg()
  let m = e.links[0].left
  let path = e.alternate(0, 0, 1)
  let first = path[0]
  e.offer_cached(0, m, 0, path)
  e.forward()
  assert_eq(e.hop_loss, 1)
  e.clock += 1
  m.sent += 1
  first.stamp += 1
  first.cached = 3.0
  e.offer_cached(0, m, 0, path)
  path[1].wire.drop = false
  path[1].wire.lag = 2
  e.forward()
  assert_eq(e.pruned, 1)
  assert_eq(e.hops, 2)
  e.clock += 1
  m.sent += 1
  first.stamp += 1
  first.cached = 4.0
  e.offer_cached(0, m, 0, path)
  e.forward()
  e.clock += 1
  e.forward()
  ignore(m.deliver(e.clock, 12))
  assert_eq(m.cached, 3.0)
  assert_eq(e.pruned, 1)
  assert_eq(e.flights.length(), 1)
}

///|
test "reserved branches are exclusive and an observed failure cannot bridge a missing path" {
  let a : Node = { a: 0.5, b: 0.0, lo: 0.0, hi: 2.0, demand: 1.0, }
  let cfg = { ..defaults(), policy: { ..policy(), heartbeat: 1, }, }
  for cascade in [false, true] {
    assert_true(
      (Some(
        create(
          [a],
          [],
          config=cfg,
          multipath=true,
          cascade~,
          reserve=cascade,
          relay_budget=1,
          reroute=true,
        ),
      ) catch {
        _ => None
      })
      is None,
    )
  }
  let e = stalled_leg()
  e.configure(e.links[4].edge, clean(), enabled=false)
  e.step()
  let m = e.links[0].left
  m.stamp = 1
  let r = e.detour(0, 0, 1)
  e.links[2].left.wire.history[8] = 0
  e.offer_side(0, m, 0, r, 1)
  assert_eq(e.bypasses, 0)
}

///|
test "independent loss does not spend the relay budget on speculative bypasses" {
  let e = stalled_leg()
  let m = e.links[0].left
  let path = e.alternate(0, 0, 1)
  // Only the final hop is memoryless, even if the target edge has bursts.
  e.configure(e.links[2].edge, { ..clean(), loss: 0.55, delay: 4, })
  e.refresh()
  assert_eq(e.bypasses, 0)
  assert_eq(e.flights.length(), 1)
  assert_true(e.flights[0].owner is None)
  e.configure(e.links[2].edge, { ..clean(), good_bad: 0.25, bad_good: 0.75, })
  e.offer_side(0, m, 0, path, 1)
  assert_eq(e.bypasses, 0)
  e.configure(e.links[2].edge, {
    ..clean(),
    good_bad: 0.1,
    bad_good: 0.3,
    burst: 0.0,
  })
  e.offer_side(0, m, 0, path, 1)
  assert_eq(e.bypasses, 0)
}
