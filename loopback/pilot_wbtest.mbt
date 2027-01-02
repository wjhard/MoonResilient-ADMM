///|
test "binary radio rejects truncation, corruption, stale frames and wrong roles" {
  let qs = [3.1764705882352944, 2.3529411764705888, -1.25]
  let raw = pack(12345678, 3, 10000, 1, qs)
  assert_eq(raw.length(), 35)
  assert_true(unpack(raw, 12345678, 3, 10000, 1, 3) == qs)
  for i in 0..<raw.length() {
    let broken = raw.to_array()
    broken[i] = broken[i] ^ 1
    assert_true(
      unpack(Bytes::from_array(broken), 12345678, 3, 10000, 1, 3).is_empty(),
    )
    assert_true(unpack(raw[:i].to_owned(), 12345678, 3, 10000, 1, 3).is_empty())
  }
  assert_true(unpack(raw, 12345679, 3, 10000, 1, 3).is_empty())
  assert_true(unpack(raw, 12345678, 4, 10000, 1, 3).is_empty())
  assert_true(unpack(raw, 12345678, 3, 9999, 1, 3).is_empty())
  assert_true(unpack(raw, 12345678, 3, 10000, 0, 3).is_empty())
  assert_true(unpack(pack(1, 1, 1, 0, [0.0 / 0.0]), 1, 1, 1, 0, 1).is_empty())
}

///|
test "pre-convergence fault schedule and guarded LAN clock" {
  for r in [5, 15, 30] {
    assert_eq(pilot_fault("early", r, 1), -1)
  }
  assert_eq(pilot_fault("early", 15, 3), -1)
  assert_eq(pilot_fault("early", 15, 4), 0)
  assert_eq(pilot_fault("early", 25, 1), 60)
  pilot_clock("lan")
  assert_eq(retry_wait(), 500)
  for _ in 0..<12 {
    pilot_sample(12.0)
  }
  assert_eq(retry_wait(), 120)
  retry_timeout()
  assert_eq(retry_wait(), 240)
  pilot_clock("binary")
  for _ in 0..<12 {
    pilot_sample(12.0)
  }
  assert_eq(retry_wait(), 250)
  pilot_clock("guard")
  pilot_sample(55.0)
  for _ in 0..<127 {
    pilot_sample(12.0)
  }
  assert_eq(retry_wait(), 250)
  pilot_sample(12.0)
  assert_eq(retry_wait(), 120)
  pilot_timeout()
  pilot_sample(12.0)
  assert_eq(retry_wait(), 250)
}

///|
test "both endpoint states commit once, including stage transitions and final replay" {
  let id = "MR7-20000101-ffffffff"
  pilot_start(0, id, -1)
  let hub = pilots[0]
  pilot_start(1, id, -1)
  let leaves = pilots[0]
  assert_true(pilot_plan().length() > 0)
  assert_eq(hub.stages.length(), 32)
  assert_eq(pilot_offer().length(), 0)
  assert_eq(pilot_read(b""), 0)
  assert_eq(pilot_read(b"invalid"), 0)
  let mut committed = 0
  let mut previous = b""
  for i, s in hub.stages {
    let mut done = false
    for t in 1..<(s.limit + 1) {
      pilots[0] = hub
      let req = pilot_offer()
      assert_true(req.length() > 0)
      assert_eq(pilot_read(req), 0)
      pilots[0] = leaves
      assert_eq(pilot_read(req), 1)
      let reply = pilot_reply()
      assert_eq(pilot_read(req), 2)
      assert_true(pilot_reply() == reply)
      if previous.length() > 0 {
        assert_eq(pilot_read(previous), 0)
      }
      previous = req
      pilots[0] = hub
      assert_eq(pilot_read(reply), 1)
      assert_eq(pilot_read(reply), 0)
      assert_eq(pilot_trace(), leaves.trace)
      committed += 1
      if hub.slot != i {
        assert_eq(hub.slot, i + 1)
        assert_eq(leaves.slot, i + 1)
        if s.event {
          assert_true(t < 600)
        } else {
          assert_eq(t, s.limit)
        }
        done = true
        break
      }
    }
    assert_true(done)
  }
  assert_eq(committed, 24800)
  assert_eq(pilot_offer().length(), 0)
  pilots[0] = leaves
  assert_eq(pilot_read(previous), 2)
}
