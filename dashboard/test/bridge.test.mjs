import test from 'node:test'
import assert from 'node:assert/strict'
import { createRun } from '../simulation.js'
import { defaults, allocation } from '../metrics.js'

function advance(r, count) {
  for (let i = 0; i < count; i++) r.advance()
  return r.frames.at(-1)
}

test('a JS session follows two MoonBit solvers on the same seeded channel', () => {
  const r = createRun(defaults)
  const f = advance(r, defaults.steps)
  assert.equal(f.converged, true)
  assert.equal(f.standard.converged, true)
  assert.equal(f.standard.sent, 2 * defaults.steps * defaults.n)
  assert.ok(f.sent < f.standard.sent)
  assert.ok(f.lost > 0)
  assert.ok(Math.abs(allocation(f) - f.demand) < 0.001)
  assert.ok(f.gap < 0.01)
  assert.ok(f.nodes.every((n) => n.x >= n.lo && n.x <= n.hi))
  assert.deepEqual(f, r.advance())
  assert.throws(() => r.inject(3, 0, 1))
  const replay = createRun(defaults)
  assert.deepEqual(advance(replay, defaults.steps), f)
})

test('edge overload and industrial quarantine remain visible across the JS boundary', () => {
  const rack = createRun({ ...defaults, scene: 1, n: 8, loss: 0 })
  const cut = rack.inject(4, 0)
  assert.equal(cut.nodes[0].online, false)
  assert.ok(cut.shortage >= 5)
  assert.equal(cut.converged, false)
  const cell = createRun({ ...defaults, scene: 2, n: 10, loss: 0, steps: 600 })
  const fault = cell.inject(5, 0)
  assert.ok(fault.nodes[0].trust < 0.5)
  assert.ok(fault.events.some((e) => e.includes('invalid report')))
  assert.equal(cell.inject(7).mode, 'Autonomous')
  cell.inject(0)
  const final = advance(cell, 597)
  assert.equal(final.mode, 'Global')
  assert.equal(final.converged, true)
  assert.equal(final.nodes[0].trust, 1)
})

test('seed, policy and targeted link faults affect delivered data, including after JSON export', () => {
  const cfg = { ...defaults, loss: 0, threshold: 0.4 }
  const r = createRun(cfg)
  r.inject(1, 0, 1, 5)
  assert.ok(advance(r, 30).latency > 0)
  r.inject(2, 1, 2, 1)
  const dropped = advance(r, 25)
  assert.ok(dropped.lost > 0)
  assert.equal(dropped.edges[1].quality, 0)
  const broken = r.inject(3, 2, 3)
  assert.equal(broken.edges[2].up, false)
  assert.equal(broken.standard.edges[2].up, false)
  assert.equal(r.inject(6).mode, 'Local')
  const data = JSON.parse(JSON.stringify(r))
  assert.equal(data.frames.length, r.frames.at(-1).step + 1)
  assert.equal(data.injections[1].afterStep, 31)
  const replay = createRun(data.config)
  for (const input of data.injections) {
    advance(replay, input.afterStep - replay.frames.at(-1).step)
    replay.inject(input.kind, input.a, input.b, input.value)
  }
  assert.deepEqual(replay.frames, data.frames)
})
