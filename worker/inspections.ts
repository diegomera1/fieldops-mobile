import { allowed, edit, digest as hash, type Inspection, id } from '../shared/contracts'
import { decodeImage, path } from './photo'
import { digest, json, Problem, type RequestContext } from './platform'

const columns = `SELECT t.id,t.title,t.asset,t.location,t.instruction,t.unit,t.target_low targetLow,t.target_high targetHigh,t.revision,
 t.result,t.reading,t.note,t.digest,t.modified,p.name author FROM inspections t LEFT JOIN profiles p ON p.id=t.author`

export async function list(c: RequestContext) {
  const user = c.get('profile')
  const rows = await c.env.DB.prepare(`${columns} WHERE t.team=? ORDER BY t.priority,t.id`)
    .bind(user.team)
    .all<Inspection>()
  return { profile: user, tasks: rows.results }
}
export async function load(c: RequestContext) {
  const key = id.parse(c.req.param('id'))
  const row = await c.env.DB.prepare(`${columns} WHERE t.team=? AND t.id=?`)
    .bind(c.get('profile').team, key)
    .first<Inspection>()
  if (!row) throw new Problem('task_not_found', 404)
  return row
}
export async function photo(c: RequestContext) {
  const item = await load(c)
  const key = hash.parse(c.req.param('digest'))
  if (item.digest !== key) throw new Problem('photo_not_found', 404)
  const stored = await c.env.PHOTOS.get(path(c.get('profile').team, key))
  if (!stored || stored.size > 491520) throw new Problem('photo_unavailable', 503)
  const raw = await stored.arrayBuffer()
  if ((await digest(raw)) !== key) throw new Problem('integrity_failure', 503)
  c.header('Content-Type', 'image/jpeg')
  c.header('ETag', `"${key}"`)
  return c.body(raw)
}

type Ack = { fingerprint: string; snapshot: string }
export async function update(c: RequestContext) {
  const user = c.get('profile')
  const current = await load(c)
  const op = edit.parse(await json(c, 660000))
  const picture = op.photo ? await decodeImage(op.photo) : null
  const stamp = await digest(
    JSON.stringify([
      current.id,
      op.baseRevision,
      op.result,
      op.reading,
      op.note,
      op.photo?.digest ?? null,
    ]),
  )
  const previous = () =>
    c.env.DB.prepare('SELECT fingerprint,snapshot FROM operations WHERE profile_id=? AND key=?')
      .bind(user.id, op.operation)
      .first<Ack>()
  function reply(ack: Ack, replayed: boolean) {
    if (ack.fingerprint !== stamp) throw new Problem('operation_reused', 409)
    return c.json({ task: JSON.parse(ack.snapshot) as Inspection, replayed })
  }
  const prior = await previous()
  if (prior) return reply(prior, true)
  if (current.revision !== op.baseRevision) return c.json({ error: 'version_conflict', current }, 409)
  if (!allowed(op.result, op.reading, current)) throw new Problem('attention_required')
  if (picture && op.photo) {
    await c.env.PHOTOS.put(path(user.team, op.photo.digest), picture, {
      sha256: op.photo.digest,
      httpMetadata: { contentType: 'image/jpeg' },
    })
  }
  const result = await c.env.DB.prepare(`UPDATE inspections SET revision=revision+1,
    result=?,reading=?,note=?,digest=COALESCE(?,CASE WHEN reading=? THEN digest END),author=?,modified=?,operation=?,fingerprint=?
    WHERE id=? AND team=? AND revision=? AND NOT EXISTS (
       SELECT 1 FROM operations WHERE profile_id=? AND key=?
    ) RETURNING revision`)
    .bind(
      op.result,
      op.reading,
      op.note,
      op.photo?.digest ?? null,
      op.reading,
      user.id,
      Date.now(),
      op.operation,
      stamp,
      current.id,
      user.team,
      op.baseRevision,
      user.id,
      op.operation,
    )
    .first()
  const ack = await previous()
  if (ack) return reply(ack, !result)
  if (result) throw new Problem('acknowledgement_missing', 503)
  return c.json({ error: 'version_conflict', current: await load(c) }, 409)
}

export async function history(c: RequestContext) {
  const item = await load(c)
  const result = await c.env.DB.prepare(`SELECT o.revision, o.modified, p.name author,
    json_extract(o.snapshot,'$.result') result,json_extract(o.snapshot,'$.reading') reading
    FROM operations o JOIN profiles p ON p.id=o.profile_id WHERE o.inspection_id=? ORDER BY o.revision DESC LIMIT 20`)
    .bind(item.id)
    .all()
  return { changes: result.results }
}
