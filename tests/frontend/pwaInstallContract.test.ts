import { describe, expect, it } from 'vitest'
import { existsSync, readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const read = (path: string) => readFileSync(resolve(process.cwd(), path), 'utf8')

describe('Avenize installable web app contract', () => {
  const manifest = JSON.parse(read('public/manifest.json')) as {
    id: string
    start_url: string
    scope: string
    display: string
    orientation?: string
    icons: Array<{ src: string; sizes: string; type: string; purpose?: string }>
  }
  const html = read('index.html')
  const boot = read('public/boot.js')
  const serviceWorker = read('public/sw.js')
  const routes = read('src/App.tsx')

  it('uses the app origin and a standalone install experience', () => {
    expect(manifest.id).toBe('https://app.avenize.com/app')
    expect(manifest.start_url).toBe('https://app.avenize.com/app')
    expect(manifest.scope).toBe('https://app.avenize.com/')
    expect(manifest.display).toBe('standalone')
    expect(manifest.orientation).toBe('any')
  })

  it('references real, version-controlled PNG icons for installation', () => {
    expect(manifest.icons.length).toBeGreaterThanOrEqual(2)
    for (const icon of manifest.icons) {
      expect(icon.type).toBe('image/png')
      expect(existsSync(resolve(process.cwd(), `public${icon.src}`))).toBe(true)
    }
    expect(html).toContain('rel="apple-touch-icon" href="/icons/icon-192x192.png"')
  })

  it('registers the manifest and service worker only on the app host', () => {
    expect(boot).toContain("manifest.href = '/manifest.json'")
    expect(boot).toContain("navigator.serviceWorker.register('/sw.js')")
    expect(boot).toContain("host === 'app.avenize.com'")
    expect(serviceWorker).toContain("'/manifest.json'")
    expect(serviceWorker).toContain("const CACHE_VERSION = 'v12'")
    expect(serviceWorker).toContain("'/icons/icon-192x192.png'")
    expect(serviceWorker).toContain("'/icons/icon-512x512.png'")
    expect(serviceWorker).toContain("request.mode === 'navigate'")
  })

  it('keeps install instructions on semantic workspace-aware surface tokens', () => {
    const downloadPage = read('src/pages/DownloadApp.tsx')
    expect(downloadPage).toContain('bg-[var(--av-surface)]')
    expect(downloadPage).not.toContain('bg-white')
  })

  it('keeps the marketing download route reachable in the application router', () => {
    expect(boot).toContain("link.href = '/download/'")
    expect(routes).toContain('path="/download"')
    expect(routes).toContain('lazy(() => import(\'./pages/DownloadApp\'))')
  })
})
