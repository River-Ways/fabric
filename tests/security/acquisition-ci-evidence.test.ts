import { describe, expect, it } from 'vitest'
import { latestExactHeadCiRun } from '../../scripts/acquisition-ci-evidence.mjs'

describe('acquisition CI evidence selection', () => {
  it('selects the newest CI run for the exact commit', () => {
    const selected = latestExactHeadCiRun([
      { id: 1, name: 'CI', head_sha: 'candidate', created_at: '2026-12-26T10:00:00Z', status: 'completed', conclusion: 'failure' },
      { id: 2, name: 'CI', head_sha: 'other', created_at: '2026-12-26T12:00:00Z', status: 'completed', conclusion: 'success' },
      { id: 3, name: 'CI', head_sha: 'candidate', created_at: '2026-12-26T11:00:00Z', status: 'completed', conclusion: 'success' },
      { id: 4, name: 'UX Tests', head_sha: 'candidate', created_at: '2026-12-26T13:00:00Z', status: 'completed', conclusion: 'success' },
    ], 'candidate')
    expect(selected?.id).toBe(3)
    expect(selected?.conclusion).toBe('success')
  })

  it('does not accept a successful run for a different SHA or workflow', () => {
    expect(latestExactHeadCiRun([
      { id: 1, name: 'CI', head_sha: 'other', status: 'completed', conclusion: 'success' },
      { id: 2, name: 'UX Tests', head_sha: 'candidate', status: 'completed', conclusion: 'success' },
    ], 'candidate')).toBeNull()
  })

  it('returns null when no exact-head CI run exists yet', () => {
    expect(latestExactHeadCiRun([], 'candidate')).toBeNull()
  })
})
