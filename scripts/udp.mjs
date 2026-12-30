// Package a two-host standard ADMM experiment without shipping a toolchain.
import { execFileSync } from 'node:child_process'
import { copyFileSync, mkdirSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
process.chdir(fileURLToPath(new URL('../', import.meta.url)))
execFileSync('moon', ['build', 'loopback', '--target', 'js', '--release'])
const dir = '_build/udp/'
mkdirSync(dir, { recursive: true })
copyFileSync('_build/js/release/build/loopback/loopback.js', dir + 'peer.mjs')
for (const path of ['scripts/field.mjs', 'docs/UDP.md', 'LICENSE']) {
  copyFileSync(path, dir + path.split('/').at(-1))
}
execFileSync(process.execPath, [dir + 'field.mjs', 'self-test'], { stdio: 'inherit' })
