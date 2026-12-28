import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const files = [
  'src/components/MarketingFooter.tsx',
  'src/pages/IndustryPage.tsx',
  'src/pages/Pricing.tsx',
  'src/pages/PublicCompare.tsx',
  'src/pages/PublicAnswers.tsx',
  'src/pages/GrowthTools.tsx',
  'src/pages/GrowthResources.tsx',
  'src/pages/Login.tsx',
  'src/pages/Signup.tsx',
]

describe('Avenize primary wordmark contract', () => {
  it('keeps the login primary lockup text-only', () => {
    const login = readFileSync(resolve(process.cwd(), 'src/pages/Login.tsx'), 'utf8')
    expect(login).toContain('avenize')
    expect(login).not.toContain('AvenizeMark')
  })

  it.each(files)('%s uses the lowercase text-only wordmark', (path) => {
    const source = readFileSync(resolve(process.cwd(), path), 'utf8')
    expect(source).toContain('avenize')
    expect(source).not.toContain('AvenizeMark')
    expect(source).not.toContain('>Avenize</span>')
    expect(source).not.toContain('>AVENIZE</span>')
  })
})
