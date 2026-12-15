///|
test "verify interior optimum independently" {
  let n : @mr.Node = { a: 0.5, b: 1.0, lo: 0.0, hi: 8.0, demand: 2.0, }
  let r = solve([n, { ..n, b: 3.0, }])
  assert_true(@mr.distance(r.x, [3.0, 1.0]) < 1.0e-10)
  assert_true((r.cost - 11.0).abs() < 1.0e-10)
  assert_true(r.kkt < 1.0e-10)
  assert_true((r.price - 4.0).abs() < 1.0e-10)
}

///|
test "KKT signs at both active bounds, a fixed node and a negative injection" {
  let n : @mr.Node = { a: 0.5, b: 0.0, lo: -1.0, hi: 2.0, demand: 0.0, }
  let ns = [n, { ..n, b: 5.0, }, { ..n, lo: -1.0, hi: -1.0, b: 100.0, }]
  let r = solve(ns)
  assert_eq(r.x, [2.0, -1.0, -1.0])
  assert_eq(r.kkt, 0.0)
  assert_eq(kkt(ns, r.x, 1.0), 1.0)
  assert_eq(kkt(ns, r.x, 6.0), 2.0)
  assert_eq(kkt(ns, [2.5, -1.0, -1.0], 3.0), 0.5)
  assert_false(kkt(ns, [], 1.0).is_finite())
  assert_false(kkt(ns, [2.0, 0.0 / 0.0, -1.0], 1.0).is_finite())
}

///|
test "reject infeasible demand and solve capacity endpoints" {
  let n : @mr.Node = { a: 0.3, b: 0.2, lo: -3.0, hi: 4.0, demand: 5.0, }
  assert_true(
    (Some(solve([n])) catch {
      @mr.Infeasible(1.0) => None
      err => raise err
    })
    is None,
  )
  for d in [-3.0, 4.0] {
    assert_eq(solve([{ ..n, demand: d, }]).x, [d])
  }
}
