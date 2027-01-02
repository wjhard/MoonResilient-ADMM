import { readFileSync, writeFileSync, mkdirSync, readdirSync, copyFileSync, mkdtempSync } from 'node:fs'
import { execFileSync } from 'node:child_process'
import { join, resolve, dirname } from 'node:path'
import { tmpdir } from 'node:os'
import { fileURLToPath } from 'node:url'
import assert from 'node:assert/strict'
const root = dirname(fileURLToPath(import.meta.url))
const source = process.argv[2] ? resolve(process.argv[2]) : join(root, '..', 'MoonResilient')
const dir = mkdtempSync(join(tmpdir(), 'mr060-'))
console.log('Scratch directory', dir)
const read = (s) => readFileSync(s, 'utf8').replaceAll('\r\n', '\n')
const save = (s, t) => writeFileSync(s, t, { flag: 'wx' })
assert(read(join(source, 'moon.mod')).includes('version = "0.6.0"'))
mkdirSync(join(dir, 'results', 'v060'), { recursive: true })
copyFileSync(join(source, 'results', 'v060', 'trials.csv'), join(dir, 'results', 'v060', 'trials.csv'))
for (let variant of ['base', 'earlier06']) {
  const work = join(dir, '_build', variant)
  for (const sub of ['.', 'scenarios', 'verification', 'benchmarks/budget']) {
    mkdirSync(join(work, sub), { recursive: true })
    for (const name of readdirSync(join(source, sub))) {
      if (!/\.(mod|pkg|mbt)$/.test(name)) continue
      let text = read(join(source, sub, name))
      if (variant === 'earlier06' && name === 'relay.mbt') {
        assert(
          text.includes('if via.length() != 2 || age < 7 ||') &&
            text.includes('if !missed || (age == 7 && !prior) {'),
        )
        text = text.replace('if via.length() != 2 || age < 7 ||', 'if via.length() != 2 || age < 6 ||')
        text = text.replace(
          'if !missed || (age == 7 && !prior) {',
          [
            'if age == 6 {',
            '    let direct = m.wire.history',
            '    for behind in 1..<=4 {',
            '      if direct[(self.clock - behind) % direct.length()] != 0 {',
            '        return',
            '      }',
            '    }',
            '  }',
            '  if !missed || (age <= 7 && !prior) {',
          ].join('\n'),
        )
      }
      save(join(work, sub, name), text)
    }
  }
  execFileSync('moon', ['build', 'benchmarks/budget', '--target', 'js', '--release'], {
    cwd: work,
    stdio: 'inherit',
  })
  const build = read(join(work, '_build', 'js', 'release', 'build', 'benchmarks', 'budget', 'budget.js'))
  if (variant === 'base') {
    save(join(dir, '_build', 'stability.mjs'), build)
    const token = 'self.blocked = self.blocked + 1 | 0;'
    assert.equal(
      build.split(token).length,
      2,
      'The diagnostic probe expects the compiler used for the recorded experiment',
    )
    save(
      join(dir, '_build', 'audit_end06.mjs'),
      build.replace(token, token + 'if(self.clock > globalThis.end06-100)globalThis.record06(self,l,m);'),
    )
  } else save(join(work, 'probe-engine.mjs'), build)
}
for (const [script, sub, out] of [
  ['audit_fail06.mjs', '_build', 'remaining06.csv'],
  ['probe.mjs', '_build/earlier06', 'early06.csv'],
]) {
  copyFileSync(join(root, script), join(dir, sub, script))
  execFileSync(process.execPath, [join(dir, sub, script)], {
    cwd: script === 'probe.mjs' ? join(dir, sub) : dir,
    stdio: 'inherit',
  })
  const recorded = read(join(root, out)).trim().split('\n')
  const data = read(join(dir, '_build', out))
    .trim()
    .split('\n')
  assert.equal(data.length, recorded.length)
  data.forEach((x, i) => assert.equal(x, recorded[i], out + ' line ' + (i + 1)))
  console.log('Checked', out, recorded.length - 1)
}
