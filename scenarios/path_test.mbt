///|
test "long sparse path with plant inputs respects the default 600-step deadline" {
  let s = @scenarios.plant(100)
  ignore(s.edges.pop())
  let e = @mr.create(s.nodes, s.edges)
  let f = e.run(600)
  assert_true(f.converged && f.dual <= 0.001 && f.balance <= 0.001)
}
