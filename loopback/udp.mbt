///|
/// One endpoint per JS module, with a single uncommitted price. The second
/// endpoint acknowledges a duplicate request with its saved reply.
priv struct DatagramPeer {
  id : Int32
  node : @mr.Node
  mut round : Int32
  mut z : Double
  mut u : Double
  mut remote : Double
  mut reply : String
  mut request : String
}

///|
let endpoints : Array[DatagramPeer] = []

///|
#derive(ToJson, FromJson)
priv struct Quote {
  source : Int32
  round : Int32
  price : Double
}

///|
fn udp_node(id : Int32) -> @mr.Node {
  { a: 0.5, b: 2.0 * id.to_double(), lo: 0.0, hi: 10.0, demand: 4.0, }
}

///|
#export_name("udpInit")
pub fn udp_init(id : Int32) -> Unit {
  endpoints.clear()
  endpoints.push({
    id,
    node: udp_node(id),
    round: 0,
    z: 2.0,
    u: 0.0,
    remote: 2.0,
    reply: "",
    request: "",
  })
}

///|
fn DatagramPeer::current(self : DatagramPeer) -> Quote {
  let price = try! self.node.local_price(0.7, 1, self.z - self.u)
  { source: self.id, round: self.round + 1, price, }
}

///|
#export_name("udpOffer")
pub fn udp_offer() -> String {
  @json.to_json(endpoints[0].current()).stringify()
}

///|
/// Valid request or response yields the local pre-commit quote. Invalid
/// traffic never changes the state. A confirmation should only advance once.
#export_name("udpReceive")
pub fn udp_receive(raw : String) -> String {
  let peer = endpoints[0]
  if peer.id == 1 && raw == peer.request {
    return peer.reply
  }
  let q : Quote = @json.from_json(@json.parse(raw)) catch { _ => return "" }
  guard q.source == 1 - peer.id &&
    q.round == peer.round + 1 &&
    q.round <= 600 &&
    q.price.is_finite() &&
    q.price.abs() <= 100.0 else {
    return ""
  }
  let own = peer.current()
  let (z, u) = @mr.pair_step(peer.u, own.price, q.price)
  peer.z = z
  peer.u = u
  peer.round = q.round
  peer.remote = q.price
  peer.request = raw
  peer.reply = @json.to_json(own).stringify()
  peer.reply
}

///|
#export_name("udpResult")
pub fn udp_result() -> String {
  let peer = endpoints[0]
  let own : Quote = try! @json.from_json(@json.parse(peer.reply))
  let xs = [
    peer.node.supply(own.price),
    udp_node(1 - peer.id).supply(peer.remote),
  ]
  if peer.id == 1 {
    xs.rev_in_place()
  }
  @json.to_json(xs).stringify()
}

///|
test "UDP duplicate retries, stale frames and malformed packets are idempotent" {
  udp_init(1)
  let first = @json.to_json(Quote::{ source: 0, round: 1, price: 4.0, }).stringify()
  let answer = udp_receive(first)
  assert_true(answer != "")
  assert_eq(udp_receive(first), answer)
  assert_eq(udp_receive(answer), "")
  assert_eq(udp_receive("x"), "")
  for
    bad in [
      Quote::{ source: 0, round: 1, price: 1.0, },
      { source: 0, round: 3, price: 4.0, },
      { source: 0, round: 2, price: 1.0e8, },
    ] {
    assert_eq(udp_receive(@json.to_json(bad).stringify()), "")
  }
  assert_eq(endpoints[0].round, 1)
  assert_true(
    udp_receive(
      @json.to_json(Quote::{ source: 0, round: 2, price: 3.0, }).stringify(),
    ) !=
    "",
  )
  assert_eq(udp_receive(first), "")
  assert_eq(endpoints[0].round, 2)
}
