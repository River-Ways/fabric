import { describe, expect, it } from 'vitest'
import { createElement } from 'react'
import { renderToStaticMarkup } from 'react-dom/server'
import { AvenizeIcon } from '../../../src/components/ui/avenize-icon'

describe('Avenize metric icon contract', () => {
  it.each(['trending-up', 'fire', 'chart', 'phone'] as const)(
    'renders the %s icon used by CRM and Leads metrics',
    name => {
      const markup = renderToStaticMarkup(createElement(AvenizeIcon, { name, 'aria-label': name }))
      expect(markup).toContain('<svg')
      expect(markup).toContain('aria-label')
    },
  )
})
