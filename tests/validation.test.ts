/// <reference types="node" />
import { createHash, randomUUID } from 'node:crypto'
import { readFileSync } from 'node:fs'
import { expect, it } from 'vitest'
import { allowed, edit } from '../shared/contracts'
import { decodeImage, validateImage } from '../worker/photo'

const image = readFileSync('tests/fixtures/dial.jpg')
const base = {
  operation: randomUUID(),
  baseRevision: 1,
  result: 'checked',
  reading: 44,
  note: 'Synthetic dial check',
}
it('validates and normalizes an inspection update', () => {
  expect(edit.parse({ ...base, note: '  Clear test gauge.  ' }).note).toBe('Clear test gauge.')
  for (const key of [
    { note: '  ' },
    { note: 'x'.repeat(481) },
    { note: 'abc\u0000' },
    { baseRevision: 0 },
    { reading: 4.3 },
    { reading: -1 },
    { reading: 1000 },
    { result: 'scheduled' },
    { team: 'fake' },
  ]) {
    expect(edit.safeParse({ ...base, ...key }).success).toBe(false)
  }
})
it('requires attention outside inclusive fixture limits', () => {
  const range = { targetLow: 35, targetHigh: 65 }
  expect(allowed('checked', 35, range)).toBe(true)
  expect(allowed('checked', 65, range)).toBe(true)
  expect(allowed('checked', 66, range)).toBe(false)
  expect(allowed('attention', 32, range)).toBe(true)
})
it('accepts the synthetic JPEG and rejects a changed digest', async () => {
  const correct = {
    base64: image.toString('base64'),
    digest: createHash('sha256').update(image).digest('hex'),
  }
  expect(Buffer.from(await decodeImage(correct)).equals(image)).toBe(true)
  await expect(decodeImage({ ...correct, digest: '0'.repeat(64) })).rejects.toThrow(
    'photo_digest_mismatch',
  )
})
it('blocks photo metadata, impossible lengths and appended content', () => {
  expect(() => validateImage(image.subarray(0, -2))).toThrow('unsupported_image')
  for (const marker of [0xe1, 0xed, 0xfe, 0xe2]) {
    const unsafe = Buffer.concat([
      image.subarray(0, 2),
      Buffer.from([255, marker, 0, 4, 33, 88]),
      image.subarray(2),
    ])
    expect(() => validateImage(unsafe)).toThrow('unsupported_image')
  }
  expect(() => validateImage(Buffer.concat([image, image]))).toThrow('unsupported_image')
  const length = Buffer.from(image)
  length.writeUInt16BE(65535, 4)
  expect(() => validateImage(length)).toThrow('unsupported_image')
})
