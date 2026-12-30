///|
fn main {
  let frames = try! @scenes.demo(3, 6, 42)
  for f in frames {
    println(@json.to_json(f).stringify())
  }
}
