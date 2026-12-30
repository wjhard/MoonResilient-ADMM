///|
test "additional application demos operate through isolation and restoration" {
  for id in [3, 4, 5, 6, 7] {
    let fs = demo(id, 6, 42)
    assert_true(fs[80].mode != "Global")
    assert_true(fs[599].converged)
    if id == 5 {
      assert_eq(fs[80].excess, 3.0)
      assert_eq(fs[80].shortage, 0.0)
    }
    if id == 6 {
      assert_true(fs[80].shortage >= 2.0)
    }
    assert_true(fs.all(f => f.nodes.all(n => n.lo <= n.x && n.x <= n.hi)))
  }
}

///|
test "hourly signed battery budgets respect energy limits" {
  let energy = [0.0, 20.0, 6.0, 12.0, 10.0, 16.0]
  for demand in [12.0, -6.0, 7.0, -2.0] {
    let s = storage(energy, demand)
    let e = @mr.create(s.nodes, s.edges)
    let f = e.run(600)
    assert_true(f.converged)
    for i, n in f.nodes {
      energy[i] -= n.x
      assert_true(energy[i] >= 0.0 && energy[i] <= 20.0)
    }
  }
  assert_true((Some(storage(energy, 1000.0)) catch { _ => None }) is None)
}
