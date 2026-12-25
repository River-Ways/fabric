import { readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'

const operations = readFileSync('src/pages/Operations.tsx', 'utf8')

function section(start: string, end: string) {
  const from = operations.indexOf(start)
  const to = operations.indexOf(end, from + start.length)
  if (from < 0 || to < 0) throw new Error(`Missing Operations section: ${start}`)
  return operations.slice(from, to)
}

describe('Operations tenant mutation boundaries', () => {
  it('requires an active business before creating business records', () => {
    expect(section('function AnnouncementsTab', 'function IssuesTab')).toMatch(/if \(!businessId \|\| !staffId\)/)
    expect(section('function SOPsTab', 'function WorkflowsTab')).toMatch(/if \(!businessId\)/)
    expect(section('function WorkflowsTab', 'function ComplianceTab')).toMatch(/if \(!businessId\)/)
    expect(section('function ComplianceTab', 'function DocumentsTab')).toMatch(/if \(!businessId\)/)
    expect(section('function DepartmentsTab', 'function DepartmentsTab__END__')).toMatch(/if \(!businessId\)/)
  })

  it('scopes issue resolution to the active business', () => {
    expect(section('function IssuesTab', 'function SOPsTab')).toMatch(
      /\.from\('issues'\)\.update\(\{ status: 'resolved' \}\)\.eq\('id', issue\.id\)\.eq\('business_id', businessId\)/,
    )
  })

  it('scopes compliance status changes to the active business', () => {
    expect(section('function ComplianceTab', 'function DocumentsTab')).toMatch(
      /\.from\('compliance_items'\)\.update\(\{ status: 'compliant'[\s\S]*?\.eq\('id', item\.id\)\.eq\('business_id', businessId\)/,
    )
  })

  it('requires business context before document storage uploads', () => {
    const documents = operations.slice(operations.indexOf('function DocumentsTab'))
    expect(documents).toMatch(/if \(!businessId\)[\s\S]*?storage\.from\('documents'\)\.upload/)
  })
})
