// Integration check: independent MoonBit peers behind a synchronous TCP relay.
// Node provides I/O, orchestration and assertions. The edge updates run in MoonBit.
import { fork, execFileSync } from 'node:child_process'
import { once } from 'node:events'
import { createServer, createConnection } from 'node:net'
import { createInterface } from 'node:readline'
import { fileURLToPath } from 'node:url'
import { copyFileSync } from 'node:fs'
import assert from 'node:assert/strict'
const host = '127.0.0.1'
const root = fileURLToPath(new URL('../', import.meta.url))
const worker = process.argv[2] === 'worker'
if (!worker) {
  for (const pkg of ['loopback', 'benchmarks']) {
    execFileSync('moon', ['build', pkg, '--target', 'js', '--release'], { cwd: root })
    copyFileSync(
      root + '_build/js/release/build/' + pkg + '/' + pkg + '.js',
      root + '_build/' + pkg + '.mjs',
    )
  }
}
const api = await import('../_build/loopback.mjs')
const send = (socket, obj) => socket.write(JSON.stringify(obj) + '\n')
const read = (socket) => createInterface({ input: socket, crlfDelay: Infinity })[Symbol.asyncIterator]()
if (worker) {
  const id = Number(process.argv[3])
  api.init(id)
  const server = createServer({ noDelay: true }, async (socket) => {
    server.close()
    try {
      for await (const line of read(socket)) {
        const [t, offers] = JSON.parse(line)
        if (t > 1) assert(api.commit(t - 1, JSON.stringify(offers)))
        if (t === 601) {
          send(socket, [t, id])
          break
        }
        const [price, x] = JSON.parse(api.offer(t))
        send(socket, [t, id, price, x])
      }
    } finally {
      socket.end()
    }
  })
  server.listen(0, host)
  await once(server, 'listening')
  process.send(server.address().port)
  process.on('disconnect', () => process.exit(0))
} else {
  const ref = await import('../_build/benchmarks.mjs')
  const children = [],
    sockets = []
  const deadline = setTimeout(() => {
    for (const socket of sockets) socket.destroy()
    for (const child of children) child.kill()
    throw Error('loopback test exceeded 45 seconds')
  }, 45000)
  try {
    const peers = await Promise.all(
      Array.from({ length: 6 }, async (_, id) => {
        const child = fork(fileURLToPath(import.meta.url), ['worker', String(id)], { windowsHide: true })
        children.push(child)
        const [port] = await once(child, 'message')
        const socket = createConnection({ host, port, noDelay: true })
        sockets.push(socket)
        await once(socket, 'connect')
        const incoming = read(socket)
        return async (t, offers) => {
          send(socket, [t, offers])
          const line = await incoming.next()
          assert(!line.done)
          const [round, source, price, x] = JSON.parse(line.value)
          assert.equal(round, t)
          assert.equal(source, id)
          return { source, price, x }
        }
      }),
    )
    ref.start('outage', 0, 6, 1009, 0.02)
    let inbox = peers.map(() => []),
      maxError = 0,
      forwarded = 0
    for (let t = 1; t <= 600; t++) {
      const out = await Promise.all(peers.map((peer, i) => peer(t, inbox[i])))
      inbox = peers.map(() => [])
      for (const { a, b } of JSON.parse(api.links(t))) {
        inbox[a].push({ source: b, price: out[b].price })
        inbox[b].push({ source: a, price: out[a].price })
        forwarded += 2
      }
      // Independent comparison after each round. Never feed reference values to the relay.
      ref.advance(t)
      const frame = JSON.parse(ref.trace())
      for (const { source, x } of out) maxError = Math.max(maxError, Math.abs(frame.nodes[source].x - x))
    }
    await Promise.all(peers.map((peer, i) => peer(601, inbox[i])))
    const r = JSON.parse(ref.result())
    assert.equal(forwarded, 7040)
    assert.equal(r.frame.sent, forwarded)
    assert(maxError < 1e-9 && r.frame.converged && r.kkt <= 0.001)
    console.log(
      JSON.stringify({ transport: 'TCP loopback', peers: 6, rounds: 600, forwarded, maxError, kkt: r.kkt }),
    )
  } finally {
    clearTimeout(deadline)
    for (const socket of sockets) socket.destroy()
    for (const child of children) if (child.connected) child.disconnect()
  }
}
