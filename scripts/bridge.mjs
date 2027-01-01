// iOS UI tests only. This relay binds to loopback and forwards only the
// FieldOps API. Closing the relay interrupts the simulator, not the host.

import { spawn } from 'node:child_process'
import { once } from 'node:events'
import { createServer } from 'node:http'
import { setTimeout as delay } from 'node:timers/promises'
import { operator } from './operator.mjs'

const host = '127.0.0.1',
  upstream = 'http://127.0.0.1:6418'
const events = (kind, values = {}) => console.log(JSON.stringify({ kind, at: Date.now(), ...values }))
let relay
let lose = false
let worker
let stopping = false
const endpoints = new Set(['/connect', '/cut', '/drop-reply', '/compete', '/task', '/ready', '/history'])
async function checkFree(port) {
  const s = createServer()
  s.listen(port, host)
  await once(s, 'listening')
  await new Promise((resolve) => s.close(resolve))
}
async function stopRelay() {
  const previous = relay
  relay = undefined
  if (!previous) return
  const done = new Promise((resolve) => previous.close(resolve))
  previous.closeAllConnections()
  await done
  events('relay_off')
}
async function connect() {
  if (relay) return
  const next = createServer(async (req, res) => {
    if (!req.url?.startsWith('/api/') || req.headers.origin || req.headers.host !== `${host}:6518`) {
      res.writeHead(403).end()
      return
    }
    try {
      const parts = []
      let size = 0
      for await (const part of req) {
        size += part.length
        if (size > 660000) {
          res.writeHead(413).end()
          return
        }
        parts.push(part)
      }
      const headers = {}
      for (const field of ['authorization', 'content-type']) {
        const value = req.headers[field]
        if (typeof value === 'string') headers[field] = value
      }
      const result = await fetch(upstream + req.url, {
        method: req.method,
        body: parts.length ? Buffer.concat(parts) : undefined,
        headers,
        redirect: 'error',
        signal: AbortSignal.timeout(9000),
      })
      const bytes = Buffer.from(await result.arrayBuffer())
      if (lose && req.method === 'PUT' && result.status === 200) {
        lose = false
        events('response_lost')
        res.destroy()
        await stopRelay()
        return
      }
      events('exchange', {
        method: req.method,
        path: req.url.split('/photo/')[0],
        status: result.status,
      })
      res.writeHead(result.status, {
        'Content-Type': result.headers.get('content-type') ?? 'application/json',
        'Content-Length': bytes.length,
        'Cache-Control': 'no-store',
      })
      res.end(bytes)
    } catch {
      res.destroy()
    }
  })
  next.listen(6518, host)
  await once(next, 'listening')
  relay = next
  events('relay_on')
}
const controller = createServer(async (req, res) => {
  const path = req.url
  const reply = (data = { ok: true }, code = 200) => {
    res
      .writeHead(code, { 'Content-Type': 'application/json', 'Cache-Control': 'no-store' })
      .end(JSON.stringify(data))
  }
  if (path === '/health' && req.method === 'GET') {
    reply({ service: 'fieldops-test-bridge' })
    return
  }
  if (
    req.headers.host !== `${host}:6519` ||
    req.headers.origin ||
    req.method !== 'POST' ||
    req.headers['x-fieldops-test'] !== 'simulator' ||
    !path
  ) {
    reply({}, 403)
    return
  }
  try {
    if (/^\/mark\/[a-z0-9_-]{1,40}$/.test(path)) {
      events('marker', { name: path.split('/').at(-1) })
      // Optional pacing for a recording of this test. The app has no video hooks.
      if (process.env.FIELDOPS_DEMO_TIMING === '1' && !path.endsWith('before-relaunch')) {
        await delay(1750)
      }
      reply()
      return
    }
    if (!endpoints.has(path)) {
      reply({}, 404)
      return
    }
    if (path === '/cut') {
      await stopRelay()
      reply()
      return
    }
    if (path === '/connect') {
      lose = false
      await connect()
      reply()
      return
    }
    if (path === '/drop-reply') {
      lose = true
      reply()
      return
    }
    if (path === '/ready') {
      reply({ connected: !!relay })
      return
    }
    const peer = await operator(6418)
    try {
      if (path === '/compete') {
        reply(await peer.edit())
        events('peer_edit')
      }
      if (path === '/task') reply(await peer.get())
      if (path === '/history') reply(await peer.history())
    } finally {
      await peer.logout()
    }
  } catch {
    reply({ error: 'local_control_failed' }, 503)
  }
})
async function shutdown() {
  if (stopping) return
  stopping = true
  controller.close()
  controller.closeAllConnections()
  await stopRelay()
  if (worker && worker.exitCode === null && worker.signalCode === null) {
    const end = once(worker, 'exit')
    worker.kill('SIGTERM')
    await end
  }
}
for (const signal of ['SIGTERM', 'SIGINT', 'SIGHUP']) process.on(signal, () => void shutdown())
try {
  for (const port of [6418, 6518, 6519]) await checkFree(port)
  worker = spawn(process.execPath, ['scripts/local.mjs', 'test'], { stdio: 'ignore' })
  worker.once('exit', () => {
    if (!stopping) {
      process.exitCode = 1
      void shutdown()
    }
  })
  let ready = false
  for (let i = 0; i < 275 && !stopping; i++) {
    const response = await fetch(`${upstream}/api/health`, { signal: AbortSignal.timeout(800) }).catch(
      () => null,
    )
    if (response?.ok) {
      ready = true
      break
    }
    await delay(150)
  }
  if (!ready) throw Error('Missing test Worker')
  await connect()
  controller.listen(6519, host)
  await once(controller, 'listening')
  events('ready')
} catch (error) {
  await shutdown()
  throw error
}
