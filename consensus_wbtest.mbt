///|
test "two node edge consensus hits bound and clears residuals" {
  let n : Node = { a: 0.5, b: 0.0, lo: 0.0, hi: 3.0, demand: 4.0, }
  let s = solver([n, { ..n, b: 2.0, hi: 8.0, }], ring(2), 1.0, 0.0)
  let p = s.pairs[0]
  for _ in 0..<100 {
    s.solve_local([true])
    p.update(s.prices[0], s.prices[1])
  }
  let z = p.z
  s.solve_local([true])
  p.update(s.prices[0], s.prices[1])
  let (r, d) = s.residuals([true], [z])
  assert_true(r + d < 1.0e-8)
  assert_true(distance(s.x, [3.0, 5.0]) < 1.0e-8)
}

///|
test "disconnected local updates cannot see remote cost" {
  let n : Node = { a: 0.5, b: 0.0, lo: 0.0, hi: 10.0, demand: 4.0, }
  let s = solver([n, n, { ..n, b: 100.0, }], ring(3), 1.0, 0.0)
  s.solve_local([true, false, false])
  assert_eq(s.x, [2.0, 2.0, 4.0])
}
