import { describe, expect, it } from 'vitest'
import { routeSarahSpecialist } from '../../supabase/functions/_shared/sarah-specialists'
import { routeSarahSkill } from '../../supabase/functions/_shared/sarah-skill-routing'

describe('Sarah memory/skill routing', () => {
  it('routes business questions to the appropriate specialist and skill', () => {
    expect(routeSarahSpecialist('How is our cashflow?')).toBe('finance')
    expect(routeSarahSkill('finance', 'How is our cashflow?').slug).toBe('cash-review')
    expect(routeSarahSpecialist('What is happening with our pipeline?')).toBe('sales')
    expect(routeSarahSkill('sales', 'What is happening with our pipeline?').slug).toBe('pipeline-review')
    expect(routeSarahSpecialist('Review our meetings')).toBe('meetings')
    expect(routeSarahSkill('meetings', 'Review our meetings').slug).toBe('meeting-review')
  })
})
