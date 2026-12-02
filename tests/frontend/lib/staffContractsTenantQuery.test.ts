import { describe, expect, it } from 'vitest'
import { readFileSync, readdirSync, statSync } from 'node:fs'
import { join } from 'node:path'

/**
 * `staff_contracts` has no `business_id` column — its tenant is the staff row,
 * which is what both RLS policies scope on. A query filtering the table by
 * `business_id` fails with 42703 and silently reports zero, so the HR dashboard
 * shows "0 active contracts" for every business.
 */
function walk(dir: string, out: string[] = []): string[] {
  for (const entry of readdirSync(dir)) {
    const full = join(dir, entry)
    if (statSync(full).isDirectory()) walk(full, out)
    else if (/\.(ts|tsx)$/.test(entry)) out.push(full)
  }
  return out
}

describe('staff_contracts tenant scoping', () => {
  const files = walk(join(process.cwd(), 'src'))

  it('never filters staff_contracts by a business_id column', () => {
    const offenders: string[] = []
    for (const file of files) {
      const source = readFileSync(file, 'utf8')
      const query = /\.from\(\s*['"]staff_contracts['"]\s*\)([\s\S]{0,400})/g
      let match: RegExpExecArray | null
      while ((match = query.exec(source))) {
        if (/\.eq\(\s*['"]business_id['"]/.test(match[1])) {
          offenders.push(file.replace(process.cwd() + '/', ''))
        }
      }
    }
    expect(offenders).toEqual([])
  })

  it('scopes contracts through staff ids when a business filter is required', () => {
    const source = readFileSync(join(process.cwd(), 'src/pages/HumanResources.tsx'), 'utf8')
    expect(source).toMatch(/\.in\(\s*['"]staff_id['"]\s*,\s*staffIds\s*\)/)
  })
})
