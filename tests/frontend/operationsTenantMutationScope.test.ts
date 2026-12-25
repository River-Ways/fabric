import { readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'

const operations = readFileSync('src/pages/Operations.tsx', 'utf8')

describe('Operations tenant mutation boundaries', () => {
  it('requires an active business before creating business records', () => {
    expect(operations).toMatch(/if \(!businessId \|\| !staffId\) \{ showToast\('Your business session is unavailable\.'/)
    expect(operations).toMatch(/standard_procedures'[\s\S]{0,240}if \(!businessId\)/)
    expect(operations).toMatch(/process_workflows'[\s\S]{0,240}if \(!businessId\)/)
    expect(operations).toMatch(/compliance_items'[\s\S]{0,240}if \(!businessId\)/)
    expect(operations).toMatch(/departments'[\s\S]{0,240}if \(!businessId\)/)
  })

  it('scopes issue resolution to the active business', () => {
    expect(operations).toMatch(
      /\.from\('issues'\)\.update\(\{ status: 'resolved' \}\)\.eq\('id', issue\.id\)\.eq\('business_id', businessId\)/,
    )
  })

  it('scopes compliance status changes to the active business', () => {
    expect(operations).toMatch(
      /\.from\('compliance_items'\)\.update\(\{ status: 'compliant'[\s\S]*?\.eq\('id', item\.id\)\.eq\('business_id', businessId\)/,
    )
  })

  it('does not construct document upload paths without a business context', () => {
    expect(operations).toMatch(
      /async function handleSubmit\(e: React\.FormEvent\) \{[\s\S]*?if \(!businessId\) \{ showToast\('Your business session is unavailable\.'/,
    )
  })
})
