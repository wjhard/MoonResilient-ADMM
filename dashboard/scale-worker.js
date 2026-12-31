import { trial } from './budget-engine.js'
import { methods } from '../benchmarks/budget/format.mjs'

self.onmessage = ({ data: { n, channel, seed, ticks } }) => {
  for (const method of methods) {
    self.postMessage(trial(n, channel, seed, method, ticks))
  }
}
