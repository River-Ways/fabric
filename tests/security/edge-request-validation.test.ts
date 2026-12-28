import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { describe, expect, it } from 'vitest'
import { parseStrictJsonObject, rejectUnknownFields } from '../../supabase/functions/_shared/strictJsonObject'

const request = (value: unknown, contentType = 'application/json') =>
  new Request('https://avenize.test/edge', {
    method: 'POST',
    headers: { 'Content-Type': contentType },
    body: JSON.stringify(value),
  })

describe('strict edge request validation', () => {
  it('accepts only bounded JSON objects', async () => {
    const parsed = await parseStrictJsonObject(request({ capture_id: 'valid' }))
    expect(parsed).toEqual({ ok: true, value: { capture_id: 'valid' } })
  })

  it('rejects non-JSON content types, arrays and primitive JSON', async () => {
    expect(await parseStrictJsonObject(request({}, 'text/plain'))).toMatchObject({ ok: false, status: 400 })
    expect(await parseStrictJsonObject(request([]))).toMatchObject({ ok: false, status: 400 })
    expect(await parseStrictJsonObject(request(null))).toMatchObject({ ok: false, status: 400 })
  })

  it('rejects bodies exceeding the configured byte limit', async () => {
    expect(await parseStrictJsonObject(request({ question: 'long' }), 4)).toMatchObject({ ok: false, status: 413 })
  })

  it('rejects fields outside the endpoint-specific allowlist', () => {
    expect(rejectUnknownFields({ reference: 'ref_1', amount: 1 }, ['reference'])).toEqual(['amount'])
  })

  it('keeps payment reconciliation, capture processing and Sarah requests strict', () => {
    const root = process.cwd()
    const paystack = readFileSync(resolve(root, 'supabase/functions/paystack-reconcile/index.ts'), 'utf8')
    const capture = readFileSync(resolve(root, 'supabase/functions/capture-process/index.ts'), 'utf8')
    const sarah = readFileSync(resolve(root, 'supabase/functions/ask-avenize/index.ts'), 'utf8')

    expect(paystack).toContain('parseStrictJsonObject(req)')
    expect(paystack).toContain("rejectUnknownFields(body,['reference','planCode','billingCycle','currency','testReference'])")
    expect(paystack).toContain("Provide either reference or testReference, not both")
    expect(capture).toContain('parseStrictJsonObject(req)')
    expect(capture).toContain('rejectUnknownFields(body, ["capture_id"])')
    expect(capture).toContain('capture_id is invalid')
    expect(sarah).toContain('parseStrictJsonObject(req)')
    expect(sarah).toContain("rejectUnknownFields(body,['question'])")
    expect(sarah).toContain(".eq('active',true)")
  })
})
