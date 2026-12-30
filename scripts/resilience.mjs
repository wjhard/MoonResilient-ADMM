// 0.3.0 validation. Variants 0 and 2 retain the 0.2.0 semantics, checked via paired.mjs.
import assert from 'node:assert/strict'
import { execFileSync } from 'node:child_process'
import { copyFileSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
process.chdir(fileURLToPath(new URL('../', import.meta.url)))
execFileSync('moon', ['build', 'benchmarks', '--target', 'js', '--release'])
copyFileSync('_build/js/release/build/benchmarks/benchmarks.js', '_build/resilience.mjs')
const api = await import('../_build/resilience.mjs')
const trials = [],
  summary = [],
  failures = []
// Continue failed traces solely to locate the next qualifying tick. Never
// overwrite the measured endpoint or use later replies in a pass decision.
function diagnose(row, frame) {
  const reason = frame.blocked
    ? 'stale'
    : frame.streak > 0 && frame.streak < 3
      ? 'streak'
      : frame.resyncs
        ? 'resync'
        : 'other'
  const timeoutTicks = frame.events
    .filter((s) => s.includes('timeout=true'))
    .map((s) => s.match(/^t=(\d+)/)[1])
    .join('|')
  let nextPass = -1
  for (let t = 601; t <= 1200; t++) {
    api.advance(t)
    const f = JSON.parse(api.trace())
    if (f.converged && f.mode === 'Global' && JSON.parse(api.result()).kkt <= 0.001) {
      nextPass = t
      break
    }
  }
  failures.push({
    seed: row.seed,
    reason,
    timeoutTicks,
    nextPass,
    blocked: frame.blocked,
    streak: frame.streak,
    primal: row.primal,
    kkt: row.kkt,
  })
}
for (const [batch, profile, n, count, offset] of [
  ['archive', 'burst', 6, 200, 3000],
  ['holdout', 'burst', 6, 1000, 10000],
  ...['mild', 'severe', 'recovery'].map((p) => ['control', p, 6, 200, 3000]),
  ...['scale', 'chain'].flatMap((p) => [10, 20, 50, 100].map((n) => ['auto', p, n, 1, 0])),
  ['negative', 'partition', 6, 1, 0],
]) {
  const group = []
  for (let i = 0; i < count; i++) {
    const seed = count === 1 ? 42 : 1009 + 7919 * (offset + i)
    let common
    for (const [method, variant] of [
      ['standard', 0],
      ['v020', 2],
      ['v030', 5],
    ]) {
      api.start(profile, variant, n, seed, 0.02)
      for (let t = 1; t <= 600; t++) api.advance(t)
      const r = JSON.parse(api.result()),
        f = r.frame,
        c = r.config
      const fixture = [r.scene, c.channel, c.seed, c.tolerance, c.policy.ttl, r.reference]
      common ??= fixture
      assert.deepEqual(fixture, common)
      assert(
        f.step === 600 &&
          c.tolerance === 0.001 &&
          c.policy.ttl === 12 &&
          r.box === 0 &&
          Number.isFinite(r.kkt),
      )
      assert(f.sent >= f.relay_hops && f.lost >= f.relay_lost && f.relayed <= f.received)
      if (method !== 'v030' || profile !== 'burst') assert.equal(f.relay_hops, 0)
      const success = +(f.mode === 'Global' && f.converged && r.kkt <= 0.001)
      if (batch === 'negative') assert.equal(success, 0)
      if (method === 'v030' && (batch === 'archive' || batch === 'auto')) assert.equal(success, 1)
      const row = {
        batch,
        profile,
        n,
        seed,
        method,
        rho: c.rho,
        heartbeat: c.policy.heartbeat,
        success,
        mode: f.mode,
        sent: f.sent,
        lost: f.lost,
        relayHops: f.relay_hops,
        relayLost: f.relay_lost,
        relayAccepted: f.relayed,
        blocked: f.blocked,
        streak: f.streak,
        resyncs: f.resyncs,
        balance: f.balance,
        primal: f.primal,
        dual: f.dual,
        kkt: r.kkt,
        first: r.first,
      }
      trials.push(row)
      group.push(row)
      if (batch === 'holdout' && method === 'v030' && !success) diagnose(row, f)
    }
  }
  const mean = (xs, k) => xs.reduce((v, t) => v + t[k], 0) / xs.length
  const base = mean(
    group.filter((x) => x.method === 'standard'),
    'sent',
  )
  for (const method of ['standard', 'v020', 'v030']) {
    const rows = group.filter((x) => x.method === method)
    const sent = mean(rows, 'sent')
    const passed = rows.filter((x) => x.success).length
    const failed = rows.filter((x) => !x.success)
    summary.push({
      batch,
      profile,
      n,
      method,
      count,
      passed,
      sent,
      saving: 1 - sent / base,
      relayHops: mean(rows, 'relayHops'),
      blockedFailures: failed.filter((x) => x.blocked > 0).length,
      maxKkt: Math.max(...rows.map((x) => x.kkt)),
    })
  }
  console.log(
    batch,
    profile,
    n,
    summary
      .slice(-3)
      .map((x) => x.method + ' ' + x.passed + '/' + count + ' (' + x.sent.toFixed(2) + ')')
      .join(' | '),
  )
}
assert.equal(trials.length, 5427)
const dir = 'results/v030/'
mkdirSync(dir, { recursive: true })
for (const [name, rows] of Object.entries({ trials, summary, failures })) {
  const csv =
    rows.length === 0
      ? ''
      : [Object.keys(rows[0]), ...rows.map((r) => Object.values(r))].map((r) => r.join(',')).join('\n') + '\n'
  const path = dir + name + '.csv'
  if (process.argv.includes('--check'))
    assert.equal(readFileSync(path, 'utf8').replaceAll('\r\n', '\n'), csv, path)
  else writeFileSync(path, csv)
}
