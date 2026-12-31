import { stability } from './budget-engine.js'
import { scaleMethods } from '../benchmarks/budget/format.mjs'

self.onmessage = ({ data: { n, channel, seed, ticks } }) => {
  for (const method of scaleMethods) {
    self.postMessage(stability(n, channel, seed, method, ticks))
  }
}
