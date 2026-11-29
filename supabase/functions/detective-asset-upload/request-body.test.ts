import { describe, expect, it } from 'vitest'
import { readBytesLimited } from './request-body'

function body(...parts: Uint8Array[]): ReadableStream<Uint8Array> {
  return new ReadableStream({
    start(controller) {
      for (const part of parts) controller.enqueue(part)
      controller.close()
    }
  })
}

describe('readBytesLimited', () => {
  it('joins chunked bodies', async () => {
    const result = await readBytesLimited(body(new Uint8Array([1, 2]), new Uint8Array([3])), 10)
    expect(Array.from(result)).toEqual([1, 2, 3])
  })

  it('accepts a body exactly at the limit', async () => {
    await expect(readBytesLimited(body(new Uint8Array(16)), 16)).resolves.toHaveLength(16)
  })

  it('aborts a body that exceeds the limit even when it arrives in chunks', async () => {
    await expect(readBytesLimited(body(new Uint8Array(10), new Uint8Array(10)), 15)).rejects.toThrow('request_too_large')
  })

  it('treats an absent body as empty', async () => {
    await expect(readBytesLimited(null, 10)).resolves.toHaveLength(0)
  })
})
