// Compare a pinned pre-change solver with this checkout. Do not overwrite the 0.1 data.
import { execFileSync } from 'node:child_process'
import { mkdirSync, mkdtempSync, writeFileSync, readFileSync, copyFileSync } from 'node:fs'
import { dirname, join } from 'node:path'
import { tmpdir } from 'node:os'
import { fileURLToPath, pathToFileURL } from 'node:url'
import assert from 'node:assert/strict'

const root = fileURLToPath(new URL('../', import.meta.url))
const scratch = mkdtempSync(join(tmpdir(), 'mr-paired-'))
const base = 'ac4a1726e3bdd15302fb27a0941d557a59f0ac62'
const git = (...args) => execFileSync('git', args, { cwd: root, encoding: 'utf8' })
// Only the unmodified MoonBit inputs needed to build the old benchmark.
const files = git('ls-tree', '-r', '--name-only', base).split('\n')
for (const f of files.filter((x) =>
  /^(?:(?:benchmarks|scenarios|verification)\/)?(?:moon\.(?:pkg|mod)|[\w-]+\.mbt)$/.test(x),
)) {
  const dest = join(scratch, 'before', f)
  mkdirSync(dirname(dest), { recursive: true })
  writeFileSync(dest, git('show', base + ':' + f))
}
async function build(cwd, name) {
  execFileSync('moon', ['build', 'benchmarks', '--target', 'js', '--release'], { cwd })
  const dest = join(scratch, name + '.mjs')
  copyFileSync(join(cwd, '_build/js/release/build/benchmarks/benchmarks.js'), dest)
  return import(pathToFileURL(dest))
}
const old = await build(join(scratch, 'before'), 'old')
const current = await build(root, 'current')
const methods = [
  ['standard', current, 0],
  ['event', current, 1],
  ['previous', old, 2],
  ['oldThresholds', current, 4],
  ['adaptive', current, 2],
  ['tuned', current, 3],
]
const trials = [],
  summary = []
for (const [profile, n, count] of [
  ...['mild', 'severe', 'burst', 'recovery'].map((p) => [p, 6, 200]),
  ...['chain', 'partition', 'hub', 'outage', 'anomaly'].map((p) => [p, 6, 1]),
  ...[5, 10, 20, 50, 100].map((n) => ['scale', n, 1]),
]) {
  let group = []
  for (let i = 0; i < count; i++) {
    const seed = 1009 + 7919 * (3000 + i)
    let ref
    for (const [method, api, variant] of methods) {
      api.start(profile, variant, n, seed, 0.02)
      for (let t = 1; t <= 600; t++) api.advance(t)
      const r = JSON.parse(api.result()),
        f = r.frame
      const fixture = [r.scene, r.config.channel, r.config.seed, r.config.tolerance, r.reference]
      ref ??= fixture
      assert.deepEqual(fixture, ref)
      assert(f.step === 600 && r.box === 0 && r.reference.kkt < 1e-7 && Number.isFinite(r.kkt))
      const ok = f.converged && f.mode === 'Global' && r.kkt <= 0.001
      const row = {
        profile,
        n,
        seed,
        method,
        rho: r.config.rho,
        heartbeat: r.config.policy.heartbeat,
        success: +ok,
        mode: f.mode,
        sent: f.sent,
        received: f.received,
        lost: f.lost,
        stale: f.stale,
        resyncs: f.resyncs ?? '',
        timeouts: r.timeouts ?? '',
        blocked: f.blocked ?? '',
        streak: f.streak ?? '',
        balance: f.balance,
        primal: f.primal,
        dual: f.dual,
        kkt: r.kkt,
        first: r.first,
        recovery: r.recovery,
        unmet: f.unmet,
        shortage: f.shortage,
      }
      trials.push(row)
      group.push(row)
    }
  }
  for (const [method] of methods) {
    const rows = group.filter((r) => r.method === method)
    const mean = (rs, k) => rs.reduce((s, r) => s + r[k], 0) / rs.length
    const sent = mean(rows, 'sent')
    const fraction = mean(rows, 'success'),
      z = 1.95996398454
    const half = z * Math.sqrt((fraction * (1 - fraction)) / count + (z * z) / (4 * count * count))
    const ci = (sign) =>
      count === 1
        ? ''
        : Math.max(0, Math.min(1, (fraction + (z * z) / (2 * count) + sign * half) / (1 + (z * z) / count)))
    summary.push({
      profile,
      n,
      method,
      count,
      passed: rows.filter((r) => r.success).length,
      wilsonLow: ci(-1),
      wilsonHigh: ci(1),
      sent,
      saving:
        1 -
        sent /
          mean(
            group.filter((r) => r.method === 'standard'),
            'sent',
          ),
      meanResyncs: method === 'previous' ? '' : mean(rows, 'resyncs'),
      maxKkt: Math.max(...rows.map((r) => r.kkt)),
    })
  }
  console.log(
    profile,
    n,
    summary
      .slice(-methods.length)
      .map((r) => r.method + ' ' + r.passed + '/' + count + ' (' + r.sent.toFixed(1) + ')')
      .join(' | '),
  )
}
assert.equal(trials.length, 4860)
const dir = join(root, 'results/v020')
mkdirSync(dir, { recursive: true })
for (const [name, rows] of Object.entries({ trials, summary })) {
  const csv =
    [Object.keys(rows[0]), ...rows.map((r) => Object.values(r))].map((row) => row.join(',')).join('\n') +
    '\n'
  const file = join(dir, name + '.csv')
  if (process.argv.includes('--check'))
    assert.equal(readFileSync(file, 'utf8').replaceAll('\r\n', '\n'), csv)
  else writeFileSync(file, csv)
}
