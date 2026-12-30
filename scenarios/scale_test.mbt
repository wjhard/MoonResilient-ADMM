///|
test "topology-aware penalty reaches balance on 10 to 100 node clean rings" {
  for size in [10, 20, 50, 100] {
    let s = @scenarios.plant(size)
    let config = @mr.defaults().tune_topology(size, s.edges)
    let e = @mr.create(s.nodes, s.edges, config~)
    let f = e.run(600)
    assert_true(f.converged && f.balance <= config.tolerance)
    assert_true(f.sent < size * 1200)
  }
}
