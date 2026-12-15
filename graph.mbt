///|
#derive(Eq, Debug, ToJson)
pub(all) struct Edge {
  a : Int32
  b : Int32
}

///|
/// Validate a simple undirected graph and label each connected component by its lowest id.
pub fn components(
  count : Int32,
  edges : Array[Edge],
) -> Array[Int32] raise Invalid {
  if count < 0 {
    raise Input("negative graph size")
  }
  let adj : Array[Array[Int32]] = Array::makei(count, _ => [])
  let seen : Map[(Int32, Int32), Bool] = Map([])
  for e in edges {
    let a = Int32::min(e.a, e.b)
    let b = Int32::max(e.a, e.b)
    if a < 0 || b >= count || a == b || seen.contains((a, b)) {
      raise Input("invalid or duplicate edge")
    }
    seen[(a, b)] = true
    adj[a].push(b)
    adj[b].push(a)
  }
  let ids = Array::make(count, -1)
  for i in 0..<count {
    if ids[i] >= 0 {
      continue
    }
    ids[i] = i
    let stack = [i]
    while stack.pop() is Some(k) {
      for j in adj[k] {
        if ids[j] < 0 {
          ids[j] = i
          stack.push(j)
        }
      }
    }
  }
  ids
}

///|
pub fn ring(count : Int32) -> Array[Edge] raise Invalid {
  if count < 0 {
    raise Input("negative graph size")
  }
  let edges : Array[Edge] = []
  for i in 1..<count {
    edges.push({ a: i - 1, b: i, })
  }
  if count > 2 {
    edges.push({ a: count - 1, b: 0, })
  }
  edges
}
