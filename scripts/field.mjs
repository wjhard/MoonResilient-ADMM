// Portable, bounded experiment. Only use on a trusted LAN with two consenting participants.
import { createSocket } from 'node:dgram'
import { isIPv4 } from 'node:net'
import { once } from 'node:events'
import { performance } from 'node:perf_hooks'
import assert from 'node:assert/strict'
import { fork } from 'node:child_process'
import { fileURLToPath } from 'node:url'
import {
  udpInit,
  udpOffer,
  udpReceive,
  udpResult,
  retryInit,
  retryWait,
  retrySample,
  retryTimeout,
} from './peer.mjs'

const [mode = 'self-test', local, remote, run] = process.argv.slice(2)
const localOnly = mode === 'self-test' || mode === 'loop-worker'
const host = localOnly ? '127.0.0.1' : local
const peer = localOnly ? '127.0.0.1' : remote
const label = localOnly ? 'loopback' : run
const trusted = (ip) => isIPv4(ip) && /^(10\.|192\.168\.|172\.(1[6-9]|2[0-9]|3[01])\.)/.test(ip)
if (!localOnly) {
  assert(
    ['serve', 'run'].includes(mode) && trusted(host) && trusted(peer) && host !== peer,
    'Use node field.mjs serve|run <this-private-IPv4> <other-private-IPv4> <run-ID>',
  )
  assert(
    /^[a-zA-Z0-9_-]{6,48}$/.test(label ?? ''),
    'Supply the same fresh 6–48 character run ID on both ends',
  )
}
const server = mode === 'serve' || mode === 'loop-worker'
const prefix = 'MR3/' + label + '/'
const wrap = (quote) => Buffer.from(prefix + quote)
function read(buf) {
  if (buf.length > 256) return ''
  const data = buf.toString('utf8')
  return data.startsWith(prefix) ? data.slice(prefix.length) : ''
}
const socket = createSocket('udp4')
const connect = async (port) => {
  socket.connect(port, peer)
  await once(socket, 'connect')
}
const limit = 600
const network = localOnly ? 'loopback' : 'private-address pair'
let attempts = 0,
  suppressed = 0,
  duplicates = 0
let bytesSent = 0,
  bytesReceived = 0
let child
const deadline = setTimeout(() => {
  throw Error('UDP run missed its 180-second deadline')
}, 180000)

function listen() {
  return new Promise((resolve, reject) => {
    let last = '',
      lastRound = 0,
      grace
    socket.once('error', reject)
    socket.on('message', (buf) => {
      const incoming = read(buf)
      if (!incoming) return
      const reply = udpReceive(incoming)
      if (!reply) return
      bytesReceived += buf.length
      const repeat = incoming === last
      if (repeat) duplicates++
      else {
        last = incoming
        lastRound++
      }
      // Withhold the first response after every 40th commit, including the last one.
      if (localOnly && !repeat && lastRound % 40 === 0) {
        suppressed++
        return
      }
      const outgoing = wrap(reply)
      bytesSent += outgoing.length
      socket.send(outgoing)
      if (lastRound === limit && !grace)
        grace = setTimeout(() => resolve({ rounds: lastRound, duplicates, suppressed }), 8500)
    })
  })
}

function exchange(buf) {
  return new Promise((resolve, reject) => {
    const start = performance.now()
    let timer,
      tries = 0
    const finish = (err) => {
      clearTimeout(timer)
      socket.off('message', receive)
      socket.off('error', finish)
      if (err) reject(err)
      else resolve()
    }
    const receive = (data) => {
      const reply = read(data)
      if (reply && udpReceive(reply)) {
        bytesReceived += data.length
        if (tries === 1) retrySample(performance.now() - start)
        finish()
      }
    }
    const send = () => {
      if (tries === 8) return finish(Error('No valid reply after eight attempts'))
      if (tries) retryTimeout()
      tries++
      attempts++
      bytesSent += buf.length
      socket.send(buf)
      timer = setTimeout(send, retryWait())
    }
    socket.on('message', receive)
    socket.once('error', finish)
    send()
  })
}

try {
  if (mode === 'loop-worker') assert(process.send, 'Only the self-test can launch this mode')
  retryInit()
  udpInit(server ? 1 : 0)
  socket.bind(localOnly ? 0 : server ? 43711 : 43710, host)
  await once(socket, 'listening')
  if (server) {
    await connect(localOnly ? Number(local) : 43710)
    const result = listen()
    if (localOnly) process.send(socket.address().port)
    else console.error('Ready for one peer. End the experiment with Ctrl+C.')
    const stats = await result
    const allocation = JSON.parse(udpResult())
    if (localOnly) {
      assert.equal(stats.suppressed, 15)
      assert(stats.duplicates >= 15)
      process.send({ ...stats, allocation, bytesSent, bytesReceived })
    } else {
      const maxError = Math.max(Math.abs(allocation[0] - 5), Math.abs(allocation[1] - 3))
      console.log(
        JSON.stringify({
          network,
          role: 'serve',
          experiment: label,
          transport: 'UDP',
          ...stats,
          allocation,
          bytesSent,
          bytesReceived,
          maxError,
          success: maxError < 1e-9,
        }),
      )
      if (!(maxError < 1e-9)) process.exitCode = 1
    }
  } else {
    let finished
    if (localOnly) {
      child = fork(fileURLToPath(import.meta.url), ['loop-worker', String(socket.address().port)], {
        windowsHide: true,
      })
      const [port] = await once(child, 'message')
      finished = once(child, 'message')
      await connect(port)
    } else await connect(43711)
    const times = []
    for (let i = 0; i < limit; i++) {
      const packet = wrap(udpOffer())
      const start = performance.now()
      await exchange(packet)
      times.push(performance.now() - start)
    }
    times.sort((a, b) => a - b)
    const allocation = JSON.parse(udpResult())
    const maxError = Math.max(Math.abs(allocation[0] - 5), Math.abs(allocation[1] - 3))
    let injected = 0
    if (localOnly) {
      const [stats] = await finished
      injected = stats.suppressed
      assert.deepEqual(stats.allocation, allocation)
      assert.equal(stats.rounds, limit)
      assert(stats.bytesReceived <= bytesSent && stats.bytesSent >= bytesReceived)
      assert(attempts >= limit + 15)
      assert(maxError < 1e-9)
    }
    console.log(
      JSON.stringify({
        network,
        transport: 'UDP',
        role: 'run',
        experiment: label,
        rounds: limit,
        attempts,
        bytesSent,
        bytesReceived,
        finalTimeoutMs: retryWait(),
        retries: attempts - limit,
        withheldResponses: injected,
        allocation,
        maxError,
        success: maxError < 1e-9,
        medianRoundMs: times[299],
        p95RoundMs: times[569],
        p99RoundMs: times[593],
      }),
    )
    if (!(maxError < 1e-9)) process.exitCode = 1
  }
} finally {
  clearTimeout(deadline)
  socket.close()
  if (child?.connected) child.disconnect()
}
