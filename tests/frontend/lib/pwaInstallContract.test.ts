import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { dirname, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'

const root = resolve(dirname(fileURLToPath(import.meta.url)), '../../..')
const read = (path: string) => readFileSync(resolve(root, path), 'utf8')

describe('Avenize direct PWA installation contract', () => {
  const manifest = JSON.parse(read('public/manifest.json')) as {
    start_url: string
    scope: string
    display: string
    icons: Array<{ src: string; sizes: string; purpose?: string }>
  }

  it('launches the authenticated app inside a standalone install scope', () => {
    expect(manifest.start_url).toBe('/app')
    expect(manifest.scope).toBe('/')
    expect(manifest.display).toBe('standalone')
  })

  it('uses the generated official brand assets, including a maskable icon', () => {
    expect(manifest.icons).toEqual(expect.arrayContaining([
      expect.objectContaining({ src: '/brand/avenize-icon-192.png', sizes: '192x192' }),
      expect.objectContaining({ src: '/brand/avenize-icon-512.png', sizes: '512x512' }),
      expect.objectContaining({ src: '/brand/avenize-maskable-512.png', sizes: '512x512', purpose: 'maskable' }),
    ]))
    const html = read('index.html')
    expect(html).toContain('/brand/avenize-icon-192.png')
    expect(html).toContain('/brand/avenize-apple-touch-icon.png')
  })

  it('registers the service worker on the app host and exposes the install guide', () => {
    const boot = read('public/boot.js')
    expect(boot).toContain("manifest.href = '/manifest.json'")
    expect(boot).toContain("navigator.serviceWorker.register('/sw.js')")
    const routes = read('src/App.tsx')
    expect(routes).toContain('<Route path="/install" element={guarded(<InstallPage />)} />')
  })

  it('shares the one-shot browser install event with the dedicated install page', () => {
    const prompt = read('src/components/PWAInstallPrompt.tsx')
    const page = read('src/pages/Install.tsx')
    expect(prompt).toContain("addEventListener('beforeinstallprompt'")
    expect(prompt).toContain('event.preventDefault()')
    expect(prompt).toContain('window.__avenizeInstallPrompt = promptEvent')
    expect(prompt).toContain("avenize:pwa-install-available")
    expect(prompt).toContain("avenize:pwa-install-consumed")
    expect(page).toContain('window.__avenizeInstallPrompt')
    expect(page).toContain("avenize:pwa-install-available")
  })

  it('never caches authenticated API responses as offline application data', () => {
    const worker = read('public/sw.js')
    expect(worker).toContain('isApiPath')
    expect(worker).toContain('networkFirstWithOfflineIndicator(request)')
    expect(worker).toContain("url.pathname.startsWith('/auth/v1/')")
    expect(worker).toContain("url.pathname.startsWith('/rest/v1/')")
  })
})
