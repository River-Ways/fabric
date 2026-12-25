import { readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'

const app = readFileSync('src/App.tsx', 'utf8')
const ownerInsights = readFileSync('src/pages/OwnerInsights.tsx', 'utf8')

describe('Owner insights authorization boundary', () => {
  it('requires an authenticated business membership at the route boundary', () => {
    expect(app).toMatch(
      /<Route path="\/owner-insights" element=\{guarded\(<RequireAuth><OwnerInsights \/><\/RequireAuth>\)\}/,
    )
  })

  it('restricts business-wide insights to owner, admin, and manager roles', () => {
    expect(ownerInsights).toMatch(
      /const canView = \['owner', 'admin', 'manager'\]\.includes\(staff\?\.role \|\| ''\)/,
    )
    expect(ownerInsights).toMatch(
      /if \(!staff \|\| !canView\) return <Navigate to="\/app" replace \/>/,
    )
    expect(ownerInsights).toMatch(
      /if \(canView && staff\?\.business_id\) void fetchRealData\(\)/,
    )
  })
})
