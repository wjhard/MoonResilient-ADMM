///|
/// Construct coefficients from a known price of 3, including lower-bound,
/// upper-bound, fixed and interior cases. Demand rotates between neighbors.
/// This solution follows from KKT before either implementation runs.
test "independent active-set solutions on rings, paths and stars" {
  for n in [3, 5, 8] {
    let expected = Array::makei(n, i => (i - 2).to_double() * 0.5)
    let nodes = Array::makei(n, fn(i) {
      let x = expected[i]
      let a = 0.25 * (1 + i % 3).to_double()
      let (lo, hi, offset) = match i % 5 {
        1 => (x, x + 4.0, 1.0)
        2 => (x - 4.0, x, -1.0)
        3 => (x, x, 2.0)
        _ => (x - 4.0, x + 4.0, 0.0)
      }
      @mr.Node::{
        a,
        b: 3.0 - 2.0 * a * x + offset,
        lo,
        hi,
        demand: expected[(i + 1) % n],
      }
    })
    let ring = @mr.ring(n)
    let chain = ring.copy()
    ignore(chain.pop())
    let star = Array::makei(n - 1, i => @mr.Edge::{ a: 0, b: i + 1, })
    for edges in [ring, chain, star] {
      for algorithm in [@mr.Standard, Event, Adaptive] {
        let config = { ..@mr.defaults(), algorithm, tolerance: 1.0e-6, }
        let e = @mr.create(nodes, edges, config~)
        let f = e.run(4000)
        let xs = f.nodes.map(n => n.x)
        assert_true(f.converged)
        assert_true(@mr.distance(xs, expected) < 1.0e-5)
        assert_true(kkt(nodes, xs, 3.0) < 1.0e-5)
      }
    }
    let reference = solve(nodes)
    assert_true(@mr.distance(reference.x, expected) < 1.0e-10)
    assert_true((reference.price - 3.0).abs() < 1.0e-10)
  }
}
