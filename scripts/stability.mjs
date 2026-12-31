// Paired deadline and tail comparisons. Each worker runs both profiles on identical inputs.
import assert from 'node:assert/strict'
import { availableParallelism } from 'node:os'
import { execFileSync } from 'node:child_process'
import { copyFileSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { Worker, isMainThread, workerData, parentPort } from 'node:worker_threads'
import { stabilityHeader } from '../benchmarks/budget/format.mjs'

const methods = ['cascade', 'reroute']
const columns = stabilityHeader.split(',')
const configs = []
function batch(label, n, channel, base, count, ticks = 600) {
  for (let i = base; i < base + count; i++) configs.push([label, n, channel, 1009 + 7919 * i, ticks])
}
for (const [ticks, base, count] of [
  [600, 100000, 16],
  [900, 130000, 16],
  [1200, 120000, 16],
  [2000, 110000, 4],
])
  batch('archive', 1000, 'combo', base, count, ticks)
batch('fresh', 1000, 'combo', 150000, 64)
batch('fresh', 1000, 'combo', 151000, 16, 2000)
batch('fresh', 500, 'combo', 152000, 16)
batch('fresh', 100, 'combo', 153000, 32)
batch('fresh', 1000, 'severe', 154000, 12)
batch('fresh', 1000, 'burst', 155000, 8)
batch('fresh', 1000, 'mild', 156000, 4)
batch('fresh', 1000, 'clean', 157000, 1)
// Separate, previously unseen inputs after guarding against memoryless losses.
batch('holdout', 1000, 'severe', 158000, 16)
batch('holdout', 1000, 'combo', 159000, 16)

if (!isMainThread) {
  const { stability } = await import('../_build/stability.mjs')
  const lines = []
  for (const i of workerData) {
    const [, n, c, s, t] = configs[i]
    lines.push([i, methods.map((m) => stability(n, c, s, m, t))])
  }
  parentPort.postMessage(lines)
} else {
  process.chdir(fileURLToPath(new URL('../', import.meta.url)))
  const args = process.argv.slice(2)
  assert(args.length === 0 || (args.length === 1 && args[0] === '--check'), 'Use --check or no arguments')
  const check = args.length > 0
  const read = (file) => readFileSync(file, 'utf8').trimEnd().split(/\r?\n/)
  const archived = new Set(read('results/v050/trials.csv').slice(1))
  const seeds = new Set([...archived].map((l) => +l.split(',')[2]))
  execFileSync('moon', ['build', 'benchmarks/budget', '--target', 'js', '--release'])
  copyFileSync('_build/js/release/build/benchmarks/budget/budget.js', '_build/stability.mjs')
  const slots = Array.from({ length: Math.min(6, Math.max(1, availableParallelism() - 1)) }, () => [])
  const costs = slots.map(() => 0)
  const ids = configs.map((_, i) => i)
  const work = (i) => configs[i][1] * configs[i][4]
  ids.sort((a, b) => work(b) - work(a))
  for (const i of ids) {
    const slot = costs.indexOf(Math.min(...costs))
    slots[slot].push(i)
    costs[slot] += work(i)
  }
  const result = Array(configs.length)
  await Promise.all(
    slots.map(
      (list) =>
        new Promise((resolve, reject) => {
          const worker = new Worker(new URL(import.meta.url), { workerData: list })
          worker.once('message', (lines) => {
            for (const [i, pair] of lines) result[i] = pair
          })
          worker.once('error', reject)
          worker.once('exit', (c) => (c ? reject(Error('worker exit ' + c)) : resolve()))
        }),
    ),
  )
  const group = new Map()
  const trials = ['batch,' + columns.join(',')]
  for (const [i, [batch, n, c, seed, t]] of configs.entries()) {
    const key = [batch, n, c, t].join(',')
    if (batch !== 'archive') {
      assert(!seeds.has(seed))
      seeds.add(seed)
    }
    if (!group.has(key)) group.set(key, [])
    const pair = result[i].map((line, j) => {
      const cols = line.split(',')
      assert.equal(cols.length, columns.length)
      const r = Object.fromEntries(
        columns.map((k, m) => [k, ['channel', 'method', 'reason'].includes(k) ? cols[m] : Number(cols[m])]),
      )
      assert.deepEqual([r.n, r.channel, r.seed, r.method, r.ticks], [n, c, seed, methods[j], t])
      for (const val of Object.values(r)) if (typeof val === 'number') assert(Number.isFinite(val))
      if (j === 0 && batch === 'archive')
        assert(archived.has(cols.slice(0, 31).join(',')), 'changed archived baseline ' + seed)
      assert.equal(r.edges, 3 * n)
      assert.equal(r.cap, n)
      assert(r.peak <= r.cap && r.hops <= n * t && r.sent <= 7 * n * t)
      assert.equal(r.last100 + r.tail_blocked + r.tail_streak + r.tail_numeric + r.tail_partition, 100)
      assert.equal(r.reason === 'pass', r.streak > 0)
      assert(r.streak <= r.longest && r.longest <= r.valid && r.valid <= t)
      assert(r.bypasses <= r.reused && r.pruned <= r.superseded)
      if (j === 0) assert.equal(r.bypasses + r.pruned, 0)
      trials.push(batch + ',' + line)
      return r
    })
    assert.equal(pair[0].rho, pair[1].rho)
    // Past losses on an independent channel carry no prediction for the next tick.
    if (['clean', 'mild', 'severe'].includes(c))
      assert.deepEqual(pair[1], { ...pair[0], method: 'reroute' })
    group.get(key).push(pair)
  }
  const averages = ['last100', 'sent', 'hops', 'postponed', 'bypasses', 'pruned', 'resyncs', 'valid', 'drops']
  const causes = ['tail_blocked', 'tail_streak', 'tail_numeric', 'tail_partition']
  const summary = [
    'batch,n,channel,ticks,method,trials,pass,end30,end100,won30,lost30,peak,' +
      averages.map((k) => 'mean_' + k).join(',') +
      ',' +
      causes.join(','),
  ]
  for (const [k, pairs] of group) {
    for (const [j, name] of methods.entries()) {
      const rows = pairs.map((pair) => pair[j])
      const num = (p) => rows.filter(p).length
      const sum = (key) => rows.reduce((s, r) => s + r[key], 0)
      const won = num((r, i) => r.streak >= 30 && pairs[i][0].streak < 30)
      const lost = num((r, i) => r.streak < 30 && pairs[i][0].streak >= 30)
      summary.push(
        [
          k,
          name,
          rows.length,
          num((r) => r.streak > 0),
          num((r) => r.streak >= 30),
          num((r) => r.streak >= 100),
          won,
          lost,
          Math.max(...rows.map((r) => r.peak)),
          ...averages.map((key) => (sum(key) / rows.length).toFixed(4)),
          ...causes.map(sum),
        ].join(','),
      )
    }
  }
  const dest = 'results/v060/'
  if (!check) mkdirSync(dest, { recursive: true })
  for (const [f, data] of [
    ['trials', trials],
    ['summary', summary],
  ]) {
    const path = dest + f + '.csv'
    if (check) {
      const old = read(path)
      assert.equal(old.length, data.length)
      data.forEach((l, i) => assert.equal(l, old[i], path + ' line ' + (i + 1)))
    } else writeFileSync(path, data.join('\n') + '\n')
  }
  console.log(
    (check ? 'Verified ' : 'Recorded ') +
      configs.length +
      ' paired inputs, ' +
      (trials.length - 1) +
      ' trials and ' +
      (summary.length - 1) +
      ' summaries',
  )
}
