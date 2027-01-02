///|
/// Three pumps, one total flow target. No hydraulic head or transit model.
fn main {
  let pump : @mr.Node = { a: 0.5, b: 0.0, lo: 0.0, hi: 10.0, demand: 4.0, }
  let farm = [pump, { ..pump, b: 2.0, }, { ..pump, b: 4.0, }]
  let high = farm.map(n => { ..n, demand: 6.0, })
  let e = try! @mr.create(farm, try! @mr.ring(3), config={
    ..@mr.defaults(),
    algorithm: Standard,
    tolerance: 1.0e-10,
  })
  for
    i, problem in [
      farm,
      high,
      [{ ..high[0], hi: 4.0, }, high[1], high[2]],
      farm,
    ] {
    if i > 0 {
      try! e.redispatch(problem)
    }
    let f = try! e.run(600, early=true)
    println(@json.to_json(f).stringify())
  }
}
