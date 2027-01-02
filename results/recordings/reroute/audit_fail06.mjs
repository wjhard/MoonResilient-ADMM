import { stability } from './audit_end06.mjs'
import { readFileSync, writeFileSync } from 'node:fs'
import assert from 'node:assert/strict'
const out = [
  'batch,seed,steps,tick,steps_left,source,destination,age,queued_direct,inflight_relay,earliest_due_in,relay_waiting,direct_probes_ok8,other_inbound_ok8,directions_without_success8,connected_inbound',
]
function all(a) {
  return a.buf.slice(0, a.len)
}
for (const line of readFileSync('results/v060/trials.csv', 'utf8').trim().split('\n').slice(1)) {
  const [batch, n, channel, seed, method, ticks] = line.split(',')
  if (
    batch === 'archive' ||
    n !== '1000' ||
    method !== 'reroute' ||
    channel !== 'combo' ||
    Number(line.split(',')[12]) >= 30
  )
    continue
  const observed = new Set()
  globalThis.end06 = Number(ticks)
  globalThis.record06 = (e, l, m) => {
    const t = e.clock,
      dst = m === l.left ? l.right.source : l.left.source
    observed.add(t)
    const usable = (f) => f.due > t && f.packet.sent > m.stamp && f.due - f.packet.sent <= 12
    const direct = all(m.queue).filter(usable)
    const flights = all(e.flights).filter((f) => f.target === m && f.packet.sent > m.stamp)
    const relay = flights.filter((f) => f.next === f.route.len && usable(f))
    const wait = flights.filter((f) => f.next < f.route.len)
    const incoming = []
    all(e.links).forEach((link, i) => {
      if (e.active.buf[i] && (link.left.source === dst || link.right.source === dst))
        incoming.push(link.left.source === dst ? link.right : link.left)
    })
    const probes = (mail) =>
      Array.from({ length: 8 }, (_, i) => mail.wire.history.buf[(t - i) % 24]).reduce((x, y) => x + y, 0)
    const other = incoming.filter((mail) => mail !== m).map(probes)
    const due = [...direct, ...relay].map((x) => x.due - t)
    out.push(
      [
        batch,
        seed,
        ticks,
        t,
        +ticks - t,
        m.source,
        dst,
        t - m.stamp,
        direct.length,
        relay.length,
        due.length ? Math.min(...due) : '',
        wait.length,
        probes(m),
        other.reduce((s, a) => s + a, 0),
        other.filter((x) => !x).length,
        incoming.length,
      ].join(','),
    )
  }
  const result = stability(+n, channel, +seed, method, +ticks)
  assert.equal(batch + ',' + result, line.trim())
  assert.equal(observed.size, Number(result.split(',')[31]))
  console.log(batch, seed, ticks, observed.size)
}
writeFileSync('_build/remaining06.csv', out.join('\n') + '\n')
