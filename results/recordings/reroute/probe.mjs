import { stability } from './probe-engine.mjs'
import { stability as stable } from '../stability.mjs'
import { Worker, workerData, isMainThread, parentPort } from 'node:worker_threads'
import { readFileSync, writeFileSync } from 'node:fs'
import assert from 'node:assert/strict'
const [head, ...rest] = readFileSync('../../results/v060/trials.csv', 'utf8').trim().split(/\r?\n/)
const jobs = rest
  .map((r) => r.split(','))
  .filter(
    (r) =>
      ['holdout', 'fresh'].includes(r[0]) &&
      r[1] === '1000' &&
      r[2] === 'combo' &&
      r[4] === 'reroute' &&
      r[5] === '600',
  )
  .map((r) => [r[0], +r[3], r.slice(1).join(',')])
for (let i = 160000; i < 160016; i++) jobs.push(['extra', 1009 + 7919 * i, null])
assert.equal(jobs.length, 96)
if (!isMainThread) {
  const rows = []
  for (let i = workerData; i < jobs.length; i += 6) {
    const [batch, seed, previous] = jobs[i]
    const args = [1000, 'combo', seed, 'reroute', 600]
    const before = previous ?? stable(...args)
    const after = stability(...args)
    assert(+after.split(',')[7] <= 1000)
    rows.push([i, batch, before, after])
  }
  parentPort.postMessage(rows)
} else {
  const rows = (
    await Promise.all(
      Array.from(
        { length: 6 },
        (_, i) =>
          new Promise((resolve, reject) => {
            const w = new Worker(new URL(import.meta.url), { workerData: i })
            w.once('message', resolve)
            w.once('error', reject)
          }),
      ),
    )
  )
    .flat()
    .sort((a, b) => a[0] - b[0])
  const out = ['variant,' + head]
  for (const [i, batch, b, a] of rows) out.push('0.6.0,' + batch + ',' + b, 'early,' + batch + ',' + a)
  writeFileSync('../early06.csv', out.join('\n') + '\n')
  for (const batch of ['fresh', 'holdout', 'extra'])
    for (const m of [2, 3]) {
      const r = rows.filter((x) => x[1] === batch).map((x) => x[m].split(','))
      console.log(
        batch,
        m,
        r.length,
        ...[1, 30, 100].map((t) => r.filter((x) => +x[11] >= t).length),
        ...[16, 20, 29].map((k) => r.reduce((a, v) => a + Number(v[k]), 0) / r.length),
      )
    }
}
