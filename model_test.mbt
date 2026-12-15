///|
test "bounds, signed shortage and norm" {
  let n : @moonresilient.Node = {
    a: 0.5,
    b: 1.0,
    lo: -2.0,
    hi: 4.0,
    demand: 5.0,
  }
  assert_eq(n.supply(10.0), 4.0)
  assert_eq(n.cost(2.0), 4.0)
  assert_eq(@moonresilient.deficit([n]), 1.0)
  assert_eq(@moonresilient.deficit([{ ..n, demand: -3.0, }]), -1.0)
  assert_eq(@moonresilient.distance([3.0, 4.0], [0.0, 0.0]), 5.0)
}

///|
test "reject nonfinite and malformed input" {
  for a in [0.0, -1.0, 0.0 / 0.0, 1.0 / 0.0] {
    let n : @moonresilient.Node = { a, b: 0.0, lo: 0.0, hi: 1.0, demand: 0.0, }
    assert_true((Some(n.validate()) catch { _ => None }) is None)
  }
  assert_true((Some(@moonresilient.deficit([])) catch { _ => None }) is None)
  assert_true(
    (Some(@moonresilient.distance([1.0], [])) catch { _ => None }) is None,
  )
}
