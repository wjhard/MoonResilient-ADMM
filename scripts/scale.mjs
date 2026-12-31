// Node only runs the MoonBit experiment and checks the recorded measurements.
import assert from 'node:assert/strict'
import { execFileSync } from 'node:child_process'
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'

process.chdir(fileURLToPath(new URL('../', import.meta.url)))
const output = 'results/v040'
const check = process.argv.includes('--check')
const measured =
  execFileSync('moon', ['run', 'benchmarks/scale', '--target', 'js', '--release'], {
    encoding: 'utf8',
    maxBuffer: 16 * 1024 * 1024,
    stdio: ['ignore', 'pipe', 'inherit'],
  })
    .replaceAll('\r\n', '\n')
    .trimEnd() + '\n'
const [header, ...lines] = measured.trimEnd().split('\n')
const keys = header.split(',')
const groups = new Map()
const unique = new Set()
const numbers = []
for (const line of lines) {
  const data = line.split(',')
  assert.equal(data.length, keys.length)
  const r = Object.fromEntries(keys.map((key, i) => [key, data[i]]))
  const batch = r.channel === 'clean' ? 'grid' : +r.seed >= 1009 + 7919 * 70000 ? 'replication' : 'stress'
  const name = [batch, r.channel, r.variant].join(',')
  const id = [name, r.seed, r.scene, r.n].join(',')
  assert.ok(!unique.has(id), id)
  unique.add(id)
  assert.equal(r.pass600 === 'true', r.reason === 'pass')
  assert.equal(+r.final_streak > 0, r.pass600 === 'true')
  assert.ok(+r.accepted <= +r.hops && +r.hops <= +r.sent)
  for (const k of keys) {
    if (!['channel', 'variant', 'pass300', 'pass600', 'reason'].includes(k))
      assert.ok(Number.isFinite(+r[k]), line)
  }
  if (batch === 'grid') {
    assert.ok(+r.n >= 4 && +r.n <= 100 && +r.scene >= 0 && +r.scene < 8 && +r.seed === 42)
  } else {
    const i = (r.seed - 1009) / 7919
    const start = batch === 'stress' ? 60000 : 70000
    assert.ok(Number.isInteger(i) && i >= start && i < start + 100 && +r.n === 100)
    assert.equal(+r.edges, ['standard', 'balanced', 'intensive'].includes(r.variant) ? 100 : 200)
  }
  if (!groups.has(name)) groups.set(name, [])
  groups.get(name).push(r)
}
assert.equal(lines.length, 4152)
assert.equal(groups.size, 28)
for (const [key, rows] of groups) {
  assert.equal(rows.length, key.startsWith('grid,') ? 776 : 100)
  const count = (f) => rows.filter(f).length
  const average = (col) => (rows.reduce((sum, r) => sum + +r[col], 0) / rows.length).toFixed(3)
  const result = [
    key,
    rows.length,
    count((r) => r.pass300 === 'true'),
    count((r) => r.pass600 === 'true'),
    count((r) => +r.final_streak >= 30),
    count((r) => +r.final_streak >= 100),
    count((r) => +r.first > 0),
    count((r) => +r.first_kkt > 0.001),
    ...['partition', 'stale', 'numeric', 'streak'].map((reason) => count((r) => r.reason === reason)),
    ...['sent', 'hops', 'accepted', 'no_route', 'expired', 'superseded', 'canceled'].map(average),
  ]
  numbers.push(result.join(','))
  console.log(key, result[3] + '/' + rows.length, 'end30', result[4], 'mean sends', result[12])
}
const summary =
  [
    'batch,channel,variant,trials,pass300,pass600,end30,end100,ever,first_kkt_high,partition,stale,numeric,streak,mean_sent,mean_hops,mean_accepted,mean_no_route,mean_expired,mean_superseded,mean_canceled',
    ...numbers,
  ].join('\n') + '\n'
if (!check) mkdirSync(output, { recursive: true })
for (const [name, contents] of [
  ['trials.csv', measured],
  ['summary.csv', summary],
]) {
  const path = output + '/' + name
  if (check) {
    const actual = readFileSync(path, 'utf8').replaceAll('\r\n', '\n').split('\n')
    const expected = contents.split('\n')
    assert.equal(actual.length, expected.length, path)
    expected.forEach((line, i) => assert.equal(actual[i], line, path + ' line ' + (i + 1)))
  } else writeFileSync(path, contents)
}
console.log(check ? 'Reproduced 4152 scale trials' : 'Wrote 4152 scale trials')
