///|
/// Fletcher-16 for accidental corruption only. Sessions require a trusted LAN.
fn checksum(data : Bytes, size : Int32) -> Int32 {
  let mut a = 0
  let mut b = 0
  for i in 0..<size {
    a = (a + data[i].to_int()) % 255
    b = (b + a) % 255
  }
  (b << 8) + a
}

///|
fn pack(
  token : Int32,
  slot : Int32,
  t : Int32,
  role : Int32,
  values : Array[Double],
) -> Bytes {
  let buf = @buffer.Buffer()
  buf.write_byte(0x4d)
  buf.write_byte((0x70 + role).to_byte())
  buf.write_int_be(token)
  buf.write_byte(slot.to_byte())
  buf.write_uint16_be(t.to_uint16())
  for v in values {
    buf.write_double_be(v)
  }
  let check = checksum(buf.to_bytes(), buf.length())
  buf.write_uint16_be(check.to_uint16())
  buf.to_bytes()
}

///|
fn unpack(
  raw : Bytes,
  token : Int32,
  slot : Int32,
  t : Int32,
  role : Int32,
  n : Int32,
) -> Array[Double] {
  let size = 9 + 8 * n
  guard raw.length() == size + 2 &&
    raw[0] == 0x4d &&
    raw[1].to_int() == 0x70 + role &&
    raw[6].to_int() == slot &&
    raw[7].to_int() * 256 + raw[8].to_int() == t &&
    checksum(raw, size) == raw[size].to_int() * 256 + raw[size + 1].to_int() else {
    return []
  }
  let mut key = 0
  for i in 2..<6 {
    key = (key << 8) + raw[i].to_int()
  }
  guard key == token else { return [] }
  let out = []
  for i in 0..<n {
    let mut word = 0UL
    for j in 0..<8 {
      word = (word << 8) + raw[9 + 8 * i + j].to_uint64()
    }
    let v = word.reinterpret_as_double()
    guard v.is_finite() && v.abs() <= 100.0 else { return [] }
    out.push(v)
  }
  out
}

///|
priv struct Profile {
  mut mode : String
  mut hold : Int32
  mut samples : Int32
}

///|
let lan : Profile = { mode: "binary", hold: 0, samples: 0, }

///|
#export_name("pilotClock")
pub fn pilot_clock(mode : String) -> Unit {
  retry_init()
  lan.mode = mode
  lan.hold = 0
  lan.samples = 0
}

///|
#export_name("pilotTimeout")
pub fn pilot_timeout() -> Unit {
  if lan.mode == "guard" && retry_wait() < 250 {
    lan.hold = 128
  }
  retry_timeout()
}

///|
/// Keep the baseline estimator and backoff. Only on a measured LAN, after
/// eight clean samples, let the EWMA reduce the 250 ms lower bound.
#export_name("pilotSample")
pub fn pilot_sample(ms : Double) -> Unit {
  guard ms.is_finite() && ms >= 0.0 && ms <= 1000.0 else { return }
  retry_sample(ms)
  lan.samples += 1
  if lan.mode == "guard" {
    lan.hold = if ms > 50.0 { 128 } else { Int32::max(0, lan.hold - 1) }
  }
  if (lan.mode == "lan" || lan.mode == "guard") &&
    lan.samples >= 8 &&
    lan.hold == 0 {
    let c = retry_clock
    let limit = (c.mean + 4.0 * c.deviation).ceil().to_int()
    c.wait_ms = Int32::max(120, Int32::min(1000, limit))
  }
}

///|
#export_name("pilotFault")
pub fn pilot_fault(profile : String, round : Int32, copy : Int32) -> Int32 {
  if profile == "early" {
    if ((round == 5 || round == 30 || round == 600) && copy == 1) ||
      (round == 15 && copy <= 3) {
      return -1
    }
    if round == 25 && copy == 1 {
      return 60
    }
  }
  if profile == "burst" && (round == 200 || round == 400) && copy <= 3 {
    return -1
  }
  0
}
