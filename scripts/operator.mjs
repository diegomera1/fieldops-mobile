import { randomUUID } from 'node:crypto'
export const base = (port) => {
  if (![6218, 6418].includes(port)) throw Error('Only the local servers are supported')
  return `http://127.0.0.1:${port}/api`
}
export async function operator(port = 6218, id = 'marco') {
  const host = base(port)
  let token
  async function request(path, method = 'GET', body) {
    const headers = {}
    if (token) headers.Authorization = `Bearer ${token}`
    if (body) headers['Content-Type'] = 'application/json'
    const res = await fetch(host + path, {
      method,
      headers,
      body: body ? JSON.stringify(body) : undefined,
      redirect: 'error',
      signal: AbortSignal.timeout(6500),
    })
    if (!res.ok) throw Error(`Local operation HTTP ${res.status}`)
    return res.status === 204 ? null : res.json()
  }
  const profile = (await request('/profiles')).profiles.find((item) => item.profile.id === id)
  if (!profile) throw Error('Missing fictional profile')
  token = (await request('/session', 'POST', { id, ticket: profile.ticket })).token
  return {
    get: () => request('/tasks/qb-01'),
    logout: () => request('/session', 'DELETE'),
    edit: async () => {
      const { task } = await request('/tasks/qb-01')
      const response = await request('/tasks/qb-01', 'PUT', {
        baseRevision: task.revision,
        operation: randomUUID(),
        result: 'checked',
        reading: 48,
        note: 'Seal replaced during the shift.',
      })
      return { id: task.id, revision: response.task.revision, author: response.task.author }
    },
    history: () => request('/tasks/qb-01/history'),
  }
}
