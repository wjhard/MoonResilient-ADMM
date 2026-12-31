import { execFileSync } from 'node:child_process'
import { copyFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
const root = fileURLToPath(new URL('../', import.meta.url))
execFileSync('moon', ['build', 'bridge', '--target', 'js', '--release'], { cwd: root, stdio: 'inherit' })
copyFileSync(root + '_build/js/release/build/bridge/bridge.js', root + 'dashboard/engine.js')
execFileSync('moon', ['build', 'benchmarks/budget', '--target', 'js', '--release'], {
  cwd: root,
  stdio: 'inherit',
})
copyFileSync(
  root + '_build/js/release/build/benchmarks/budget/budget.js',
  root + 'dashboard/budget-engine.js',
)
