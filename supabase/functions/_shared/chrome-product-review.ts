export type ChromeReviewMode = 'ui' | 'imagery' | 'visual-regression' | 'full'

export type ChromeReviewScope = {
  url?: string
  routes?: string[]
  viewports?: Array<{ name: string; width: number; height: number }>
  component?: string
}

export type ChromeReviewFinding = {
  category: 'layout' | 'interaction' | 'ux' | 'responsive' | 'accessibility' | 'imagery' | 'performance' | 'regression'
  severity: 'info' | 'low' | 'medium' | 'high' | 'critical'
  title: string
  evidence: string[]
  expected: string
  recommendation: string
}

export type ChromeReviewResult = {
  mode: ChromeReviewMode
  scope: ChromeReviewScope
  findings: ChromeReviewFinding[]
  passedChecks: string[]
  evidenceRequired: string[]
  verification: string
}

export const CHROME_PRODUCT_REVIEW_SKILL = {
  slug: 'chrome-product-review',
  specialist: 'platform' as const,
  objective: 'Inspect the rendered Avenize experience in a real browser and verify UI, product imagery, interaction, responsiveness, accessibility, and visual regressions with evidence.',
  risk: 'low' as const,
  approvalRequired: false,
  verification: 'Every material finding has browser evidence; every implemented fix is re-opened at the affected route and viewport and re-tested.',
  modes: ['ui', 'imagery', 'visual-regression', 'full'] as ChromeReviewMode[],
  checks: [
    'visual hierarchy and spacing',
    'navigation and interactive states',
    'desktop, tablet and mobile responsiveness',
    'accessibility basics and keyboard/focus behavior',
    'product imagery presence, quality, crop, focal point and context',
    'image loading, fallback and layout stability',
    'cross-page design consistency',
    'visual regression after UI changes',
    'evidence capture for every material finding',
  ],
  forbiddenActions: [
    'invent visual findings without browser evidence',
    'alter production state during inspection',
    'submit destructive or irreversible actions',
    'claim a fix is closed without re-verification',
  ],
} as const

export function buildChromeReviewRequest(question: string): ChromeReviewResult {
  const q = question.toLowerCase()
  const mode: ChromeReviewMode =
    q.includes('imagery') || q.includes('image') || q.includes('illustration') ? 'imagery' :
    q.includes('regression') || q.includes('after the fix') ? 'visual-regression' :
    q.includes('full') || q.includes('everything') ? 'full' : 'ui'

  return {
    mode,
    scope: {},
    findings: [],
    passedChecks: [],
    evidenceRequired: ['URL and route', 'viewport dimensions', 'browser-observed state or screenshot', 'affected element or component'],
    verification: CHROME_PRODUCT_REVIEW_SKILL.verification,
  }
}
