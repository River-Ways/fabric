import { describe, it, expect } from 'vitest'
import { readFileSync } from 'node:fs'
import { runInNewContext } from 'node:vm'

const source = readFileSync('public/marketing-consent.js', 'utf8')

function runConsentScript(pathname: string, search = '', hash = '') {
  const injected: Array<{ src?: string; dataset?: Record<string, string> }> = []
  const document = {
    readyState: 'complete',
    querySelector(selector: string) {
      return selector === 'meta[name="meta-pixel-id"]' ? { content: '1234567890' } : null
    },
    createElement(tag: string) {
      return {
        tagName: tag.toUpperCase(),
        dataset: {} as Record<string, string>,
        addEventListener() {},
        setAttribute() {},
      }
    },
    head: { appendChild(element: { src?: string; dataset?: Record<string, string> }) { injected.push(element) } },
    body: { appendChild() {} },
  }
  const window = {
    location: { hostname: 'avenize.com', pathname, search, hash },
    dataLayer: [] as unknown[],
    gtag(...args: unknown[]) { window.dataLayer.push(args) },
  }
  const localStorage = {
    getItem(key: string) {
      return key === 'cookie_consent'
        ? JSON.stringify({ essential: true, analytics: false, marketing: true, functional: false })
        : null
    },
  }
  runInNewContext(source, { window, document, localStorage })
  return injected.filter((element) => element.src?.includes('fbevents.js'))
}

describe('static marketing consent Meta URL privacy', () => {
  it('loads Meta only on a clean, canonical marketing page after marketing consent', () => {
    expect(runConsentScript('/pricing')).toHaveLength(1)
  })

  it.each([
    ['/join/invite-secret', '', ''],
    ['/sign/opaque-signing-token', '', ''],
    ['/portal/invite-token', '', ''],
    ['/quote/customer-token', '', ''],
    ['/lead/private-token', '', ''],
    ['/pricing', '?token=invite-secret', ''],
    ['/pricing', '?email=person%40example.com', ''],
    ['/pricing', '', '#access_token=private'],
    ['/resources/abcdefghijklmnopqrstuvwx', '', ''],
  ])('does not load Meta on unsafe URL %s%s%s', (pathname, search, hash) => {
    expect(runConsentScript(pathname, search, hash)).toHaveLength(0)
  })
})
