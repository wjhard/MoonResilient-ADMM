///|
test "live paired frames and fault controls" {
  let first = reset(0, 6, 42, 0.0, 0, 0.02, 5, 2)
  assert_true(first.contains("\"standard\"") && first.contains("\"gap\""))
  for kind in [1, 2, 3, 4, 5, 6, 7] {
    fault(kind, 0, 1, if kind == 1 { 4.0 } else { 0.5 })
    ignore(tick())
    let f = sessions[0].viewer.frame()
    let g = sessions[0].baseline.frame()
    assert_eq(f.step, g.step)
    assert_eq(f.nodes[0].online, g.nodes[0].online)
    if kind == 7 {
      assert_eq(f.mode, "Autonomous")
    }
    fault(0, 0, 0, 0.0)
    for _ in 0..<30 {
      ignore(tick())
    }
    assert_eq(sessions[0].viewer.frame().mode, "Global")
  }
}
