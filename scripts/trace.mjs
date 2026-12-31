// A historical threshold comparison only. No packet is sent or reconstructed.
import { readFileSync } from 'node:fs'
import assert from 'node:assert/strict'
import { retryInit, retryWait, retrySample, retryTimeout } from './peer.mjs'
const paths = process.argv.slice(2)
assert(paths.length, 'node trace.mjs wlan-trace.csv [...]')
for (const file of paths) {
  const [header, ...rows] = readFileSync(file, 'utf8').trim().split(/\r?\n/)
  assert.equal(header, 'index,elapsed_ms,payload_bytes,status,rtt_ms')
  assert(rows.length >= 10 && rows.length <= 1200)
  const rtts = []
  let prior = -1,
    adaptiveLate = 0,
    waitSum = 0
  retryInit()
  for (const [i, line] of rows.entries()) {
    const cols = line.split(',')
    assert.equal(cols.length, 5)
    const [index, time, bytes, status, rtt] = cols
    assert(+index === i + 1 && Number.isSafeInteger(+time) && +time > prior && +bytes === (i % 2 ? 1200 : 64))
    prior = +time
    const wait = retryWait()
    waitSum += wait
    if (status === 'Success') {
      assert(/^\d+$/.test(rtt) && Number.isSafeInteger(+rtt))
      rtts.push(+rtt)
      if (+rtt >= wait) {
        adaptiveLate++
        retryTimeout()
      } else retrySample(+rtt)
    } else {
      assert(/^[A-Za-z]+$/.test(status) && rtt === '')
      retryTimeout()
    }
  }
  rtts.sort((a, b) => a - b)
  const p = (q) => rtts[Math.ceil(q * rtts.length) - 1] ?? null
  console.log(
    JSON.stringify({
      probes: rows.length,
      replies: rtts.length,
      unanswered: rows.length - rtts.length,
      p50: p(0.5),
      p95: p(0.95),
      p99: p(0.99),
      max: p(1),
      late150: rtts.filter((t) => t >= 150).length,
      late250: rtts.filter((t) => t >= 250).length,
      adaptiveLate,
      meanWaitMs: Math.round(waitSum / rows.length),
    }),
  )
}
