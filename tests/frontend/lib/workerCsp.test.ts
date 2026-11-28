import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { fileURLToPath } from 'node:url'

const root = resolve(fileURLToPath(new URL('.', import.meta.url)), '../../..')

describe('Cloudflare worker CSP contract', () => {
  const worker = readFileSync(resolve(root, 'cloudflare/worker.ts'), 'utf8')

  it('allows the Cloudflare Web Analytics beacon by its exact script URL', () => {
    expect(worker).toContain('https://static.cloudflareinsights.com/beacon.min.js')
    expect(worker).toContain("connect-src 'self'")
  })

  it('keeps executable inline scripts and inline event handlers blocked', () => {
    expect(worker).toContain("script-src-attr 'none'")
    const scriptDirective = worker.match(/script-src[^;]*/)?.[0] ?? ''
    expect(scriptDirective).not.toContain("'unsafe-inline'")
  })

  it('loads marketing and install interactions as same-origin external scripts', () => {
    const marketing = readFileSync(resolve(root, 'public/marketing/index.html'), 'utf8')
    const download = readFileSync(resolve(root, 'public/download/index.html'), 'utf8')
    expect(marketing).toContain('<script src="/marketing/marketing.js" defer></script>')
    expect(marketing).toContain('src="/brand/avenize-mark.svg"')
    expect(download).toContain('<script src="/download/download.js" defer></script>')
  })
})
