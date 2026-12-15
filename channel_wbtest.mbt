///|
test "Gilbert Elliott transition and sliding quality" {
  let w = wire(0)
  let c = { ..clean(), good_bad: 1.0, bad_good: 0.0, }
  for i in 1..<=24 {
    w.advance(c, i, true)
    assert_true(w.bad && w.drop)
  }
  assert_true(w.quality < 1.0e-8)
  w.advance(clean(), 25, true)
  assert_true(!w.bad && !w.drop && w.quality > 0.04)
}

///|
test "reproducible delay and loss" {
  let a = wire(31)
  let b = wire(31)
  let c = { ..clean(), loss: 0.3, delay: 4, }
  let mut dropped = 0
  for i in 0..<1000 {
    a.advance(c, i, true)
    b.advance(c, i, true)
    assert_true(a.lag == b.lag && a.lag <= 4 && a.drop == b.drop)
    if a.drop {
      dropped += 1
    }
  }
  assert_true(dropped > 230 && dropped < 370)
  assert_true(
    (Some({ ..c, loss: 1.1, }.validate()) catch { _ => None }) is None,
  )
}
