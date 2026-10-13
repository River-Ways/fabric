import { describe, it, expect } from 'vitest'
import { readFileSync, readdirSync, existsSync } from 'node:fs'
import { join } from 'node:path'

const ROOT = process.cwd()
const MIGRATIONS = join(ROOT, 'supabase', 'migrations')

function readMigrationContaining(marker: string): string {
  for (const f of readdirSync(MIGRATIONS)) {
    if (!f.endsWith('.sql')) continue
    const text = readFileSync(join(MIGRATIONS, f), 'utf-8')
    if (text.includes(marker)) return text
  }
  return ''
}

/**
 * These four modules each selected a column that no migration defines. The
 * select failed the whole query, so the page silently showed no data — the
 * exact class the column-drift verifier now detects in production. This test
 * locks the corrected column names against the real table definitions so the
 * defect cannot silently return.
 */
describe('schema-defect column names stay aligned with the real tables', () => {
  it('approvals has amount, not data (CompanyHome)', () => {
    const src = readFileSync(join(ROOT, 'src', 'pages', 'CompanyHome.tsx'), 'utf-8')
    const select = src.match(/from\('approvals'\)[\s\S]{0,400}?\.select\('([^']*)'\)/)
    expect(select, 'CompanyHome approvals select not found').toBeTruthy()
    expect(select![1]).toContain('amount')
    expect(select![1]).not.toMatch(/\bdata\b/)
  })

  it('crm_pipeline_stages stores key + stage_type, not stage_key/is_won/is_closed', () => {
    const sql = readMigrationContaining('CREATE TABLE IF NOT EXISTS crm_pipeline_stages')
    expect(sql, 'crm_pipeline_stages migration not found').toBeTruthy()
    const block = sql.slice(sql.indexOf('crm_pipeline_stages'))
    expect(block).toMatch(/\bkey\b/)
    expect(block).toMatch(/stage_type/)
    const src = readFileSync(join(ROOT, 'src', 'lib', 'subsidiaryCRM.ts'), 'utf-8')
    expect(src).not.toMatch(/select\([^)]*stage_key/)
    expect(src).not.toMatch(/select\([^)]*is_won/)
    expect(src).not.toMatch(/select\([^)]*is_closed/)
    expect(src).toMatch(/stage_key: s\.key/)
  })

  it('invoices has client_name, not contact_id (SelfAudit)', () => {
    const src = readFileSync(join(ROOT, 'src', 'pages', 'SelfAudit.tsx'), 'utf-8')
    const select = src.match(/from\('invoices'\)\.select\('([^']*)'\)/)
    expect(select, 'SelfAudit invoices select not found').toBeTruthy()
    expect(select![1]).not.toMatch(/contact_id/)
    expect(select![1]).toContain('client_name')
  })

  it('market_intelligence_signals uses business_id, not subsidiary_id', () => {
    const sql = readMigrationContaining('create table if not exists public.market_intelligence_signals')
    expect(sql, 'market_intelligence_signals migration not found').toBeTruthy()
    const block = sql.slice(sql.indexOf('public.market_intelligence_signals'))
    expect(block).toMatch(/business_id/)
    const src = readFileSync(join(ROOT, 'src', 'lib', 'marketIntelligenceQuery.ts'), 'utf-8')
    expect(src).not.toMatch(/subsidiary_id/)
    expect(src).toMatch(/\.eq\('business_id', subsidiaryId\)/)
  })

  it('the column-drift verifier exists and is wired into the production gate', () => {
    expect(existsSync(join(ROOT, 'scripts', 'verify_production_columns.py'))).toBe(true)
    const gate = readFileSync(join(ROOT, 'scripts', 'verify-production.sh'), 'utf-8')
    expect(gate).toContain('verify_production_columns.py')
  })
})
