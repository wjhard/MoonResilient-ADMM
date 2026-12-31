// Diagnose missed deadlines separately. Never substitute extended results for the scheduled trials.
import assert from 'node:assert/strict'
import { execFileSync } from 'node:child_process'
import { copyFileSync, readFileSync, writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { header } from '../benchmarks/budget/format.mjs'

process.chdir(fileURLToPath(new URL('../', import.meta.url)))
const root = 'results/v050/'
const [original, ...rows] = readFileSync(root + 'trials.csv', 'utf8')
  .trim()
  .split(/\r?\n/)
assert.equal(original, header)
const parse = (line) => {
  const values = line.split(',')
  return Object.fromEntries(header.split(',').map((k, i) => [k, values[i]]))
}
execFileSync('moon', ['build', 'benchmarks/budget', '--target', 'js', '--release'])
copyFileSync('_build/js/release/build/benchmarks/budget/budget.js', '_build/budget-tail.mjs')
const { trial } = await import('../_build/budget-tail.mjs')
const answer = [
  'n,channel,seed,method,deadline,reason,blocked,resyncs,extra_ticks,extra_valid,extra_stale,extra_sent,extra_resyncs,final_streak,final_reason',
]
for (const line of rows) {
  const r = parse(line)
  if (r.channel !== 'combo' || r.method !== 'cascade' || r.reason === 'pass') continue
  const args = [+r.n, r.channel, +r.seed, r.method]
  assert.equal(trial(...args, +r.ticks), line)
  const extra = 120
  const t = parse(trial(...args, +r.ticks + extra))
  const valid = t.valid - r.valid
  assert(valid >= 0 && valid <= extra && +t.streak <= valid)
  answer.push(
    [
      r.n,
      r.channel,
      r.seed,
      r.method,
      r.ticks,
      r.reason,
      r.blocked,
      r.resyncs,
      extra,
      valid,
      t.stale_ticks - r.stale_ticks,
      t.sent - r.sent,
      t.resyncs - r.resyncs,
      t.streak,
      t.reason,
    ].join(','),
  )
}
const path = root + 'tails.csv'
if (process.argv.includes('--check'))
  assert.deepEqual(readFileSync(path, 'utf8').trim().split(/\r?\n/), answer)
else writeFileSync(path, answer.join('\n') + '\n')
console.log('Cascade combined-channel follow-ups:', answer.length - 1)
