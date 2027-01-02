///|
/// Lossless, opt-in encoding for the two-host trials. Both endpoints still
/// exchange one price per round and use udp_receive for the actual commit.
priv struct SeriesState {
  compact : Bool
  mut last_request : String
  mut last_reply : String
}

///|
let serials : Array[SeriesState] = []

///|
#export_name("seriesInit")
pub fn series_init(id : Int32, compact : Bool) -> Unit {
  udp_init(id)
  retry_init()
  serials.clear()
  serials.push({ compact, last_request: "", last_reply: "", })
}

///|
fn refresh_due(t : Int32) -> Bool {
  t <= 1 || t % @mr.policy().heartbeat == 0
}

///|
fn encode_price(full : String, last : String) -> String {
  guard serials[0].compact && last != "" else { return full }
  let q : Quote = try! @json.from_json(@json.parse(full))
  let prev : Quote = try! @json.from_json(@json.parse(last))
  if !refresh_due(q.round) && q.price == prev.price && q.round == prev.round + 1 {
    "=\{q.source}/\{q.round}"
  } else {
    full
  }
}

///|
#export_name("seriesOffer")
pub fn series_offer() -> String {
  encode_price(udp_offer(), endpoints[0].reply)
}

///|
#export_name("seriesReceive")
pub fn series_receive(raw : String) -> String {
  let p = endpoints[0]
  let session = serials[0]
  if p.id == 1 && raw == session.last_request {
    return session.last_reply
  }
  let t = p.round + 1
  let remote = 1 - p.id
  let full = if session.compact && !refresh_due(t) && raw == "=\{remote}/\{t}" {
    @json.to_json(Quote::{ source: remote, round: t, price: p.remote, }).stringify()
  } else {
    raw
  }
  let previous = p.reply
  let reply = udp_receive(full)
  guard reply != "" && p.round == t else { return "" }
  let encoded = encode_price(reply, previous)
  session.last_request = raw
  session.last_reply = encoded
  encoded
}

///|
/// Application-only response schedule. Negative means withhold this copy,
/// positive is local delay in milliseconds. No change to the retry limit.
#export_name("seriesFault")
pub fn series_fault(profile : String, t : Int32, copy : Int32) -> Int32 {
  match profile {
    "delay" if t % 25 == 0 && copy == 1 => 60
    "loss" if t % 100 == 0 && copy == 1 => -1
    "burst" if (t == 200 || t == 400) && copy <= 3 => -1
    _ => 0
  }
}

///|
test "compact frames require a cache, direction and exact next round" {
  series_init(1, true)
  assert_eq(series_receive("=0/1"), "")
  assert_eq(
    series_receive("{\"source\":0,\"round\":1,\"price\":4}") == "",
    false,
  )
  assert_eq(series_receive("=1/2"), "")
  assert_eq(series_receive("=0/3"), "")
  let r = series_receive("=0/2")
  assert_true(r != "")
  assert_eq(series_receive("=0/2"), r)
  assert_true(series_receive("=0/3") != "")
  assert_eq(series_receive("=0/2"), "")
  assert_true(series_receive("=0/4") != "")
  assert_eq(series_receive("=0/5"), "")
  assert_eq(endpoints[0].round, 4)
  series_init(1, false)
  assert_true(series_receive("{\"source\":0,\"round\":1,\"price\":4}") != "")
  assert_eq(series_receive("=0/2"), "")
}

///|
test "configured fault counts include final response and two three-copy gaps" {
  assert_eq(series_fault("clean", 600, 1), 0)
  assert_eq(series_fault("loss", 600, 1), -1)
  assert_eq(series_fault("loss", 600, 2), 0)
  assert_eq(series_fault("burst", 400, 3), -1)
  assert_eq(series_fault("burst", 400, 4), 0)
  assert_eq(series_fault("delay", 25, 1), 60)
}
