///|
test "defaults scale a 100-node plant ring without manual parameter selection" {
  let s = @scenarios.plant(100)
  let e = @mr.create(s.nodes, s.edges)
  let f = e.run(600)
  assert_true(f.converged && f.balance <= 0.001)
}

///|
test "six archived burst failures with the original 600-step deadline" {
  let s = @scenarios.plant(6)
  let channel : @mr.Channel = {
    good_bad: 0.08,
    bad_good: 0.24,
    burst: 0.95,
    loss: 0.01,
    delay: 0,
  }
  let mut passed = 0
  for seed in [23789685, 24280663, 24312339, 24961697, 25143834, 25310133] {
    let e = @mr.create(s.nodes, s.edges, config={
      ..@mr.defaults(),
      seed,
      channel,
    })
    let f = e.run(600)
    if f.converged && f.mode == "Global" && f.blocked == 0 && f.balance <= 0.001 {
      passed += 1
    }
  }
  assert_eq(passed, 6)
}
