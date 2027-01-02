import assert from 'node:assert/strict'
import test from 'node:test'
import * as sim from '../simulation.js'
import { defaults } from '../metrics.js'

const run = (n) => sim.createRun({ ...defaults, n, loss: 0 })
const advance = (r, n) => {
  for (let i = 0; i < n; i++) r.advance()
  return r.frames.at(-1)
}

test('independent sessions survive interleaving and rejected imports', () => {
  const a = run(6),
    b = run(10)
  assert.equal(a.advance().nodes.length, 6)
  assert.equal(b.advance().step, 1)
  a.inject(4, 0)
  assert.throws(() => sim.replay({ config: defaults, injections: [{ afterStep: 3, kind: 42 }] }))
  assert.deepEqual(advance(b, 3), advance(run(10), 4))
  assert.equal(a.advance().nodes[0].online, false)
})

test('a delayed lossy edge retains both overrides, even with reversed endpoints', () => {
  const a = run(6)
  a.inject(2, 0, 1, 1)
  a.inject(1, 1, 0, 2)
  assert.equal(advance(a, 30).edges[0].quality, 0)
  assert.deepEqual(sim.replay(sim.recipe(a)).frames, a.frames)
  a.inject(0)
  assert.equal(advance(a, 30).edges[0].quality, 1)
})

test('0.3.0 counterexample distinguishes engine and independent checks', () => {
  const config = {
    scene: 2,
    n: 33,
    steps: 561,
    seed: 42,
    loss: 0,
    burst: false,
    relay: true,
    delay: 0,
    threshold: 0.02,
    heartbeat: 5,
    algorithm: 2,
  }
  const r = sim.replay({ config })
  const f = r.frames.at(-1)
  assert.ok(f.converged && f.kkt > 0.001)
  assert.equal(f.verified, false)
  assert.match(sim.report(r), /联合验收 未通过/)
  assert.deepEqual(sim.replay(sim.recipe(r)).frames, r.frames)
})

test('compact fallback counts actual UTF-8 bytes, preserves commands and engine version', () => {
  const r = run(6)
  r.inject(4, 1)
  const small = sim.exportRun(r, 1024)
  assert.equal(small.compact, true)
  const cmd = JSON.parse(small.text)
  assert.ok(!cmd.frames && cmd.version === r.version && cmd.schema === 1)
  assert.deepEqual(sim.replay(cmd).frames, r.frames)
  assert.throws(() => sim.replay({ ...cmd, schema: 2 }))
  assert.throws(() => sim.replay({ ...cmd, version: '9.9.9' }))
  assert.equal(sim.exportRun(r).compact, false)
})

test('100-node factory has a usable recommended starting point', () => {
  const r = sim.createRun({ ...defaults, n: 100, scene: 2, steps: 600, loss: 0 })
  const f = advance(r, 600)
  assert.ok(f.converged && f.kkt <= 0.001, String(f.kkt))
})

test('legacy replacement, modern composition and restoration stay reproducible', () => {
  const c = { ...defaults, loss: 0 }
  delete c.stack
  delete c.profile
  const old = sim.replay({
    config: c,
    injections: [
      { afterStep: 0, kind: 2, a: 0, b: 1, value: 1 },
      { afterStep: 1, kind: 1, a: 1, b: 0, value: 1 },
    ],
    untilStep: 40,
  })
  assert.equal(old.frames.at(-1).edges[0].quality, 1)
  const now = run(6)
  now.inject(3, 0, 1)
  assert.equal(now.inject(1, 0, 1, 2).edges[0].up, false)
  assert.equal(now.inject(0).edges[0].up, true)
  assert.deepEqual(sim.replay(sim.recipe(old)).frames, old.frames)
})

