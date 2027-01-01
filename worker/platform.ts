import type { Context } from 'hono'
import type { Profile } from '../shared/contracts'
export type Bindings = { LOCAL_DEMO: string; DB: D1Database; PHOTOS: R2Bucket }
export type Service = { Bindings: Bindings; Variables: { profile: Profile; hashed: string } }
export type RequestContext = Context<Service>
export class Problem extends Error {
  constructor(
    public reason: string,
    public status = 422,
  ) {
    super(reason)
  }
}
export const random = () => (crypto.randomUUID() + crypto.randomUUID()).replaceAll('-', '')
export async function digest(data: string | ArrayBuffer) {
  const bytes = typeof data === 'string' ? new TextEncoder().encode(data) : data
  const result = new Uint8Array(await crypto.subtle.digest('SHA-256', bytes))
  return Array.from(result, (x) => x.toString(16).padStart(2, '0')).join('')
}
export async function json(ctx: RequestContext, limit = 2048): Promise<unknown> {
  if (ctx.req.header('Content-Type')?.split(';')[0] !== 'application/json')
    throw new Problem('json_required', 415)
  const length = Number(ctx.req.header('Content-Length'))
  if (!Number.isSafeInteger(length) || length < 1 || length > limit)
    throw new Problem('invalid_size', 413)
  const raw = await ctx.req.arrayBuffer()
  if (raw.byteLength !== length) throw new Problem('invalid_size', 400)
  try {
    return JSON.parse(new TextDecoder('utf-8', { fatal: true }).decode(raw)) as unknown
  } catch {
    throw new Problem('invalid_json', 400)
  }
}
