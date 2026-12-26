import { describe, expect, it } from 'vitest'
import { parseStrictJsonObject, rejectUnknownFields } from '../../supabase/functions/_shared/strictJsonObject'

function request(body: string, contentType = 'application/json') {
  return new Request('https://example.test/edge', {
    method: 'POST',
    headers: { 'content-type': contentType },
    body,
  })
}

describe('strict JSON request boundary', () => {
  it('accepts a bounded JSON object', async () => {
    const result = await parseStrictJsonObject(request('{"question":"cash flow"}'))
    expect(result).toEqual({ ok: true, value: { question: 'cash flow' } })
  })

  it('rejects non-JSON content types', async () => {
    const result = await parseStrictJsonObject(request('question=cash', 'application/x-www-form-urlencoded'))
    expect(result).toMatchObject({ ok: false, status: 400 })
  })

  it('rejects malformed JSON', async () => {
    const result = await parseStrictJsonObject(request('{"question":'))
    expect(result).toMatchObject({ ok: false, status: 400 })
  })

  it('rejects arrays and scalar JSON values', async () => {
    await expect(parseStrictJsonObject(request('[]'))).resolves.toMatchObject({ ok: false, status: 400 })
    await expect(parseStrictJsonObject(request('null'))).resolves.toMatchObject({ ok: false, status: 400 })
  })

  it('rejects bodies above the configured byte limit while streaming', async () => {
    const result = await parseStrictJsonObject(request('{"q":"long"}'), 5)
    expect(result).toMatchObject({ ok: false, status: 413 })
  })

  it('rejects unknown fields without modifying the request object', () => {
    const body = { question: 'cash flow', role: 'owner' }
    expect(rejectUnknownFields(body, ['question'])).toEqual(['role'])
    expect(body).toEqual({ question: 'cash flow', role: 'owner' })
  })
})
