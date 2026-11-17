import { assertEquals, assertThrows, assertRejects } from 'https://deno.land/std@0.224.0/assert/mod.ts'
import { readBoundedRequestBody } from './boundedRequest.ts'
import { resolveSelectedBusinessMembership } from './businessMemoryMembership.ts'

function validUuid(value: unknown): value is string {
  return typeof value === 'string' &&
    /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(value)
}

function cleanText(value: unknown, max: number): string {
  if (typeof value !== 'string') return ''
  return value.normalize('NFKC').replace(/\u0000/g, '').trim().slice(0, max)
}

function getEmbedding(payload: unknown): number[] {
  if (typeof payload !== 'object' || payload === null || !('result' in payload)) throw new Error('invalid response')
  const result = (payload as { result?: { data?: unknown } }).result
  const data = result?.data
  const vector = Array.isArray(data) && Array.isArray(data[0]) ? data[0] : data
  if (!Array.isArray(vector) || vector.length !== 1024) throw new Error('invalid dimensions')
  const values = vector.map(Number)
  if (values.some((value) => !Number.isFinite(value))) throw new Error('invalid values')
  return values
}

Deno.test('business memory validates UUID source identifiers', () => {
  assertEquals(validUuid('a2b1c3d4-e5f6-4789-8123-123456789abc'), true)
  assertEquals(validUuid('not-a-uuid'), false)
  assertEquals(validUuid(null), false)
})

Deno.test('business memory text normalization removes NUL and bounds content', () => {
  assertEquals(cleanText('  A\u0000B  ', 10), 'AB')
  assertEquals(cleanText('abcdefgh', 4), 'abcd')
  assertEquals(cleanText(42, 10), '')
})

Deno.test('business memory accepts exactly 1024 finite embedding values', () => {
  assertEquals(getEmbedding({ result: { data: [new Array(1024).fill(0.25)] } }).length, 1024)
})

Deno.test('business memory rejects wrong vector dimensions and NaN values', () => {
  assertThrows(() => getEmbedding({ result: { data: [[1, 2, 3]] } }))
  const invalid = new Array(1024).fill(0.1)
  invalid[12] = Number.NaN
  assertThrows(() => getEmbedding({ result: { data: [invalid] } }))
})

Deno.test('bounded request reader accepts valid UTF-8 within the byte ceiling', async () => {
  const request = new Request('https://example.test', { method: 'POST', body: JSON.stringify({ note: 'hello' }) })
  const raw = await readBoundedRequestBody(request, 100)
  assertEquals(JSON.parse(raw).note, 'hello')
})

Deno.test('bounded request reader rejects oversized chunked bodies before buffering all bytes', async () => {
  const request = new Request('https://example.test', { method: 'POST', body: 'x'.repeat(100) })
  await assertRejects(() => readBoundedRequestBody(request, 10), Error, 'BODY_TOO_LARGE')
})

Deno.test('bounded request reader counts UTF-8 bytes rather than JavaScript characters', async () => {
  const request = new Request('https://example.test', { method: 'POST', body: '🙂🙂' })
  await assertRejects(() => readBoundedRequestBody(request, 7), Error, 'BODY_TOO_LARGE')
})

Deno.test('business memory requires a valid explicit business selection', () => {
  assertEquals(resolveSelectedBusinessMembership([], [], null), {
    error: 'BUSINESS_SELECTION_REQUIRED',
    status: 400,
  })
})

Deno.test('business memory denies a selected business outside accessible-business results', () => {
  assertEquals(resolveSelectedBusinessMembership(
    [{ business_id: '11111111-1111-4111-8111-111111111111' }],
    [{ id: 'staff-1', business_id: '22222222-2222-4222-8222-222222222222' }],
    '22222222-2222-4222-8222-222222222222',
  ), {
    error: 'BUSINESS_NOT_ACCESSIBLE',
    status: 403,
  })
})

Deno.test('business memory requires direct staff membership even when organization scope is accessible', () => {
  assertEquals(resolveSelectedBusinessMembership(
    [{ business_id: '11111111-1111-4111-8111-111111111111', access_reason: 'organization_scope' }],
    [],
    '11111111-1111-4111-8111-111111111111',
  ), {
    error: 'DIRECT_MEMBERSHIP_REQUIRED',
    status: 403,
  })
})

Deno.test('business memory accepts exactly one direct active membership in the selected business', () => {
  assertEquals(resolveSelectedBusinessMembership(
    [{ business_id: '11111111-1111-4111-8111-111111111111', access_reason: 'direct_membership' }],
    [{ id: 'staff-1', business_id: '11111111-1111-4111-8111-111111111111', active: null, is_active: true }],
    '11111111-1111-4111-8111-111111111111',
  ), {
    staff: { id: 'staff-1', business_id: '11111111-1111-4111-8111-111111111111' },
  })
})

Deno.test('business memory rejects duplicate direct memberships for the selected business', () => {
  assertEquals(resolveSelectedBusinessMembership(
    [{ business_id: '11111111-1111-4111-8111-111111111111' }],
    [
      { id: 'staff-1', business_id: '11111111-1111-4111-8111-111111111111' },
      { id: 'staff-2', business_id: '11111111-1111-4111-8111-111111111111' },
    ],
    '11111111-1111-4111-8111-111111111111',
  ), {
    error: 'AMBIGUOUS_MEMBERSHIP',
    status: 409,
  })
})

Deno.test('bounded request reader accepts valid UTF-8 within the byte ceiling', async () => {
  const request = new Request('https://example.test', { method: 'POST', body: JSON.stringify({ note: 'hello' }) })
  const raw = await readBoundedRequestBody(request, 100)
  assertEquals(JSON.parse(raw).note, 'hello')
})

Deno.test('bounded request reader rejects oversized chunked bodies before buffering all bytes', async () => {
  const request = new Request('https://example.test', { method: 'POST', body: 'x'.repeat(100) })
  await assertRejects(() => readBoundedRequestBody(request, 10), Error, 'BODY_TOO_LARGE')
})

Deno.test('bounded request reader counts UTF-8 bytes rather than JavaScript characters', async () => {
  const request = new Request('https://example.test', { method: 'POST', body: '🙂🙂' })
  await assertRejects(() => readBoundedRequestBody(request, 7), Error, 'BODY_TOO_LARGE')
})

Deno.test('business memory rejects missing active membership', () => {
  assertEquals(resolveSingleBusinessMembership([]), {
    error: 'NO_ACTIVE_MEMBERSHIP',
    status: 403,
  })
})

Deno.test('business memory fails closed when multiple active businesses exist', () => {
  assertEquals(resolveSingleBusinessMembership([
    { business_id: '11111111-1111-4111-8111-111111111111', active: true, is_active: true },
    { business_id: '22222222-2222-4222-8222-222222222222', active: true, is_active: true },
  ]), {
    error: 'BUSINESS_SELECTION_REQUIRED',
    status: 409,
  })
})

Deno.test('business memory resolves exactly one active membership and preserves legacy null flags', () => {
  assertEquals(resolveSingleBusinessMembership([
    { business_id: '11111111-1111-4111-8111-111111111111', active: null, is_active: true },
  ]), {
    businessId: '11111111-1111-4111-8111-111111111111',
  })
})

Deno.test('business memory ignores explicitly inactive memberships', () => {
  assertEquals(resolveSingleBusinessMembership([
    { business_id: '11111111-1111-4111-8111-111111111111', active: false, is_active: true },
    { business_id: '22222222-2222-4222-8222-222222222222', active: true, is_active: true },
  ]), {
    businessId: '22222222-2222-4222-8222-222222222222',
  })
})
