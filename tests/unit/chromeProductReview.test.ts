import { describe, expect, it } from 'vitest'
import { buildChromeReviewRequest } from '../../supabase/functions/_shared/chrome-product-review.ts'
import { routeSarahSpecialist } from '../../supabase/functions/_shared/sarah-specialists.ts'
import { routeSarahSkill } from '../../supabase/functions/_shared/sarah-skill-routing.ts'

describe('Chrome product review capability', () => {
  it('routes imagery requests to the platform specialist', () => {
    expect(routeSarahSpecialist('Review the product imagery on the homepage')).toBe('platform')
    expect(routeSarahSkill('platform', 'Review the product imagery on the homepage').slug).toBe('chrome-product-review')
  })

  it('selects imagery mode', () => {
    expect(buildChromeReviewRequest('Review the product imagery across mobile and desktop').mode).toBe('imagery')
  })

  it('requires browser evidence for findings', () => {
    expect(buildChromeReviewRequest('Review the UI').evidenceRequired).toContain('viewport dimensions')
  })
})
