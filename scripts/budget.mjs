// The JS driver assigns trials to isolated workers, MoonBit owns every control decision.
import assert from 'node:assert/strict'
import { availableParallelism } from 'node:os'
import { execFileSync } from 'node:child_process'
import { copyFileSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { Worker, workerData, parentPort, isMainThread } from 'node:worker_threads'
import { header, methods } from '../benchmarks/budget/format.mjs'
const jobs = []
function add(n, channel, base, count, ticks = 600) {
  for (let i = base; i < base + count; i++) {
    for (const method of methods) jobs.push([n, channel, 1009 + 7919 * i, method, ticks])
  }
}
for (const n of [100, 500, 1000]) {
  const start = n === 100 ? 90000 : 100000
  add(n, 'clean', start, 1)
  for (const name of ['combo', 'severe', 'burst', 'mild']) {
    const count = n === 100 ? 100 : name === 'combo' || name === 'severe' ? 16 : 4
    add(n, name, start, count)
  }
}
for (const n of [100, 500, 1000]) add(n, 'combo', 110000, n === 100 ? 20 : 4, 2000)
for (const n of [100, 500, 1000]) add(n, 'combo', 120000, n === 100 ? 50 : 16, 1200)
for (const n of [100, 500, 1000]) add(n, 'combo', 130000, n === 100 ? 50 : 16, 900)
if (!isMainThread) {
  const { trial } = await import('../_build/budget-run.mjs')
  const output = workerData.map((i) => [i, trial(...jobs[i])])
  parentPort.postMessage(output)
} else {
  process.chdir(fileURLToPath(new URL('../', import.meta.url)))
  const check = process.argv.includes('--check')
  execFileSync('moon', ['build', 'benchmarks/budget', '--target', 'js', '--release'], { stdio: 'inherit' })
  copyFileSync('_build/js/release/build/benchmarks/budget/budget.js', '_build/budget-run.mjs')
  const count = Math.min(6, Math.max(1, availableParallelism() - 1))
  const slots = Array.from({ length: count }, () => [])
  const load = slots.map(() => 0)
  jobs.forEach(([n, , , , ticks], i) => {
    const slot = load.indexOf(Math.min(...load))
    slots[slot].push(i)
    load[slot] += n * ticks
  })
  const lines = new Array(jobs.length)
  await Promise.all(
    slots.map(
      (ids) =>
        new Promise((resolve, reject) => {
          const worker = new Worker(new URL(import.meta.url), { workerData: ids })
          worker.once('message', (arr) => {
            for (const [i, line] of arr) lines[i] = line
          })
          worker.once('error', reject)
          worker.once('exit', (code) => (code ? reject(Error('worker ' + code)) : resolve()))
        }),
    ),
  )
  const groups = new Map()
  const names = header.split(',')
  for (const [i, line] of lines.entries()) {
    const cols = line.split(',')
    assert.equal(cols.length, names.length)
    const r = Object.fromEntries(names.map((key, k) => [key, cols[k]]))
    const [n, , , method, ticks] = jobs[i]
    assert.deepEqual([+r.n, r.channel, +r.seed, r.method, +r.ticks], jobs[i])
    assert.equal(
      +r.edges,
      n * (method.startsWith('tri') || method === 'reserve' || method === 'cascade' ? 3 : 2),
    )
    assert.equal(
      +r.cap,
      method === 'budget'
        ? 2 * n
        : method === 'triangles' || method === 'reserve' || method === 'cascade'
          ? n
          : -1,
    )
    for (const k of names)
      if (!['channel', 'method', 'reason'].includes(k)) assert.ok(Number.isFinite(+r[k]), line)
    if (+r.cap >= 0) {
      assert.ok(+r.peak <= +r.cap && +r.hops <= ticks * r.cap)
      assert.ok(+r.sent <= ticks * (2 * r.edges + +r.cap))
    }
    assert.ok(+r.hops <= +r.sent && +r.accepted <= +r.hops)
    assert.equal(r.reason === 'pass', +r.streak > 0)
    assert.ok(+r.valid >= +r.longest && +r.longest >= +r.streak && +r.valid <= ticks && +r.last100 <= 100)
    const key = [n, r.channel, ticks, method].join(',')
    if (!groups.has(key)) groups.set(key, [])
    groups.get(key).push(r)
  }
  const summary = [
    'n,channel,ticks,method,trials,pass,end30,end100,ever,mean_last100,mean_valid,mean_stale_ticks,mean_drops,mean_sent,mean_hops,mean_reused,mean_postponed,mean_resyncs,peak,stale,numeric,streak,partition',
  ]
  for (const [k, rows] of groups) {
    const num = (pred) => rows.filter(pred).length
    const avg = (name) => (rows.reduce((a, r) => a + Number(r[name]), 0) / rows.length).toFixed(3)
    summary.push(
      [
        k,
        rows.length,
        num((r) => +r.streak > 0),
        num((r) => +r.streak >= 30),
        num((r) => +r.streak >= 100),
        num((r) => +r.first > 0),
        ...['last100', 'valid', 'stale_ticks', 'drops', 'sent', 'hops', 'reused', 'postponed', 'resyncs'].map(
          avg,
        ),
        Math.max(...rows.map((r) => +r.peak)),
        ...['stale', 'numeric', 'streak', 'partition'].map((name) => num((r) => r.reason === name)),
      ].join(','),
    )
  }
  const output = 'results/v050/'
  if (!check) mkdirSync(output, { recursive: true })
  for (const [name, rows] of [
    ['trials', [header, ...lines]],
    ['summary', summary],
  ]) {
    const file = output + name + '.csv'
    if (check) {
      const old = readFileSync(file, 'utf8').trimEnd().split(/\r?\n/)
      assert.equal(old.length, rows.length, file)
      rows.forEach((row, i) => assert.equal(row, old[i], file + ' line ' + (i + 1)))
    } else writeFileSync(file, rows.join('\n') + '\n')
  }
  console.log(
    (check ? 'Verified ' : 'Recorded ') +
      lines.length +
      ' trials and ' +
      groups.size +
      ' groups, including failures',
  )
}
