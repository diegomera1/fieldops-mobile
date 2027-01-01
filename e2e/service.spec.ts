import { createHash, randomUUID } from 'node:crypto'
import { readFileSync } from 'node:fs'
import { type APIRequestContext, expect, test } from '@playwright/test'
import type { Inspection, Login, Profile } from '../shared/contracts'

const image = readFileSync('tests/fixtures/dial.jpg')
const photo = {
  digest: createHash('sha256').update(image).digest('hex'),
  base64: image.toString('base64'),
}
type Offer = { profile: Profile; ticket: string }
const base = '/api/tasks/'
async function invitation(c: APIRequestContext, id: string) {
  const { profiles } = (await (await c.get('/api/profiles')).json()) as { profiles: Offer[] }
  const option = profiles.find((o) => o.profile.id === id)
  if (!option) throw Error('Profile not available')
  return { id, ticket: option.ticket }
}
async function login(c: APIRequestContext, id = 'ines') {
  const data = await invitation(c, id)
  const r = await c.post('/api/session', { data })
  expect(r.status()).toBe(201)
  const current: Login = await r.json()
  return { Authorization: `Bearer ${current.token}` }
}
const change = (baseRevision = 1) => ({
  baseRevision,
  operation: randomUUID(),
  result: 'checked',
  reading: 52,
  note: 'Checked sample dial.',
})
test('a ticket is single-use, identity-bound and the issued session is revocable', async ({
  request: c,
}) => {
  const data = await invitation(c, 'ines')
  expect((await c.post('/api/session', { data: { ...data, id: 'marco' } })).status()).toBe(401)
  const pair = await Promise.all([c.post('/api/session', { data }), c.post('/api/session', { data })])
  expect(pair.map((r) => r.status()).sort()).toEqual([201, 401])
  const result = pair.find((r) => r.status() === 201)
  if (!result) throw Error('No session')
  const headers = { Authorization: `Bearer ${(await result.json()).token}` }
  const answer = await c.get('/api/tasks', { headers })
  expect((await answer.json()).tasks).toHaveLength(4)
  expect((await c.delete('/api/session', { headers })).status()).toBe(204)
  expect((await c.get('/api/tasks', { headers })).status()).toBe(401)
  expect(
    (await c.get('/api/profiles', { headers: { Origin: 'https://invalid.example' } })).status(),
  ).toBe(403)
})
test('unauthenticated and cross-team access is denied on details, updates, history and evidence', async ({
  request: c,
}) => {
  const path = `${base}qb-01`
  const headers = await login(c, 'jules')
  const local = await c.get('/api/tasks', { headers })
  const { tasks } = (await local.json()) as { tasks: Inspection[] }
  expect(tasks.length).toBe(2)
  expect(tasks.every((i) => i.id.startsWith('pa-'))).toBe(true)
  for (const suffix of ['', '/history', `/photo/${photo.digest}`]) {
    expect((await c.get(path + suffix)).status()).toBe(401)
    expect((await c.get(path + suffix, { headers })).status()).toBe(404)
  }
  expect((await c.put(path, { headers, data: change() })).status()).toBe(404)
})
test('one concurrent commit, explicit conflict, reviewed retry and exact R2 photo bytes', async ({
  request: c,
}) => {
  const a = await login(c),
    b = await login(c, 'marco')
  const path = `${base}qb-01`
  const input = { ...change(), photo }
  const results = await Promise.all([
    c.put(path, { headers: a, data: input }),
    c.put(path, { headers: b, data: change() }),
  ])
  expect(results.map((r) => r.status()).sort()).toEqual([200, 409])
  const loser = await results.find((r) => r.status() === 409)?.json()
  expect(loser.error).toBe('version_conflict')
  expect(loser.current.revision).toBe(2)
  const review = {
    ...change(2),
    result: 'attention',
    reading: 75,
    photo,
    note: 'Rechecked after comparing both versions.',
  }
  const saved = await c.put(path, { headers: a, data: review })
  expect(saved.status()).toBe(200)
  const { task } = await saved.json()
  expect(task.revision).toBe(3)
  expect(task.digest).toBe(photo.digest)
  const file = await c.get(`${path}/photo/${task.digest}`, { headers: b })
  expect(file.status()).toBe(200)
  expect((await file.body()).equals(image)).toBe(true)
  const blocked = await c.get(`${path}/photo/${task.digest}`, { headers: await login(c, 'jules') })
  expect(blocked.status()).toBe(404)
  const timeline = await c.get(`${path}/history`, { headers: b })
  expect((await timeline.json()).changes.map((ch: { revision: number }) => ch.revision)).toEqual([3, 2])
})
test('response loss and later edits return the exact original acknowledgement', async ({
  request: c,
}) => {
  const headers = await login(c)
  const body = { ...change(), reading: 258 }
  const path = `${base}qb-02`
  const pair = await Promise.all([
    c.put(path, { headers, data: body }),
    c.put(path, { headers, data: body }),
  ])
  expect(pair.map((r) => r.status())).toEqual([200, 200])
  const rows = await Promise.all(pair.map((r) => r.json()))
  expect(rows.map((r) => r.replayed).sort()).toEqual([false, true])
  expect(rows[0].task).toEqual(rows[1].task)
  const second = { ...change(2), reading: 299 }
  expect((await c.put(path, { headers, data: second })).status()).toBe(200)
  const again = await c.put(path, { headers, data: body })
  expect((await again.json()).task).toEqual(rows[0].task)
  const altered = await c.put(path, { headers, data: { ...body, note: 'Different contents' } })
  expect(altered.status()).toBe(409)
  expect((await altered.json()).error).toBe('operation_reused')
  const current = await c.get(path, { headers })
  expect((await current.json()).task.reading).toBe(299)
})
test('invalid inputs do not change the record or add photo entries', async ({ request: c }) => {
  const headers = await login(c),
    path = `${base}qb-03`
  for (const bad of [
    { note: '' },
    { reading: 800 },
    { photo: { ...photo, digest: 'a'.repeat(64) } },
    { reading: -20 },
    { profile: 'jules' },
  ]) {
    expect((await c.put(path, { headers, data: { ...change(), ...bad } })).status()).toBe(422)
  }
  expect((await (await c.get(path, { headers })).json()).task.revision).toBe(1)
  expect((await c.get(`${path}/photo/${photo.digest}`, { headers })).status()).toBe(404)
  expect(
    (await c.put(path, { headers, data: { ...change(), note: 'z'.repeat(670000) } })).status(),
  ).toBe(413)
})

test('an older photo is retained on an unchanged value and never reassigned to a new reading', async ({
  request: c,
}) => {
  const headers = await login(c)
  const path = `${base}qb-04`
  const data = { ...change(), reading: 99, photo }
  expect((await c.put(path, { headers, data })).status()).toBe(200)
  const same = await c.put(path, { headers, data: { ...change(2), reading: 99 } })
  expect((await same.json()).task.digest).toBe(photo.digest)
  const changed = await c.put(path, { headers, data: { ...change(3), reading: 97 } })
  expect((await changed.json()).task.digest).toBeNull()
  expect((await c.get(`${path}/photo/${photo.digest}`, { headers })).status()).toBe(404)
  const original = await c.put(path, { headers, data })
  expect((await original.json()).task.digest).toBe(photo.digest)
})
