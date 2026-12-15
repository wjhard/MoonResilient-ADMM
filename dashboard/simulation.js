import { reset, tick, fault } from './engine.js'

// Each frame is an immutable JS snapshot. History and control inputs are
// exported together so that paused sessions can be replayed in step order.
export function createRun(config) {
  const { scene, n, seed, loss, delay, threshold, heartbeat, algorithm, steps } = config
  const frames = [JSON.parse(reset(scene, n, seed, loss, delay, threshold, heartbeat, algorithm))]
  const injections = []
  function advance() {
    if (frames.at(-1).step < steps) frames.push(JSON.parse(tick()))
    return frames.at(-1)
  }
  function inject(kind, a = 0, b = 0, value = 0) {
    const afterStep = frames.at(-1).step
    if (afterStep >= steps) throw Error('已到达迭代上限，请重置实验')
    fault(kind, a, b, value)
    injections.push({ afterStep, kind, a, b, value })
    return advance()
  }
  return { config: { ...config }, frames, injections, advance, inject }
}
