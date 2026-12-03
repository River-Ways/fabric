import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { describe, expect, it } from 'vitest'
import {
  canAdvanceStep,
  isDetailForSelection,
  resolveActiveCase,
  type SupportCaseDetail,
} from '../../../src/lib/support'

function detailFor(id: string): SupportCaseDetail {
  return { case: { id } } as unknown as SupportCaseDetail
}

describe('Support case detail binding', () => {
  it('accepts detail that belongs to the selected case', () => {
    expect(isDetailForSelection('case-a', detailFor('case-a'))).toBe(true)
  })

  it('rejects a stale detail from the previously selected case', () => {
    expect(isDetailForSelection('case-b', detailFor('case-a'))).toBe(false)
  })

  it('rejects detail when nothing is selected', () => {
    expect(isDetailForSelection(null, detailFor('case-a'))).toBe(false)
  })

  it('returns no active case when the detail does not match the selection', () => {
    expect(resolveActiveCase('case-b', detailFor('case-a'))).toBeNull()
  })

  it('returns the active case only when detail and selection agree', () => {
    const detail = detailFor('case-a')
    expect(resolveActiveCase('case-a', detail)).toBe(detail.case)
    expect(resolveActiveCase('case-a', null)).toBeNull()
  })
})

describe('Journey step advancement', () => {
  it('allows only the active step to advance', () => {
    expect(canAdvanceStep({ status: 'active' })).toBe(true)
  })

  it('does not advance a pending, completed or blocked step', () => {
    expect(canAdvanceStep({ status: 'pending' })).toBe(false)
    expect(canAdvanceStep({ status: 'completed' })).toBe(false)
    expect(canAdvanceStep({ status: 'blocked' })).toBe(false)
  })
})

describe('Support case creation boundary', () => {
  it('routes self-audit findings through support_case_create, not a direct ticket insert', () => {
    const source = readFileSync(resolve('src/pages/SelfAudit.tsx'), 'utf8')
    expect(source).toContain('createSupportCase')
    expect(source).not.toMatch(/\.from\(['"]tickets['"]\)\s*\.(insert|update|delete|upsert)/)
  })
})
