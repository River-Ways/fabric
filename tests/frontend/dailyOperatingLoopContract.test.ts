import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const dashboard = readFileSync(resolve(process.cwd(), 'src/pages/Dashboard.tsx'), 'utf8')
const companyHome = readFileSync(resolve(process.cwd(), 'src/pages/CompanyHome.tsx'), 'utf8')
const brief = readFileSync(resolve(process.cwd(), 'src/components/BusinessBrief.tsx'), 'utf8')

describe('authenticated daily operating loop contract', () => {
  it('keeps the business brief, decision review, digest, discovery and next actions connected', () => {
    expect(dashboard).toContain('<BusinessBrief')
    expect(dashboard).toContain('<DecisionReviewCard')
    expect(dashboard).toContain('<PerspectiveExperienceStrip')
    expect(dashboard).toContain('composeBusinessDigest')
    expect(dashboard).toContain('fetchFeatureDiscovery')
    expect(dashboard).toContain('Next actions')
    expect(brief).toContain('What is happening?')
    expect(brief).toContain('What matters?')
    expect(brief).toContain('What next?')
  })

  it('keeps conditional module reads in named slots rather than positional offsets', () => {
    expect(dashboard).toContain('const queries: Record<string, Promise<any>>')
    expect(dashboard).toContain('const { pending, people, invoices, deals, products, projects, leads, requests, quotes, orders } = results')
    expect(dashboard).not.toContain('const [pending, people, invoices, deals, products, projects, leads, requests, quotes, orders] = results')
  })

  it('scopes ordinary staff task focus to their own assignment', () => {
    expect(dashboard).toContain("const businessWideRole = ['owner', 'admin', 'manager', 'team_lead'].includes(role)")
    expect(dashboard).toContain("tasksQuery = tasksQuery.eq('assignee_id', staff.id)")
    expect(dashboard).toContain('setMode(role ===')
  })

  it('does not turn failed reads into a false all-caught-up state', () => {
    expect(dashboard).toContain('One or more dashboard data sources could not be read')
    expect(dashboard).toContain('Dashboard data could not be loaded')
    expect(companyHome).toContain('const [workError, setWorkError]')
    expect(companyHome).toContain('if (approvalsError) throw approvalsError')
    expect(companyHome).toContain('if (tasksError) throw tasksError')
    expect(companyHome).toContain('if (notificationsError) throw notificationsError')
    expect(companyHome).toContain('Your work is unavailable')
    expect(companyHome).toContain('error={workError}')
  })

  it('uses the canonical Avenize palette without legacy blue, pink or decorative gradients', () => {
    for (const source of [dashboard, companyHome]) {
      expect(source).not.toMatch(/#[0-9a-fA-F]{3,8}\\b/)
      expect(source).not.toMatch(/(?:linear|radial)-gradient\\(/)
      expect(source).not.toContain('#155BB4')
      expect(source).not.toContain('#BE185D')
    }
    expect(companyHome).toContain('var(--av-color-forest)')
    expect(dashboard).toContain('text-[var(--av-primary)]')
  })
})
