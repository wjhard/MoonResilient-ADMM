// Recompute the archived measurements offline. Do not send packets or edit the archive.
import assert from 'node:assert/strict'
import { execFileSync } from 'node:child_process'
import { createHash } from 'node:crypto'
import { copyFileSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { fileURLToPath } from 'node:url'
import { gunzipSync } from 'node:zlib'

const root = fileURLToPath(new URL('../', import.meta.url))
const archive = join(root, 'results/recordings')
const kit = join(root, '_build/pilot')
const text = (file) => readFileSync(file, 'utf8').replace(/^\uFEFF/, '').replaceAll('\r\n', '\n')
const json = (file) => JSON.parse(text(file))
const sums = text(join(archive, 'SHA256SUMS.txt')).trimEnd().split('\n')
for (const line of sums) {
  const [, expected, file] = /^([0-9a-f]{64})  (.+)$/.exec(line)
  assert.equal(createHash('sha256').update(readFileSync(join(archive, file))).digest('hex'), expected, file)
}
console.log('SHA-256 verified for', sums.length, 'archived files')
execFileSync(process.execPath, [join(root, 'scripts/pilot-test.mjs'), '--build-only'], { stdio: 'inherit' })
const tmp = mkdtempSync(join(tmpdir(), 'moonresilient-verify-'))
function run(cwd, script, ...args) {
  return execFileSync(process.execPath, [script, ...args], { cwd, encoding: 'utf8' }).trim()
}
try {
  copyFileSync(join(root, 'scripts/trace.mjs'), join(tmp, 'trace.mjs'))
  copyFileSync(join(kit, 'peer.mjs'), join(tmp, 'peer.mjs'))
  const gateway = join(archive, 'gateway')
  const trace = run(tmp, 'trace.mjs', join(gateway, 'air-01.csv'), join(gateway, 'air-02.csv'))
  assert.deepEqual(trace.split(/\r?\n/).map((line) => JSON.parse(line)), json(join(gateway, 'summary.json')))
  console.log('Gateway traces matched')
  for (const [name, count] of [
    ['wifi-baseline', 600], ['wifi-series', 12000], ['wifi-pilot', 24800],
    ['loop-1', 24800], ['loop-2', 24800],
  ]) {
    const src = join(archive, name)
    const work = join(tmp, name)
    mkdirSync(work)
    const files = ['run.json', 'serve.json']
    for (const file of files) {
      const bytes = gunzipSync(readFileSync(join(src, file + '.gz')), { maxOutputLength: 16 * 1024 * 1024 })
      writeFileSync(join(work, file), bytes, { flag: 'wx' })
    }
    const expected = json(join(src, 'audit.json'))
    assert.equal(expected.rounds, count)
    assert.equal(expected.matched, true)
    if (name === 'wifi-baseline') {
      assert.deepEqual(JSON.parse(run(work, join(root, 'scripts/pair-results.mjs'), ...files)), expected)
    } else {
      const series = name === 'wifi-series'
      const options = name.startsWith('loop-') ? ['--loopback'] : []
      run(work, join(kit, series ? 'series-check.mjs' : 'pilot-check.mjs'), ...files, ...options)
      const output = (file) => join(work, expected.id + '-' + file)
      assert.deepEqual(json(output('audit.json')), expected)
      for (const table of series ? ['trials.csv'] : ['stages.csv', 'groups.csv', 'gaps.csv']) {
        assert.equal(text(output(table)), text(join(src, table)), name + '/' + table)
      }
      if (series) {
        const replay = run(work, join(kit, 'pilot-replay.mjs'), ...files)
        assert.deepEqual(JSON.parse(replay), json(join(src, 'offline-replay.json')))
      }
    }
    console.log(name, count, 'rounds matched')
  }
} finally {
  rmSync(tmp, { recursive: true, force: true })
}
