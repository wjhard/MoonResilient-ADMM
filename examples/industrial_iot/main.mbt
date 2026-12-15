///|
fn main {
  let frames = try! @scenes.demo(2, 10, 42)
  for f in frames {
    println(@json.to_json(f).stringify())
  }
}
