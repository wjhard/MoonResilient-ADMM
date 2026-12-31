import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
const files = process.argv.slice(2)
assert.equal(files.length, 2, 'node pair-results.mjs run.json serve.json')
const [a, b] = files.map((path) => JSON.parse(readFileSync(path, 'utf8').replace(/^\uFEFF/, '')))
assert(
  typeof a.experiment === 'string' &&
    a.role === 'run' &&
    b.role === 'serve' &&
    a.experiment === b.experiment &&
    /^[a-zA-Z0-9_-]{6,48}$/.test(a.experiment ?? ''),
)
for (const side of [a, b]) {
  assert(
    side.network === 'private-address pair' &&
      side.transport === 'UDP' &&
      side.success === true &&
      side.rounds === 600,
  )
  assert(Array.isArray(side.allocation) && side.allocation.length === 2)
  for (const [i, target] of [5, 3].entries())
    assert(Number.isFinite(side.allocation[i]) && Math.abs(side.allocation[i] - target) < 1e-9)
  for (const key of ['bytesSent', 'bytesReceived']) assert(Number.isSafeInteger(side[key]) && side[key] > 0)
}
assert.deepEqual(a.allocation, b.allocation)
assert(a.withheldResponses === 0 && b.suppressed === 0 && Number.isInteger(b.duplicates) && b.duplicates >= 0)
assert(
  Number.isInteger(a.attempts) && a.attempts <= 4800 && a.attempts >= 600 && a.retries === a.attempts - 600,
)
console.log(
  JSON.stringify({
    matched: true,
    rounds: a.rounds,
    allocation: a.allocation,
    retries: a.retries,
    duplicates: b.duplicates,
    applicationBytesSent: a.bytesSent + b.bytesSent,
    bothWifiRoutesChecked: [a, b].every((r) => r.wifiRouteCheckedBeforeAndAfter === true),
  }),
)
