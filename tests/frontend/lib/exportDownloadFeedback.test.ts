import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'

const ROOT = join(__dirname, '..', '..', '..')
const read = (rel: string) => readFileSync(join(ROOT, rel), 'utf8')

describe('export download authorization feedback', () => {
  it('catches authorization failures from the download action and presents a message', () => {
    const page = read('src/pages/DataExport.tsx')
    const at = page.indexOf('async function handleDownloadSafely')
    expect(at).toBeGreaterThan(-1)
    const handler = page.slice(at, page.indexOf('async function handleExport', at))
    expect(handler).toMatch(/try\s*\{[\s\S]*await handleDownload\(exportRecord\)/)
    expect(handler).toMatch(/catch \(e: any\)/)
    expect(handler).toMatch(/alert\(e\?\.message/)
    expect(page).toContain('onClick={() => void handleDownloadSafely(exp)}')
  })

  it('keeps newly issued signed export links short-lived in both download paths', () => {
    const page = read('src/pages/DataExport.tsx')
    const edge = read('supabase/functions/export-business-data/index.ts')
    expect(page).toMatch(/createSignedUrl\(exportRecord\.storage_path, 300/)
    expect(edge).toMatch(/createSignedUrl\(storagePath, 300/)
    expect(edge).toMatch(/expires_in: 300/)
  })
  it('clears tenant export history when membership disappears and ignores stale list responses', () => {
    const page = read('src/pages/DataExport.tsx')
    expect(page).toMatch(/const exportListRequest = useRef\(0\)/)
    const at = page.indexOf('async function loadExports')
    const end = page.indexOf('// Export permission is a server-side decision', at)
    const loader = page.slice(at, end)
    expect(loader).toMatch(/const requestId = \+\+exportListRequest\.current/)
    expect(loader).toMatch(/if \(!businessId\)[\s\S]*setExports\(\[\]\)[\s\S]*setLoading\(false\)/)
    expect(loader).toMatch(/if \(requestId !== exportListRequest\.current\) return/)
    expect(loader).toMatch(/filter\(item => item\.business_id === businessId\)/)
    expect(page).toMatch(/const visibleExports = staff\?\.business_id[\s\S]*exports\.filter\(item => item\.business_id === staff\.business_id\)/)
    expect(page).toContain('{visibleExports.map((exp) => {')
    expect(page).toContain('visibleExports.length === 0')
    expect(loader).toMatch(/if \(requestId === exportListRequest\.current\) setLoading\(false\)/)
  })

})
