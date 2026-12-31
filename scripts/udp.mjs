// Package a two-host standard ADMM experiment without shipping a toolchain.
import { execFileSync } from 'node:child_process'
import assert from 'node:assert/strict'
import { copyFileSync, mkdirSync, writeFileSync, mkdtempSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
process.chdir(fileURLToPath(new URL('../', import.meta.url)))
execFileSync('moon', ['build', 'loopback', '--target', 'js', '--release'])
const dir = '_build/udp/'
mkdirSync(dir, { recursive: true })
copyFileSync('_build/js/release/build/loopback/loopback.js', dir + 'peer.mjs')
for (const path of [
  'scripts/field.mjs',
  'scripts/trace.mjs',
  'scripts/wlan.ps1',
  'scripts/radio.ps1',
  'scripts/pair-results.mjs',
  'docs/UDP.md',
  'LICENSE',
]) {
  copyFileSync(path, dir + path.split('/').at(-1))
}
execFileSync(process.execPath, [dir + 'field.mjs', 'self-test'], { stdio: 'inherit' })

// Synthetic, offline parser fixtures. Never put them in the portable kit.
const scratch = mkdtempSync('_build/kit-check-') + '/'
const run = (name, ...params) =>
  execFileSync(process.execPath, [dir + name, ...params], { encoding: 'utf8', stdio: 'pipe' })
const common = {
  experiment: 'synthetic',
  network: 'private-address pair',
  transport: 'UDP',
  success: true,
  allocation: [5, 3],
  rounds: 600,
  bytesSent: 30000,
  bytesReceived: 30000,
}
const a = scratch + 'a.json',
  b = scratch + 'b.json'
writeFileSync(a, JSON.stringify({ ...common, role: 'run', attempts: 600, retries: 0, withheldResponses: 0 }))
const server = { ...common, role: 'serve', duplicates: 0, suppressed: 0 }
writeFileSync(b, JSON.stringify(server))
const checked = JSON.parse(run('pair-results.mjs', a, b))
assert(checked.matched && !checked.bothWifiRoutesChecked)
for (const bad of [
  { experiment: 'mismatch' },
  { rounds: 599 },
  { allocation: [4, 4] },
  { network: 'loopback' },
]) {
  writeFileSync(b, JSON.stringify({ ...server, ...bad }))
  assert.throws(() => run('pair-results.mjs', a, b))
}
const data = ['index,elapsed_ms,payload_bytes,status,rtt_ms']
for (let i = 1; i <= 10; i++)
  data.push(
    [
      i,
      i * 500,
      i % 2 ? 64 : 1200,
      i === 10 ? 'TimedOut' : 'Success',
      i === 10 ? '' : i === 8 ? 250 : 10,
    ].join(','),
  )
const csv = scratch + 'test.csv'
writeFileSync(csv, data.join('\n'))
const stats = JSON.parse(run('trace.mjs', csv))
assert.equal(stats.replies, 9)
assert.equal(stats.unanswered, 1)
assert.equal(stats.late250, 1)
assert.equal(stats.adaptiveLate, 1)
writeFileSync(csv, data.reverse().join('\n'))
assert.throws(() => run('trace.mjs', csv))
console.log('Checked synthetic UDP reports and wireless trace parser')
