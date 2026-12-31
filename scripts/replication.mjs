// Re-run the original 0.4 combination without pooling those seeds into the new validation sets.
import assert from 'node:assert/strict'
import { execFileSync } from 'node:child_process'
import { mkdirSync, copyFileSync, readFileSync, writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { header } from '../benchmarks/budget/format.mjs'
process.chdir(fileURLToPath(new URL('../', import.meta.url)))
execFileSync('moon', ['build', 'benchmarks/budget', '--target', 'js', '--release'])
copyFileSync('_build/js/release/build/benchmarks/budget/budget.js', '_build/replication.mjs')
const { trial, studyCap } = await import('../_build/replication.mjs')
const read = (p) => readFileSync(p, 'utf8').trim().split(/\r?\n/)
const obj = (h, line) => {
  const fields = line.split(',')
  assert.equal(fields.length, h.split(',').length)
  return Object.fromEntries(h.split(',').map((key, i) => [key, fields[i]]))
}
const [h, ...lines] = read('results/v040/trials.csv')
const original = lines
  .map((line) => obj(h, line))
  .filter((a) => a.channel === 'combo' && +a.seed >= 1009 + 7919 * 70000)
const columns = [
  'seed',
  'method',
  'edges',
  'cap',
  'peak',
  'reason',
  'streak',
  'last100',
  'valid',
  'sent',
  'hops',
  'postponed',
  'resyncs',
  'blocked',
  'kkt',
]
const table = [columns.join(',')]
const groups = new Map()
for (let i = 70000; i < 70100; i++) {
  const seed = 1009 + 7919 * i
  const old = (name) => original.find((x) => +x.seed === seed && x.variant === name)
  const record = (a, name) => {
    if (+a.cap >= 0) {
      assert(+a.peak <= +a.cap)
      assert(+a.sent <= 600 * (2 * a.edges + +a.cap))
    }
    assert.equal(+a.seed, seed)
    const entry = { ...a, method: name, wasPass: old('diverse').pass600 === 'true' }
    if (!groups.has(name)) groups.set(name, [])
    groups.get(name).push(entry)
    table.push(columns.map((k) => entry[k]).join(','))
  }
  for (const name of ['shortcuts', 'diverse', 'budget', 'triangles', 'reserve', 'cascade', 'economy']) {
    const a = obj(header, trial(100, 'combo', seed, name, 600))
    if (name === 'shortcuts' || name === 'diverse') {
      const b = old(name)
      for (const k of [
        'edges',
        'sent',
        'hops',
        'accepted',
        'resyncs',
        'blocked',
        'balance',
        'primal',
        'dual',
        'kkt',
      ])
        assert.equal(a[k], b[k])
      assert.equal(a.streak, b.final_streak)
      assert.equal(a.valid, b.valid_steps)
      assert.equal(a.reason === 'pass', b.pass600 === 'true')
    }
    record(a, name)
  }
  record(obj(header, studyCap(seed, 50, true, 7)), 'shared_50_t7')
  for (const cap of [50, 100, 150, 200]) {
    for (const share of [false, true]) {
      if (!share && cap === 200) continue // the Budgeted profile above
      const a = obj(header, studyCap(seed, cap, share, 0))
      assert.equal(+a.edges, 200)
      assert.equal(+a.cap, cap)
      record(a, (share ? 'shared_' : 'direct_') + cap)
    }
  }
}
assert.equal(table.length, 1501)
const repeat = [header]
for (let i = 90000; i < 90100; i++) {
  const seed = 1009 + 7919 * i
  repeat.push(trial(100, 'combo', seed, 'economy', 600))
  for (const age of [6, 7]) {
    const line = studyCap(seed, 50, true, age).split(',')
    line[3] = 'shared_50_t' + age
    repeat.push(line.join(','))
  }
}
assert.equal(repeat.length, 301)
for (const line of repeat.slice(1)) {
  const a = obj(header, line)
  assert(+a.peak <= 50 && +a.cap === 50 && +a.sent <= 270000 && +a.edges === 200)
}
const summary = ['method,edges,cap,trials,pass,end30,end100,recovered,regressed,mean_sent,mean_postponed']
for (const [name, rows] of groups) {
  const n = (f) => rows.filter(f).length
  const mean = (k) => (rows.reduce((s, r) => s + Number(r[k]), 0) / rows.length).toFixed(2)
  assert.equal(rows.length, 100)
  summary.push(
    [
      name,
      rows[0].edges,
      rows[0].cap,
      rows.length,
      n((r) => r.reason === 'pass'),
      n((r) => +r.streak >= 30),
      n((r) => +r.streak >= 100),
      n((r) => !r.wasPass && r.reason === 'pass'),
      n((r) => r.wasPass && r.reason !== 'pass'),
      mean('sent'),
      mean('postponed'),
    ].join(','),
  )
}
if (!process.argv.includes('--check')) mkdirSync('results/v051', { recursive: true })
for (const [file, data] of [
  ['original', table],
  ['repeat', repeat],
  ['original_summary', summary],
]) {
  const path = 'results/v051/' + file + '.csv'
  if (process.argv.includes('--check')) assert.deepEqual(read(path), data)
  else writeFileSync(path, data.join('\n') + '\n')
}
console.log('Checked both archived controls in 100 paired seeds and 1,800 rows across both batches')
