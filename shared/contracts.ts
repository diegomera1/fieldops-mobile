import { z } from 'zod'
export const id = z.string().regex(/^[a-z]{2}-\d{2}$/)
export const digest = z.string().regex(/^[a-f0-9]{64}$/)
export const grant = z.strictObject({ id: z.enum(['ines', 'marco', 'jules']), ticket: digest })
export const edit = z.strictObject({
  operation: z.string().uuid(),
  baseRevision: z.number().int().min(1).max(1000000),
  result: z.enum(['checked', 'attention']),
  reading: z.number().int().min(0).max(999),
  note: z
    .string()
    .trim()
    .min(3)
    .max(480)
    .refine((v) =>
      Array.from(v).every((c) => c === '\n' || (c.charCodeAt(0) >= 32 && c.charCodeAt(0) !== 127)),
    ),
  photo: z
    .strictObject({
      digest,
      base64: z.string().min(32).max(655360).base64(),
    })
    .optional(),
})
export type Edit = z.infer<typeof edit>
export type Profile = { id: string; name: string; team: string; title: string }
export type Inspection = {
  id: string
  title: string
  asset: string
  location: string
  instruction: string
  unit: string
  targetLow: number
  targetHigh: number
  revision: number
  result: 'scheduled' | 'checked' | 'attention'
  reading: number | null
  note: string
  digest: string | null
  modified: number
  author: string | null
}
export type Login = { profile: Profile; token: string; expires: number }
export function allowed(
  result: Edit['result'],
  reading: number,
  record: Pick<Inspection, 'targetLow' | 'targetHigh'>,
) {
  return result === 'attention' || (record.targetLow <= reading && reading <= record.targetHigh)
}
