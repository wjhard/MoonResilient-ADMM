///|
test "heartbeat, trigger and drop hold" {
  let m = mailbox(2, 1, link=0)
  for i in 1..<=6 {
    m.transmit(i, 1.0, i, true, policy())
  }
  assert_eq(m.sent, 2)
  ignore(m.deliver(6, 8))
  m.wire.drop = true
  m.transmit(7, 2.0, 7, true, policy())
  ignore(m.deliver(7, 8))
  assert_eq(m.sent, 3)
  assert_eq(m.lost, 1)
  assert_eq(m.cached, 1.0)
}

///|
test "delay, reordering, expiry and duplicate suppression" {
  let m = mailbox(0, 4, link=0)
  m.wire.lag = 3
  m.transmit(1, 1.0, 1, false, policy())
  ignore(m.deliver(1, 5))
  assert_eq(m.received, 0)
  m.wire.lag = 0
  m.transmit(2, 4.0, 2, false, policy())
  m.queue.push(m.queue[1])
  ignore(m.deliver(2, 5))
  ignore(m.deliver(4, 5))
  m.transmit(5, 6.0, 5, false, policy())
  ignore(m.deliver(12, 5))
  assert_eq(m.stale, 3)
  assert_eq(m.cached, 4.0)
  assert_eq(m.received, 1)
}

///|
test "forged source or payload never changes the cache" {
  let m = mailbox(2, 4, link=0)
  let p : Packet = { sender: 2, seq: 1, sent: 1, value: 3.0, }
  for bad in [{ ..p, sender: 1, }, { ..p, value: 4.0, }] {
    m.queue.push({ via: false, packet: bad, original: p, due: 1, })
    assert_true(m.deliver(1, 4))
  }
  assert_eq(m.received, 0)
}
