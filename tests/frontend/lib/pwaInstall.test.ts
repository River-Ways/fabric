import { readFileSync, existsSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { describe, expect, it } from 'vitest'

const fromTest = (path: string) => fileURLToPath(new URL(path, import.meta.url))

describe('Avenize installable web app contract', () => {
  it('publishes a standalone manifest scoped to the app origin', () => {
    const manifest = JSON.parse(readFileSync(fromTest('../../../public/manifest.json'), 'utf8'))
    expect(manifest.display).toBe('standalone')
    expect(manifest.start_url).toBe('/app')
    expect(manifest.scope).toBe('/')
    expect(manifest.theme_color).toBe('#12372A')
    expect(manifest.icons).toEqual(expect.arrayContaining([
      expect.objectContaining({ sizes: '192x192', type: 'image/png' }),
      expect.objectContaining({ sizes: '512x512', type: 'image/png' }),
    ]))

    for (const icon of manifest.icons) {
      const iconPath = fromTest(`../../../public/${icon.src.replace(/^\//, '')}`)
      expect(existsSync(iconPath), `missing PWA icon: ${icon.src}`).toBe(true)
      const png = readFileSync(iconPath)
      expect(png.subarray(0, 8).toString('hex')).toBe('89504e470d0a1a0a')
      expect(png.readUInt32BE(16)).toBe(Number(icon.sizes.split('x')[0]))
      expect(png.readUInt32BE(20)).toBe(Number(icon.sizes.split('x')[1]))
    }
  })

  it('keeps the install manifest and service worker on the app origin', () => {
    const boot = readFileSync(fromTest('../../../public/boot.js'), 'utf8')
    const html = readFileSync(fromTest('../../../index.html'), 'utf8')
    expect(html).not.toContain('rel="manifest"')
    expect(boot).toContain("host === 'app.avenize.com'")
    expect(boot).toContain("manifest.href = '/manifest.json'")
    expect(boot).toContain("navigator.serviceWorker.register('/sw.js')")
    expect(boot).toContain("link.href = '/download/index.html'")
  })

  it('exposes a public install route and a website entry point', () => {
    const app = readFileSync(fromTest('../../../src/App.tsx'), 'utf8')
    const download = readFileSync(fromTest('../../../public/download/index.html'), 'utf8')
    const install = readFileSync(fromTest('../../../src/pages/Install.tsx'), 'utf8')
    expect(app).toContain('path="/install"')
    expect(app).toContain("import('./pages/Install')")
    expect(download).toContain('https://app.avenize.com/install')
    expect(install).toContain("avenize:pwa-install-available")
    expect(install).toContain('Add to Home Screen')
  })
})
