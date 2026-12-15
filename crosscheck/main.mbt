///|
#derive(ToJson)
priv struct Comparison {
  nodes : Array[@mr.Node]
  edges : Array[@mr.Edge]
  cfg : @mr.Config
  trace : Array[Array[Double]]
  frame : @mr.Frame
  reference : @verification.Solution
}

///|
/// Independent input transcription for the five controllable nodes in
/// AdapVPP vpp_config.m. No allocation or reference result is read here.
fn main {
  let nodes : Array[@mr.Node] = [
    { a: 0.018, b: 1.45, lo: 0.0, hi: 50.0, demand: 30.0, },
    { a: 0.023, b: 1.55, lo: 0.0, hi: 40.0, demand: 30.0, },
    { a: 0.014, b: 1.15, lo: 0.0, hi: 60.0, demand: 30.0, },
    { a: 0.017, b: 1.25, lo: 0.0, hi: 55.0, demand: 30.0, },
    { a: 0.050, b: 2.00, lo: -30.0, hi: 30.0, demand: 30.0, },
  ]
  let edges : Array[@mr.Edge] = [
    { a: 0, b: 1, },
    { a: 1, b: 2, },
    { a: 0, b: 3, },
    { a: 2, b: 3, },
    { a: 2, b: 4, },
    { a: 3, b: 4, },
  ]
  let cfg = {
    ..@mr.defaults(),
    algorithm: @mr.Standard,
    channel: @mr.clean(),
    rho: 1.0,
    initial: 2.0,
    tolerance: 1.0e-4,
  }
  let engine = try! @mr.create(nodes, edges, config=cfg)
  let trace : Array[Array[Double]] = []
  for _ in 0..<400 {
    let f = try! engine.run(1)
    trace.push(f.nodes.map(n => n.x))
  }
  let frame = engine.frame()
  let reference = try! @verification.solve(nodes)
  println(
    @json.to_json(Comparison::{ nodes, edges, cfg, trace, frame, reference, }).stringify(),
  )
}
