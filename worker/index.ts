import { Hono } from 'hono'
import { z } from 'zod'
import { identify, login, offers } from './access'
import { history, list, load, photo, update } from './inspections'
import { Problem, type Service } from './platform'

const app = new Hono<Service>()
const failure = (error: string, status: number) =>
  Response.json({ error }, { status, headers: { 'Cache-Control': 'no-store' } })
app.onError((e) => {
  if (e instanceof Problem) return failure(e.reason, e.status)
  if (e instanceof z.ZodError) return failure('invalid_input', 422)
  console.warn(JSON.stringify({ event: 'storage_error', kind: e.name }))
  return failure('storage_unavailable', 503)
})
app.use('/api/*', async (c, next) => {
  if (
    c.env.LOCAL_DEMO !== 'enabled' ||
    !['127.0.0.1', 'localhost'].includes(new URL(c.req.url).hostname)
  )
    return failure('loopback_required', 403)
  if (c.req.header('Origin') || c.req.header('Sec-Fetch-Site') === 'cross-site')
    return failure('native_only', 403)
  c.header('Cache-Control', 'no-store')
  c.header('X-Content-Type-Options', 'nosniff')
  await next()
})
app.get('/api/health', (c) => c.json({ service: 'fieldops', mode: 'local-only' }))
app.get('/api/profiles', async (c) => c.json(await offers(c)))
app.post('/api/session', async (c) => c.json(await login(c), 201))
app.use('/api/*', async (c, next) => {
  await identify(c)
  await next()
})
app.delete('/api/session', async (c) => {
  await c.env.DB.prepare('DELETE FROM sessions WHERE hashed=?').bind(c.get('hashed')).run()
  return c.body(null, 204)
})
app.get('/api/tasks', async (c) => c.json(await list(c)))
app.get('/api/tasks/:id', async (c) => c.json({ task: await load(c) }))
app.put('/api/tasks/:id', update)
app.get('/api/tasks/:id/photo/:digest', photo)
app.get('/api/tasks/:id/history', async (c) => c.json(await history(c)))
app.notFound(() => failure('not_found', 404))
export default app
