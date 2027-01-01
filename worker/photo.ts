import type { Edit } from '../shared/contracts'
import { digest, Problem } from './platform'

/** Restrict uploads to small, normalized, non-progressive JPEGs without
 * EXIF, comments, location data or embedded editing metadata. The Worker
 * checks the envelope. The app additionally re-encodes the decoded pixels. */
export function validateImage(bytes: Uint8Array) {
  const bad = () => new Problem('unsupported_image')
  if (
    bytes.length < 32 ||
    bytes.length > 491520 ||
    bytes[0] !== 255 ||
    bytes[1] !== 216 ||
    bytes.at(-2) !== 255 ||
    bytes.at(-1) !== 217
  )
    throw bad()
  const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength)
  let start = 2
  let validFrame = false
  while (start + 4 < bytes.length) {
    if (bytes[start] !== 255) throw bad()
    const marker = view.getUint8(start + 1)
    const length = view.getUint16(start + 2, false)
    if (length <= 2 || start + 2 + length > bytes.length - 2) throw bad()
    if (marker === 0xc0) {
      if (validFrame || length < 11 || view.getUint8(start + 4) !== 8) throw bad()
      const h = view.getUint16(start + 5),
        w = view.getUint16(start + 7)
      if (h < 16 || w < 16 || h > 1280 || w > 1280) throw bad()
      validFrame = true
    } else if (marker === 0xda) {
      if (!validFrame || start + 4 + length >= bytes.length) throw bad()
      // For a single scan accept byte stuffing and restart markers only.
      for (let i = start + 2 + length; i < bytes.length - 2; i++) {
        if (bytes[i] !== 255) continue
        const code = bytes[++i]
        if (code === undefined || i >= bytes.length - 2 || (code !== 0 && (code < 0xd0 || code > 0xd7)))
          throw bad()
      }
      return
    } else if (marker === 0xe0) {
      const prefix = String.fromCharCode(...bytes.slice(start + 4, start + 9))
      if (prefix !== 'JFIF\u0000' || length !== 16) throw bad()
    } else if (![0xdb, 0xc4, 0xdd].includes(marker)) {
      throw bad()
    }
    start += length + 2
  }
  throw bad()
}
export async function decodeImage(item: NonNullable<Edit['photo']>) {
  const bytes = Uint8Array.from(atob(item.base64), (x) => x.charCodeAt(0))
  if ((await digest(bytes.buffer)) !== item.digest) throw new Problem('photo_digest_mismatch')
  validateImage(bytes)
  return bytes
}
export function path(team: string, hash: string) {
  return `evidence/${encodeURIComponent(team)}/${hash}.jpg`
}
