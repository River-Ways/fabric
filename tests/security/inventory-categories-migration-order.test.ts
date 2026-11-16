import { describe, expect, it } from 'vitest'
import { readFileSync, readdirSync } from 'node:fs'
import { resolve } from 'node:path'

describe('inventory_categories replay repair ordering', () => {
  it('runs after the legacy 998 creator and repairs all three omitted columns', () => {
    const migrationsDir = resolve('supabase/migrations')
    const files = readdirSync(migrationsDir).filter((name) => name.endsWith('.sql')).sort()
    const creator = files.indexOf('998_create_all_missing_tables.sql')
    const closure = files.indexOf('zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_inventory_categories_column_closure.sql')

    expect(creator).toBeGreaterThanOrEqual(0)
    expect(closure).toBeGreaterThan(creator)

    const sql = readFileSync(resolve(migrationsDir, files[closure]), 'utf8')
    for (const column of ['description', 'color', 'icon']) {
      expect(sql).toMatch(new RegExp('ADD COLUMN IF NOT EXISTS ' + column + '\\s+TEXT', 'i'))
    }
    expect(sql).toContain("to_regclass('public.inventory_categories')")
    expect(sql).toContain('expected columns are still missing')
  })
})
