import { chromium } from 'playwright-core'
import { chromium as _c } from 'playwright-core'
import { mkdtempSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { createServer } from 'node:http'
import { readFileSync, existsSync } from 'node:fs'

// Serve the exact web bundle that ships inside the APK (assets/public) on a
// static origin, then load it in a mobile-sized Chromium and report any
// console errors, page errors, or blank-screen outcome. This verifies the
// packaged app boots, which a build log alone does not prove.
const root = '/workspace/project/fabric/android/app/src/main/assets/public'
const types = {
  '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css',
  '.json': 'application/json', '.png': 'image/png', '.svg': 'image/svg+xml',
  '.ico': 'image/x-icon', '.webmanifest': 'application/manifest+json',
  '.woff2': 'font/woff2', '.txt': 'text/plain', '.apk': 'application/vnd.android.package-archive',
}

const server = createServer((req, res) => {
  let p = decodeURIComponent(req.url.split('?')[0])
  if (p === '/') p = '/index.html'
  let f = join(root, p)
  if (!existsSync(f) && !p.includes('.')) f = join(root, 'index.html')
  if (!existsSync(f)) { res.writeHead(404); return res.end('nf') }
  const ext = f.slice(f.lastIndexOf('.'))
  res.writeHead(200, { 'Content-Type': types[ext] || 'application/octet-stream' })
  res.end(readFileSync(f))
})
await new Promise((r) => server.listen(0, '127.0.0.1', r))
const port = server.address().port
console.log('serving packaged bundle on', port)

const b = await chromium.launch({ executablePath: '/usr/bin/chromium', args: ['--no-sandbox'] })
const ctx = await b.newContext({
  viewport: { width: 390, height: 844 },
  deviceScaleFactor: 3,
  isMobile: true,
  hasTouch: true,
  userAgent: 'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120 Mobile Safari/537.36',
})
const p = await ctx.newPage()
const errors = []
const failed = []
p.on('console', (m) => { if (m.type() === 'error') errors.push(m.text().slice(0, 200)) })
p.on('pageerror', (e) => errors.push('PAGEERROR: ' + String(e).slice(0, 200)))
p.on('requestfailed', (r) => failed.push(r.url().slice(0, 120)))

await p.goto(`http://127.0.0.1:${port}/`, { waitUntil: 'networkidle', timeout: 45000 })
await p.waitForTimeout(3000)

const state = await p.evaluate(() => {
  const root = document.getElementById('root')
  return {
    rootChildren: root ? root.children.length : -1,
    bodyTextLen: (document.body.innerText || '').trim().length,
    title: document.title,
    hash: location.hash,
    hasSupabase: typeof window.supabase !== 'undefined',
  }
})
await p.screenshot({ path: '/tmp/apk-boot.png' })
console.log('boot state:', JSON.stringify(state))
console.log('console errors:', errors.length ? errors.slice(0, 6) : 'none')
console.log('failed requests:', failed.length ? failed.slice(0, 6) : 'none')

await b.close()
server.close()

const ok = state.rootChildren > 0 && state.bodyTextLen > 20 && errors.filter((e) => !e.includes('/g/collect')).length === 0
console.log(ok ? 'BOOT SMOKE: PASS' : 'BOOT SMOKE: REVIEW')
process.exit(ok ? 0 : 1)