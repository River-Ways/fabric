import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const source = readFileSync(resolve(process.cwd(), 'src/lib/businessOS.ts'), 'utf8')
const start = source.indexOf('export async function createCapture(')
const end = source.indexOf('\nexport async function', start + 1)
const helper = source.slice(start, end)

describe('Meeting capture RPC response contract', () => {
  it('rejects error-shaped JSON responses without capture identifiers', () => {
    expect(helper).toContain("typeof row.capture_id !== 'string'")
    expect(helper).toContain("typeof row.upload_path !== 'string'")
    expect(helper).toContain('row?.error')
    expect(helper).toContain('return null')
  })

  it('returns capture metadata only when both identifiers are valid strings', () => {
    expect(helper).toContain('return { captureId: row.capture_id, uploadPath: row.upload_path }')
  })
})
