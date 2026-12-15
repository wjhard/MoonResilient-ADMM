///|
fn main {
  let frames = try! @scenes.demo(1, 8, 42)
  for f in frames {
    println(@json.to_json(f).stringify())
  }
}
