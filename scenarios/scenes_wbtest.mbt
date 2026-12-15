///|
test "plant SOC, signal loss and recovery" {
  let f = demo(0, 6, 42)
  assert_true(f[180].mode == "Autonomous" && f[599].converged)
  for frame in f {
    let soc = 0.55 - frame.nodes[2].x / 40.0
    assert_true(soc >= 0.199999 && soc <= 0.900001)
  }
}

///|
test "edge overload during communication isolation" {
  let f = demo(1, 8, 42)
  assert_true(f[80].shortage >= 5.0 && !f[80].nodes[0].online)
  assert_true(f[599].converged && f[599].unmet < 0.001)
}

///|
test "factory quarantine, allocation floors and recovery" {
  let f = demo(2, 10, 42)
  assert_true(f[100].nodes[0].trust < 0.5 && f[100].unmet >= 2.0)
  assert_true(f[140].mode == "Autonomous")
  assert_true(f[599].converged && f[599].nodes.all(n => n.x >= n.lo))
}
