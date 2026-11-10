import { describe, it, expect } from 'vitest'
import { readFileSync, existsSync } from 'node:fs'
import { resolve } from 'node:path'

const read = (p: string) => readFileSync(resolve(p), 'utf8')

/**
 * Visitor-to-product conversion contract (fast, filesystem-level).
 *
 * The browser journey lives in tests/ux/conversion-journey.spec.ts. This is the
 * deterministic twin: it proves the landing offers a real exploration path, that
 * every linked feature page exists and is served by the public shell, and that
 * each page describes a workflow grounded in real lifecycle values from the
 * migrations (never invented marketing stages).
 */

const FEATURE_PAGES: Record<string, { steps: string[] }> = {
  crm: { steps: ['proposal', 'negotiation', 'won'] },
  finance: { steps: ['sent', 'overdue', 'paid'] },
  projects: { steps: ['active', 'on hold', 'done'] },
  people: { steps: ['team & roles', 'attendance', 'leave'] },
  inventory: { steps: ['stock in', 'low stock', 'reorder'] },
  accounting: { steps: ['transactions', 'journals', 'reports'] },
  tasks: { steps: ['open', 'in progress', 'waiting'] },
  automations: { steps: ['trigger', 'action', 'history'] },
}

describe('visitor-to-product conversion contract', () => {
  it('the landing exposes a platform exploration section linking to real feature pages', () => {
    const landing = read('src/pages/LandingCanonical.tsx')
    expect(landing).toContain('id="platform"')
    for (const key of Object.keys(FEATURE_PAGES)) {
      expect(landing, `landing must link /features/${key}`).toContain(`'/features/${key}'`)
    }
  })

  it('every linked feature page exists and carries the shared public shell', () => {
    for (const key of Object.keys(FEATURE_PAGES)) {
      const path = `public/features/${key}/index.html`
      expect(existsSync(resolve(path)), path).toBe(true)
      const html = read(path)
      expect(html, `${key} header`).toMatch(/<header\b/i)
      expect(html, `${key} nav`).toMatch(/<nav\b/i)
      expect(html, `${key} footer`).toMatch(/<footer\b/i)
      expect(html, `${key} viewport`).toMatch(/<meta\s+name=["']viewport["']/i)
      expect(html, `${key} stylesheet`).toMatch(/href=["']\/discovery\.css["']/)
    }
  })

  it('each feature page describes a workflow grounded in real lifecycle values', () => {
    for (const [key, { steps }] of Object.entries(FEATURE_PAGES)) {
      const html = read(`public/features/${key}/index.html`).toLowerCase()
      expect(html, `${key} has a workflow section`).toContain('how it works')
      for (const step of steps) {
        expect(html, `${key} workflow step "${step}"`).toContain(step)
      }
    }
  })

  it('each feature page offers a conversion path to signup and pricing', () => {
    for (const key of Object.keys(FEATURE_PAGES)) {
      const html = read(`public/features/${key}/index.html`)
      expect(html, `${key} signup CTA`).toMatch(/href="\/signup"/)
      expect(html, `${key} pricing link`).toMatch(/href="\/pricing"/)
    }
  })

  it('the landing primary CTA reaches signup', () => {
    const landing = read('src/pages/LandingCanonical.tsx')
    expect(landing).toMatch(/to="\/signup"/)
  })
})
