///|
priv struct Peer {
  node : @mr.Node
  edges : Array[@mr.Edge]
  id : Int32
  z : Array[Double]
  u : Array[Double]
  mut price : Double
  mut round : Int32
  mut pending : Bool
}

///|
let peers : Array[Peer] = []

///|
/// The coordinator cuts only the first edge of the plant ring in rounds 80..159.
#export_name("links")
pub fn links(t : Int32) -> String {
  let edges = try! @mr.ring(6)
  if t >= 80 && t < 160 {
    ignore(edges.remove(0))
  }
  @json.to_json(edges).stringify()
}

///|
#export_name("init")
pub fn start_peer(id : Int32) -> Unit {
  let s = try! @sc.plant(6)
  let edges = s.edges.filter(e => e.a == id || e.b == id)
  peers.clear()
  peers.push({
    node: s.nodes[id],
    edges,
    id,
    z: [2.0, 2.0],
    u: [0.0, 0.0],
    price: 2.0,
    round: 0,
    pending: false,
  })
}

///|
fn Peer::live(self : Peer, e : @mr.Edge) -> Bool {
  !(e.a == 0 && e.b == 1 && self.round >= 80 && self.round < 160)
}

///|
#export_name("offer")
pub fn offer(t : Int32) -> String {
  let p = peers[0]
  guard !p.pending && t == p.round + 1 else { return "invalid" }
  p.round = t
  p.pending = true
  let mut sum = 0.0
  let mut degree = 0
  for k, e in p.edges {
    if p.live(e) {
      sum += p.z[k] - p.u[k]
      degree += 1
    } else {
      p.z[k] = 2.0
      p.u[k] = 0.0
    }
  }
  p.price = try! p.node.local_price(0.7, degree, sum)
  @json.to_json([p.price, p.node.supply(p.price)]).stringify()
}

///|
#derive(FromJson)
priv struct Offer {
  source : Int32
  price : Double
}

///|
#export_name("commit")
pub fn commit(t : Int32, data : String) -> Bool {
  let p = peers[0]
  guard p.pending && t == p.round else { return false }
  let incoming : Array[Offer] = @json.from_json(@json.parse(data)) catch {
    _ => return false
  }
  let active = p.edges.filter(e => p.live(e))
  guard active.length() == incoming.length() else { return false }
  // Validate the entire neighborhood before committing any pair.
  for k, e in active {
    let id = if e.a == p.id { e.b } else { e.a }
    if incoming[k].source != id || !incoming[k].price.is_finite() {
      return false
    }
  }
  let mut j = 0
  for k, e in p.edges {
    if p.live(e) {
      let (z, u) = @mr.pair_step(p.u[k], p.price, incoming[j].price)
      p.z[k] = z
      p.u[k] = u
      j += 1
    }
  }
  p.pending = false
  true
}

///|
test "reject stale, duplicate, missing and misrouted peer messages atomically" {
  start_peer(0)
  ignore(offer(1))
  let input = "[{\"source\":1,\"price\":3},{\"source\":5,\"price\":2}]"
  assert_false(commit(0, input))
  assert_false(commit(1, "[]"))
  assert_false(
    commit(1, "[{\"source\":1,\"price\":3},{\"source\":1,\"price\":2}]"),
  )
  assert_eq(peers[0].z, [2.0, 2.0])
  assert_true(commit(1, input))
  assert_false(commit(1, input))
}
