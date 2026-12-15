///|
test "split, isolate and rejoin" {
  let edges = ring(5)
  assert_eq(components(0, []), [])
  assert_eq(components(5, edges), [0, 0, 0, 0, 0])
  assert_eq(components(5, [edges[1], edges[3]]), [0, 1, 1, 3, 3])
  assert_eq(components(5, [edges[1], edges[3], edges[2]]), [0, 1, 1, 1, 1])
  assert_eq(components(1, ring(1)), [0])
}

///|
test "reject parallel, self and unknown links" {
  for
    es in [
      [Edge::{ a: 0, b: 0, }],
      [{ a: 0, b: 1, }, { a: 1, b: 0, }],
      [{ a: 0, b: 2, }],
    ] {
    assert_true((Some(components(2, es)) catch { _ => None }) is None)
  }
}
