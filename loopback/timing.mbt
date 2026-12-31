///|
/// One stop-and-wait sender per module. All durations are milliseconds.
priv struct RetryClock {
  mut mean : Double
  mut deviation : Double
  mut wait_ms : Int32
}

///|
let retry_clock : RetryClock = { mean: -1.0, deviation: 0.0, wait_ms: 500, }

///|
#export_name("retryInit")
pub fn retry_init() -> Unit {
  retry_clock.mean = -1.0
  retry_clock.deviation = 0.0
  retry_clock.wait_ms = 500
}

///|
#export_name("retryWait")
pub fn retry_wait() -> Int32 {
  retry_clock.wait_ms
}

///|
/// Only feed unambiguous first-attempt RTTs. Update deviation before mean.
/// The 250–1000 ms clamp is an experiment setting for this LAN kit.
#export_name("retrySample")
pub fn retry_sample(ms : Double) -> Unit {
  if !ms.is_finite() || ms < 0.0 || ms > 1000.0 {
    return
  }
  let c = retry_clock
  if c.mean < 0.0 {
    c.mean = ms
    c.deviation = ms / 2.0
  } else {
    c.deviation = 0.75 * c.deviation + 0.25 * (ms - c.mean).abs()
    c.mean = 0.875 * c.mean + 0.125 * ms
  }
  c.wait_ms = Int32::max(
    250,
    Int32::min(1000, (c.mean + 4.0 * c.deviation).ceil().to_int()),
  )
}

///|
#export_name("retryTimeout")
pub fn retry_timeout() -> Unit {
  retry_clock.wait_ms = Int32::min(1000, 2 * retry_clock.wait_ms)
}

///|
test "LAN retry timer bounds, deviation ordering and backoff" {
  retry_init()
  assert_eq(retry_wait(), 500)
  retry_sample(100.0)
  assert_eq(retry_wait(), 300)
  retry_sample(200.0)
  assert_eq(retry_wait(), 363)
  retry_timeout()
  assert_eq(retry_wait(), 726)
  retry_timeout()
  retry_timeout()
  assert_eq(retry_wait(), 1000)
  retry_init()
  retry_sample(-1.0)
  retry_sample(0.0 / 0.0)
  assert_eq(retry_wait(), 500)
  retry_sample(4.0)
  assert_eq(retry_wait(), 250)
}
