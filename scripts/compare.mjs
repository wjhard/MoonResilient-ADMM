import assert from 'node:assert/strict'
import {execFileSync} from 'node:child_process'
import {readFileSync, writeFileSync} from 'node:fs'
import {fileURLToPath} from 'node:url'

const cwd = fileURLToPath(new URL('../', import.meta.url))
const data = name => new URL('../results/matlab/' + name, import.meta.url)
const matlab = JSON.parse(readFileSync(data('crosscheck.json'), 'utf8'))
const [header, ...rows] = readFileSync(data('standard.csv'), 'utf8').trim().split(/\r?\n/)
const baseline = matlab.runs[0]
assert.equal(header, 'step,PV1,PV2,Wind3,Wind4,BESS5')
assert.equal(baseline.method, 'standard')
assert.equal(baseline.diagnostics.converged, true)
assert.equal(baseline.diagnostics.uses_centralized_reference, false)
assert.equal(rows.length, baseline.k)
assert.ok(rows.length > 0)

function maxError(x, y) {
  assert.equal(x.length, 5)
  assert.equal(y.length, 5)
  return Math.max(...x.map((v, i) => {
    assert.ok(Number.isFinite(v) && Number.isFinite(y[i]))
    return Math.abs(v - y[i])
  }))
}

function compare(target) {
  const output = execFileSync('moon', ['run', 'crosscheck', '--target', target], {cwd, encoding:'utf8'})
  const {nodes, edges, cfg, trace, frame, reference} = JSON.parse(output)
  const m = matlab.cfg
  assert.equal(nodes.length, 5)
  nodes.forEach((n,i) => assert.deepEqual(n, {
    a:m.cost_a[i], b:m.cost_b[i], lo:m.P_min[i], hi:m.P_max[i], demand:matlab.demand_MW/5,
  }))
  const adjacency = nodes.map(() => nodes.map(() => 0))
  for (const {a,b} of edges) adjacency[a][b] = adjacency[b][a] = 1
  assert.deepEqual(adjacency, m.adj)
  assert.equal(cfg.rho, m.rho)
  assert.equal(cfg.initial, m.admm_lambda_init)
  assert.equal(cfg.algorithm, 'Standard')
  assert.equal(cfg.channel.loss, baseline.scenario.loss)
  assert.equal(cfg.channel.delay, baseline.scenario.delay)
  assert.ok(trace.length >= rows.length)
  assert.equal(frame.converged, true)
  assert.equal(frame.step, trace.length)
  assert.equal(frame.sent, edges.length * 2 * trace.length)
  assert.equal(frame.received, frame.sent)
  assert.deepEqual(frame.nodes.map(n => n.x), trace.at(-1))
  const errors = rows.map((row,i) => {
    const [k,...x] = row.split(',').map(Number)
    assert.equal(k, i+1)
    if (k === rows.length) assert.ok(maxError(x, baseline.x) < 1e-9)
    return maxError(trace[i], x)
  })
  const trajectoryMaxMW = Math.max(...errors)
  const referenceMaxMW = maxError(reference.x,matlab.reference.x)
  const costGap = Math.abs(reference.cost-matlab.reference.cost)
  const finalMaxMW = maxError(trace.at(-1), matlab.reference.x)
  assert.ok(trajectoryMaxMW < 1e-9, 'distributed trajectories differ')
  assert.ok(referenceMaxMW < 1e-9 && costGap < 1e-9 && reference.kkt < 1e-9)
  assert.ok(finalMaxMW < 1e-4 && frame.balance < 1e-4)
  return {target, trajectoryMaxMW, referenceMaxMW, costGap, finalMaxMW,
    finalStep:frame.step, balanceMW:frame.balance, kkt:reference.kkt}
}

const targets = process.argv.slice(2).filter(s => s !== '--save')
if (!targets.length) targets.push('js', 'wasm', 'wasm-gc')
const results = targets.map(compare)
const summary = {utc:new Date().toISOString(), source:matlab.source,
  matlabUTC:matlab.utc, steps:rows.length, comparedValues:5*rows.length, results}
console.table(results)
if (process.argv.includes('--save')) {
  writeFileSync(data('comparison.json'), JSON.stringify(summary,null,2)+'\n')
}
