import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'

const page = readFileSync('src/pages/DataExport.tsx', 'utf8')
const edge = readFileSync('supabase/functions/data-export/index.ts', 'utf8')
const vendors = readFileSync('src/pages/Vendors.tsx', 'utf8')
const services = readFileSync('src/pages/Services.tsx', 'utf8')

describe('bulk export security boundary', () => {
  it('keeps direct business-table reads out of the browser export page', () => {
    expect(page).not.toMatch(/\.from\(['"](contacts|tasks|staff|invoices|quotes|projects|payments|inventory_items|documents)['"]\)/)
    expect(page).not.toMatch(/\.from\(['"]data_exports['"]\)/)
    expect(page).toContain("functions.invoke('data-export'")
  })

  it('enforces server-side tenant and membership checks', () => {
    expect(edge).toContain('auth.getUser()')
    expect(edge).toContain('eq("user_id", user.id)')
    expect(edge).toContain('staff.business_id')
    expect(edge).toContain('eq("business_id", staff.business_id)')
  })

  it('has explicit export allowlisting, role gates and global record caps', () => {
    expect(edge).toContain('const MAX_RECORDS = 5000')
    expect(edge).toContain('const TABLES: Record<string, string>')
    expect(edge).toContain('SENSITIVE_ENTITIES')
    expect(edge).toContain('owner/admin permission')
    expect(edge).toContain('.limit(remaining)')
  })

  it('scrubs credential-like fields before returning export data', () => {
    expect(edge).toContain('const SECRET_KEY =')
    expect(edge).toContain('if (SECRET_KEY.test(key)) continue')
  })

  it('re-authorizes downloads against the original tenant and owner', () => {
    expect(edge).toContain('if (exportRecord.user_id !== user.id && !admin)')
    expect(edge).toContain('eq("id", exportId).eq("business_id", staff.business_id)')
    expect(edge).toContain('Export expired')
  })
})

describe('tenant-scoped mutation boundaries', () => {
  it('locks vendor mutations to the active business and avoids browser dialogs', () => {
    expect(vendors).toContain(".update(payload).eq('id', editing.id).eq('business_id', staff.business_id)")
    expect(vendors).toContain(".delete().eq('id', v.id).eq('business_id', staff.business_id)")
    expect(vendors).toContain("insert({ business_id: staff.business_id, ...payload })")
    expect(vendors).not.toMatch(/alert\(|confirm\(/)
  })

  it('locks service mutations to the active business and avoids browser dialogs', () => {
    expect(services).toContain(".update(payload).eq('id', editing.id).eq('business_id', staff.business_id)")
    expect(services).toContain(".update({ is_active: !s.is_active }).eq('id', s.id).eq('business_id', staff.business_id)")
    expect(services).toContain(".delete().eq('id', s.id).eq('business_id', staff.business_id)")
    expect(services).toContain("insert({ business_id: staff.business_id, ...payload })")
    expect(services).not.toMatch(/alert\(|confirm\(/)
  })
})