test('100-node comparison uses the selected graph for both controllers', () => {
  for (const profile of [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]) {
    const r = sim.createRun({
      ...defaults,
      n: 100,
      profile,
      burst: true,
      loss: 0.01,
      delay: 4,
      seed: 554331009,
    })
    const f = advance(r, 20)
    assert.equal(f.edges.length, profile < 3 ? 100 : profile < 6 || profile === 9 ? 200 : 300)
    assert.equal(f.relay_budget, profile < 5 ? -1 : profile === 5 ? 200 : profile === 9 ? 50 : 100)
    assert.equal(f.edges.length, f.standard.edges.length)
    assert.equal(f.relaxation, profile === 2 ? 1.3 : 1)
    assert.equal(f.relative_saving, 1 - f.sent / f.standard.sent)
    assert.deepEqual(sim.replay(sim.recipe(r)).frames.at(-1), f)
  }
  assert.throws(() => sim.createRun({ ...defaults, profile: 4, scene: 2 }))
})

test('sustained windows distinguish first success from a later dropout', () => {
  const frames = Array.from({ length: 35 }, (_, step) => ({ step, verified: step !== 0 && step !== 32 }))
  const stats = sim.historyStats(frames)
  assert.equal(stats.first.step, 1)
  assert.equal(stats.stable.step, 30)
  assert.equal(stats.streak, 2)
  assert.equal(stats.drops, 1)
})

test('0.4 replay accepts only profiles present in that engine', () => {
  const r = run(6)
  const old = { ...sim.recipe(r), version: '0.4.0' }
  assert.deepEqual(sim.replay(old).frames, r.frames)
  assert.throws(() => sim.replay({ ...old, config: { ...old.config, n: 100, profile: 7 } }))
})

test('report identifies bounded relaying on independent losses', () => {
  const r = sim.createRun({ ...defaults, profile: 5, n: 100, loss: 0.55, delay: 4, burst: false })
  const f = advance(r, 25)
  assert.ok(f.relay_hops > 0)
  assert.match(sim.report(r), /备用中继 启用/)
})

test('0.5.0 replay and the original 200-edge low-budget deadline', () => {
  const base = sim.recipe(run(6))
  const prior = { ...base, version: '0.5.0', config: { ...base.config, n: 100, profile: 8 } }
  assert.equal(sim.replay(prior).frames[0].edges.length, 300)
  assert.throws(() => sim.replay({ ...prior, config: { ...prior.config, profile: 9 } }))
  const r = sim.createRun({
    ...defaults,
    profile: 9,
    n: 100,
    burst: true,
    loss: 0.01,
    delay: 4,
    seed: 554331009,
  })
  const end = advance(r, 600)
  assert.ok(end.sent <= 270000)
  assert.equal(end.edges.length, 200)
  assert.equal(end.relay_budget, 50)
  assert.ok(r.frames.every((f, i) => !i || f.relay_hops - r.frames[i - 1].relay_hops <= 50))
})

test('rerouting keeps the Cascade edge budget and reports stale retries separately', () => {
  const r = sim.createRun({
    ...defaults,
    profile: 10,
    n: 100,
    loss: 0.01,
    delay: 4,
    burst: true,
    seed: 712711009,
  })
  const f = advance(r, 600)
  assert.equal(f.edges.length, 300)
  assert.ok(f.relay_bypasses > 0 && f.relay_bypasses <= f.relay_reused)
  assert.ok(f.relay_pruned > 0 && f.relay_pruned <= f.relay_superseded)
  assert.ok(r.frames.every((f, i) => !i || f.relay_hops - r.frames[i - 1].relay_hops <= 100))
  assert.match(sim.report(r), /末跳绕行启动/)
  const old = { ...sim.recipe(r), version: '0.5.1', untilStep: 1 }
  assert.deepEqual(sim.replay({...old,version:'0.6.0'}).frames[1],r.frames[1])
  assert.throws(() => sim.replay(old))
  assert.equal(sim.replay({ ...old, config: { ...old.config, profile: 9 } }).frames[1].relay_budget, 50)
})
