import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'

const ROOT = join(__dirname, '..', '..', '..')
const read = (path: string) => readFileSync(join(ROOT, path), 'utf8')

describe('Ads Gate Cloudflare routing contract', () => {
  it('accepts the authoritative app zone route rather than obsolete custom-domain provisioning', () => {
    const gate = read('scripts/ads-readiness-gate.mjs')
    const wrangler = read('wrangler.jsonc')
    expect(wrangler).toContain('"pattern": "app.avenize.com/*"')
    expect(wrangler).toContain('"zone_name": "avenize.com"')
    expect(wrangler).toContain('"workers_dev": false')
    expect(gate).toContain('"pattern": "app.avenize.com/*"')
    expect(gate).toContain('"zone_name": "avenize.com"')
    expect(gate).not.toContain('"custom_domain": true')
  })
})
