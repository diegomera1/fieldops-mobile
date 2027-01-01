import { grant, type Profile } from '../shared/contracts'
import { digest, json, Problem, type RequestContext, random } from './platform'

export async function offers(c: RequestContext) {
  const db = c.env.DB
  const rows = await db.prepare('SELECT id,name,team,title FROM profiles ORDER BY id').all<Profile>()
  const list = rows.results.map((r) => ({ profile: r, ticket: random() }))
  const now = Date.now()
  const grants = await Promise.all(
    list.map(async (o) =>
      db
        .prepare('INSERT INTO tickets VALUES (?,?,?)')
        .bind(await digest(o.ticket), o.profile.id, now + 120000),
    ),
  )
  await db.batch([
    db.prepare('DELETE FROM tickets WHERE expires<=?').bind(now),
    db.prepare('DELETE FROM sessions WHERE expires<=?').bind(now),
    ...grants,
  ])
  return { profiles: list }
}
export async function login(c: RequestContext) {
  const input = grant.parse(await json(c))
  const key = await digest(input.ticket)
  const token = random()
  const expires = Date.now() + 8 * 3600000
  const db = c.env.DB
  const [created] = await db.batch([
    db
      .prepare(`INSERT INTO sessions SELECT ?,profile_id,? FROM tickets WHERE hashed=? AND profile_id=? AND expires>?
    RETURNING profile_id`)
      .bind(await digest(token), expires, key, input.id, Date.now()),
    db.prepare('DELETE FROM tickets WHERE hashed=? AND profile_id=?').bind(key, input.id),
  ])
  if (!created?.results.length) throw new Problem('ticket_expired', 401)
  const profile = await db
    .prepare('SELECT id,name,team,title FROM profiles WHERE id=?')
    .bind(input.id)
    .first<Profile>()
  if (!profile) throw new Problem('profile_missing', 401)
  return { profile, token, expires }
}
export async function identify(c: RequestContext) {
  const value = c.req.header('Authorization')
  if (!value || !/^Bearer [a-f0-9]{64}$/.test(value)) throw new Problem('session_required', 401)
  const key = await digest(value.slice(7))
  const profile = await c.env.DB.prepare(`SELECT p.id,p.name,p.team,p.title FROM profiles p
   JOIN sessions s ON s.profile_id=p.id WHERE s.hashed=? AND s.expires>?`)
    .bind(key, Date.now())
    .first<Profile>()
  if (!profile) throw new Problem('session_expired', 401)
  c.set('hashed', key)
  c.set('profile', profile)
}
