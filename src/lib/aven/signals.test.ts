import { describe, expect, it } from 'vitest'
import { getAvenSignal } from './signals'

describe('getAvenSignal', () => {
  it('maps verified completion events to encouraging language', () => {
    expect(getAvenSignal('task_completed')).toMatchObject({ mood: 'encouraging', priority: 'ambient' })
  })

  it('surfaces operational failures as calm attention, not alarm', () => {
    expect(getAvenSignal('workflow_failed')).toMatchObject({
      mood: 'concerned',
      priority: 'attention',
      message: expect.not.stringMatching(/panic|urgent|disaster/i),
    })
  })

  it('defaults unknown-free neutral state to calm', () => {
    expect(getAvenSignal('none')).toMatchObject({ mood: 'calm', priority: 'ambient' })
  })
})
