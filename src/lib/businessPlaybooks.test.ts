import { describe, expect, it } from 'vitest'
import {
  BUSINESS_PLAYBOOKS,
  buildPlaybookDocument,
  buildPlaybookText,
} from './businessPlaybooks'

describe('business playbook library', () => {
  it('provides a distinct starter playbook for each core business need', () => {
    const ids = BUSINESS_PLAYBOOKS.map((playbook) => playbook.id)
    expect(ids).toHaveLength(15)
    expect(new Set(ids).size).toBe(ids.length)
    expect(BUSINESS_PLAYBOOKS.map((playbook) => playbook.category)).toEqual(
      expect.arrayContaining([
        'Start here',
        'Win more work',
        'Run the work',
        'Know your numbers',
        'For builders',
        'Improve your business',
        'Develop your people',
        'Improve your business',
      ]),
    )
  })

  it('includes evidence and decision guidance in every playbook', () => {
    for (const playbook of BUSINESS_PLAYBOOKS) {
      const text = buildPlaybookText(playbook)
      expect(text).toContain('Evidence and decision record')
      expect(text).toContain('observed facts, inferences, estimates, unknowns')
      expect(playbook.sections.length).toBeGreaterThan(0)
    }
  })

  it('includes role-related hiring, employee onboarding and policy workflows', () => {
    expect(BUSINESS_PLAYBOOKS.map((playbook) => playbook.id)).toEqual(
      expect.arrayContaining([
        'candidate-cv-review',
        'employee-onboarding',
        'policy-sop-protocol-management',
        'reference-verification',
        'structured-interview-management',
        'interview-ai-use-integrity',
        'business-process-discovery',
      ]),
    )
  })

  it('keeps interview integrity based on transparent rules and job evidence', () => {
    const integrity = BUSINESS_PLAYBOOKS.find((item) => item.id === 'interview-ai-use-integrity')!
    const content = buildPlaybookText(integrity)
    expect(content).toContain('not proof of AI assistance or dishonesty')
    expect(content).toContain('Do not score confidence, honesty, emotion, personality or integrity from facial expressions')
  })

  it('includes process discovery and control ownership', () => {
    const discovery = BUSINESS_PLAYBOOKS.find((item) => item.id === 'business-process-discovery')!
    const content = buildPlaybookText(discovery)
    expect(content).toContain('process register')
    expect(content).toContain('accountable process owner')
  })

  it('converts a playbook into the knowledge editor document shape', () => {
    const document = buildPlaybookDocument(BUSINESS_PLAYBOOKS[0])
    expect(document.type).toBe('doc')
    expect(document.content).toHaveLength(1)
    expect(document.content[0].type).toBe('paragraph')
    expect(document.content[0].content[0].text).toContain('1. Margin leak')
    expect(document.content[0].content[0].text).toContain('7. Quarterly alignment')
  })
})
