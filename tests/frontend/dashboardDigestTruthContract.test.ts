import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const dashboardPath = resolve(process.cwd(), 'src/pages/Dashboard.tsx')

describe('dashboard digest delivery truth contract', () => {
  const dashboard = readFileSync(dashboardPath, 'utf8')

  it('does not imply that composing an in-app digest sends an email', () => {
    expect(dashboard).toContain('composeBusinessDigest(staff.business_id, \'daily\')')
    expect(dashboard).toContain("Today's business summary")
    expect(dashboard).toContain('based on your business data')
    expect(dashboard).not.toContain('arrives by email too')
    expect(dashboard).not.toContain('receive via email, surfaced on the Dashboard')
  })
})
