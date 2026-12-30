///|
#derive(ToJson)
pub(all) struct Scene {
  nodes : Array[@mr.Node]
  edges : Array[@mr.Edge]
  unit : String
}

///|
/// One hour, 40 kWh battery, unit efficiency, SOC 55% within [20%,90%].
pub fn plant(n : Int32) -> Scene raise @mr.Invalid {
  if n < 4 {
    raise @mr.Input("plant needs at least four sites")
  }
  let nodes : Array[@mr.Node] = Array::makei(n, fn(i) {
    let shift = (i % 4).to_double()
    match i % 3 {
      0 => { a: 0.08, b: 0.4, lo: 0.0, hi: 18.0 + shift, demand: 16.0, }
      1 => { a: 0.06, b: 0.65, lo: 0.0, hi: 25.0 - shift, demand: 9.0, }
      _ => { a: 0.15, b: 2.5, lo: -14.0, hi: 14.0, demand: 7.0, }
    }
  })
  { nodes, edges: @mr.ring(n), unit: "kW", }
}

///|
/// Fractional CPU capacity. Each rack connects to the dispatcher and its adjacent rack.
pub fn compute(n : Int32) -> Scene raise @mr.Invalid {
  if n < 4 {
    raise @mr.Input("edge needs at least four sites")
  }
  let nodes : Array[@mr.Node] = Array::makei(n, fn(i) {
    let k = (i % 5).to_double()
    {
      a: 0.18 + 0.03 * k,
      b: 0.5 + 0.1 * k,
      lo: 0.0,
      hi: 8.0 + 3.0 * k,
      demand: if i % 4 == 0 {
        13.0
      } else {
        4.0 + k
      },
    }
  })
  let edges = @mr.ring(n)
  for i in 2..<(n - 1) {
    edges.push({ a: 0, b: i, })
  }
  { nodes, edges, unit: "vCPU", }
}

///|
/// Reserved telemetry floors and a chain of access points.
pub fn factory(n : Int32) -> Scene raise @mr.Invalid {
  if n < 4 {
    raise @mr.Input("factory needs at least four cells")
  }
  let nodes : Array[@mr.Node] = Array::makei(n, fn(i) {
    if i % 2 == 0 {
      { a: 0.25, b: 0.6, lo: 2.0, hi: 5.0, demand: 7.0, }
    } else {
      { a: 0.12, b: 1.0, lo: 1.0, hi: 12.0, demand: 3.0, }
    }
  })
  let edges = @mr.ring(n)
  ignore(edges.pop())
  { nodes, edges, unit: "Mbps", }
}

///|
pub fn scene(id : Int32, n : Int32) -> Scene raise @mr.Invalid {
  match id {
    0 => plant(n)
    1 => compute(n)
    2 => factory(n)
    3 => charging(n)
    4 => {
      if n < 4 {
        raise @mr.Input("storage needs at least four batteries")
      }
      storage(
        Array::makei(n, i => 4.0 + 4.0 * (i % 4).to_double()),
        n.to_double() * 1.5,
      )
    }
    5 => campus(n)
    6 => cloud(n)
    7 => aerial(n)
    _ => raise @mr.Input("unknown scene")
  }
}

///|
pub fn Scene::cut(
  self : Scene,
  e : @mr.Engine,
  all~ : Bool,
) -> Unit raise @mr.Invalid {
  let half = self.nodes.length() / 2
  for link in self.edges {
    if all || (link.a < half) != (link.b < half) {
      e.configure(link, @mr.clean(), enabled=false)
    }
  }
}

///|
/// Demonstration schedules operate on the channel only. Signals are computed by the engine.
pub fn demo(
  id : Int32,
  n : Int32,
  seed : Int32,
) -> Array[@mr.Frame] raise @mr.Invalid {
  let s = scene(id, n)
  let config = s.recommended(id, { ..@mr.defaults(), seed, })
  let e = @mr.create(s.nodes, s.edges, config~)
  let frames = []
  for t in 1..<=600 {
    match (id, t) {
      (0, 61) =>
        for edge in s.edges {
          e.configure(edge, { ..@mr.clean(), loss: 0.12, delay: 1, })
        }
      (0, 101) =>
        for edge in s.edges {
          e.configure(edge, {
            ..@mr.clean(),
            loss: 0.6,
            good_bad: 0.3,
            bad_good: 0.2,
            delay: 3,
          })
        }
      (0, 141) => s.cut(e, all=false)
      (0, 181) => s.cut(e, all=true)
      (1, 41) =>
        e.configure(s.edges[0], { ..@mr.clean(), delay: 5, loss: 0.35, })
      (1, 81) => e.set_online(0, false)
      (1, 141) => e.set_online(0, true)
      (2, 31) =>
        e.configure(s.edges[1], {
          ..@mr.clean(),
          good_bad: 0.45,
          bad_good: 0.08,
          delay: 3,
        })
      (2, 71) => s.cut(e, all=false)
      (2, 101) => e.report(0, s.nodes[0].hi + 1.0)
      (2, 141) => s.cut(e, all=true)
      (3, 61) =>
        e.configure(s.edges[1], { ..@mr.clean(), loss: 0.85, delay: 3, })
      (3, 81) => s.cut(e, all=false)
      (4, 81) => e.set_online(1, false)
      (5, 81) => e.set_online(0, false)
      (6, 81) => e.report(0, s.nodes[0].hi + 1.0)
      (7, 81) => s.cut(e, all=true)
      (_, 201) => e.restore()
      _ => ()
    }
    frames.push(e.run(1))
  }
  frames
}
