import { describe, expect, it } from 'vitest'
import { existsSync, readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const ROOT = resolve(__dirname, '../../..')
const STATIC_PAGES = [
  'public/marketing/index.html',
  'public/download/index.html',
]

describe('static marketing pages comply with strict script-src', () => {
  for (const filename of STATIC_PAGES) {
    it(`${filename} contains no executable inline script`, () => {
      const html = readFileSync(resolve(ROOT, filename), 'utf8')
      const tags = [...html.matchAll(/<script\b([^>]*)>([\s\S]*?)<\/script>/gi)]
      const executable = tags.filter(([, attrs]) => !/\btype\s*=\s*["']application\/ld\+json["']/i.test(attrs))
      expect(executable.length).toBeGreaterThan(0)
      for (const [, attrs, body] of executable) {
        expect(body.trim(), 'executable script body must be empty').toBe('')
        const src = attrs.match(/\bsrc\s*=\s*["'](\/[^"']+\.js)["']/i)?.[1]
        expect(src, 'executable script must use a local external JS file').toBeTruthy()
        expect(existsSync(resolve(ROOT, 'public' + src))).toBe(true)
      }
    })
  }

  it('the homepage interaction and download install logic remain external assets', () => {
    expect(readFileSync(resolve(ROOT, 'public/marketing/relationship-map.js'), 'utf8'))
      .toContain('.relationship-node')
    expect(readFileSync(resolve(ROOT, 'public/download/install.js'), 'utf8'))
      .toContain('beforeinstallprompt')
  })

  it('the Cloudflare script-src remains strict and permits local scripts', () => {
    const worker = readFileSync(resolve(ROOT, 'cloudflare/worker.ts'), 'utf8')
    const policy = worker.match(/script-src ([^;]+);/)?.[1] ?? ''
    expect(policy).toContain("'self'")
    expect(policy).not.toContain("'unsafe-inline'")
  })
})
