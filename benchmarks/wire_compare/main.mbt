///|
/// Synthetic two-node control only. Disabling an edge for three simulation
/// ticks is different from delaying acknowledgments on the field connection.
#derive(ToJson)
struct ReferenceRun {
  channel : String
  algorithm : @mr.Algorithm
  sent : Int32
  received : Int32
  allocation : Array[Double]
  max_error : Double
  stable_from : Int32
  switches : Int32
  ticks : Int32
}

///|
fn main {
  let node : @mr.Node = { a: 0.5, b: 0.0, lo: 0.0, hi: 10.0, demand: 4.0, }
  let edges = try! @mr.ring(2)
  for channel in ["clean", "two_edge_outages"] {
    for algorithm in [@mr.Standard, Event, Adaptive] {
      let engine = try! @mr.create([node, { ..node, b: 2.0, }], edges, config={
        ..@mr.defaults(),
        algorithm,
      })
      let mut stable_from = 1
      let mut max_error = 0.0
      for t in 1..<=600 {
        if channel == "two_edge_outages" {
          if t == 200 || t == 400 {
            try! engine.configure(edges[0], @mr.clean(), enabled=false)
          } else if t == 203 || t == 403 {
            try! engine.configure(edges[0], @mr.clean(), enabled=true)
          }
        }
        try! engine.step()
        let f = engine.frame()
        max_error = Double::max(
          (f.nodes[0].x - 5.0).abs(),
          (f.nodes[1].x - 3.0).abs(),
        )
        if max_error >= 1.0e-9 {
          stable_from = t + 1
        }
      }
      let f = engine.frame()
      let result : ReferenceRun = {
        channel,
        algorithm,
        sent: f.sent,
        received: f.received,
        allocation: f.nodes.map(n => n.x),
        max_error,
        stable_from,
        switches: f.switches,
        ticks: f.step,
      }
      println(@json.to_json(result).stringify())
    }
  }
}
