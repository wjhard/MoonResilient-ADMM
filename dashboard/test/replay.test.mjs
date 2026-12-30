import test from 'node:test'
import assert from 'node:assert/strict'
import { createRun, replay, report, recovery } from '../simulation.js'
import { defaults } from '../metrics.js'

test('all eight presets expose the independent KKT diagnostic and survive replay', () => {
  for (let scene = 0; scene < 8; scene++) {
    const r = createRun({ ...defaults, scene, steps: 600, loss: 0 })
    r.inject(7)
    assert.equal(r.frames.at(-1).mode, 'Autonomous')
    r.inject(0)
    for (let t = 2; t < 600; t++) r.advance()
    const f = r.frames.at(-1)
    assert.ok(f.kkt <= 0.001 && f.converged, 'scene ' + scene + ' KKT ' + f.kkt)
    assert.ok(recovery(r).sustained >= recovery(r).first)
    assert.match(report(r), /持续收敛/)
    const data = JSON.parse(JSON.stringify(r))
    data.frames[5].nodes[1].x = 999999
    assert.deepEqual(replay(data).frames, r.frames)
  }
})
test('reject invalid dimensions, inputs, edge references and nonmonotone histories', () => {
  const config = { ...defaults }
  for (const input of [
    { config: { ...config, n: 500 } },
    { config: { ...config, steps: 10000000 } },
    { config: { ...config, loss: NaN } },
    { config, injections: [{ afterStep: 1, kind: 3, a: 1, b: 4 }] },
    {
      config,
      injections: [
        { afterStep: 1, kind: 3, a: 0, b: 1 },
        { afterStep: 1, kind: 0 },
      ],
    },
    { config, injections: [{ afterStep: 1, kind: 9 }] },
    { config, injections: [{ afterStep: 1, kind: 2, a: 0, b: 1, value: 10 }] },
    { config: { ...config, scene: 8 } },
  ])
    assert.throws(() => replay(input))
})
test('custom topology and signed bounds with a hidden component shortage', () => {
  const node = { a: 0.3, b: 1, lo: 0, hi: 4, demand: 6 }
  const model = {
    nodes: [node, node, { ...node, hi: 10, demand: 1 }, { ...node, hi: 10, demand: 1 }],
    edges: [
      { a: 0, b: 1 },
      { a: 2, b: 3 },
      { a: 1, b: 2 },
    ],
  }
  const r = replay(model)
  const f = r.inject(3, 1, 2)
  assert.equal(f.shortage, 4)
  assert.equal(f.mode, 'Local')
  assert.deepEqual(replay({ config: r.config, untilStep: 1, injections: r.injections }).frames, r.frames)
  assert.throws(() => replay({ ...model, edges: [...model.edges, model.edges[0]] }))
  assert.throws(() => replay({ ...model, nodes: [node, node, node, node] }))
})
test('old burst recipe keeps direct-only delivery, relay copies count toward cost', () => {
  const config = { ...defaults, burst: true, seed: 24280663, steps: 600, loss: 0.01 }
  delete config.relay
  const old = replay({ config }).frames.at(-1)
  const current = replay({ config: { ...config, relay: true } })
  const f = current.frames.at(-1)
  assert.equal(old.blocked, 1)
  assert.equal(old.relay_hops, 0)
  assert.ok(!old.converged && f.converged && f.kkt <= 0.001)
  assert.ok(f.relayed > 0 && f.relay_hops > f.relayed)
  assert.ok(f.sent >= f.relay_hops && f.sent < f.standard.sent)
  assert.match(report(current), /中继逐跳发送/)
  assert.throws(() => replay({ config: { ...config, relay: 'false' } }))
})
test('burst channel uses the selected seed and compact command history', () => {
  const r = createRun({ ...defaults, burst: true, loss: 0.01 })
  for (let i = 0; i < 50; i++) r.advance()
  assert.ok(r.frames.at(-1).lost > 0)
  assert.deepEqual(replay({ config: r.config, untilStep: 50 }).frames, r.frames)
})
