/**
 * Static server for the built SPA, with history fallback.
 *
 * python3 -m http.server is not enough for this app: it 404s on client routes
 * like /login and /pricing, which makes the UI audit report phantom failures.
 * This mirrors what Vercel's rewrite does in production — serve the file if it
 * exists, otherwise hand back the shell and let the router take over.
 *
 * Usage: node scripts/serve-dist.mjs [port] [distDir]
 */
import { createServer } from 'node:http'
import { readFile, stat } from 'node:fs/promises'
import { join, normalize, extname } from 'node:path'

const PORT = Number(process.argv[2] || 12000)
const ROOT = process.argv[3] || 'dist'

const TYPES = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.mjs': 'text/javascript; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.webmanifest': 'application/manifest+json; charset=utf-8',
  '.png': 'image/png',
  '.jpg': 'image/jpeg',
  '.jpeg': 'image/jpeg',
  '.svg': 'image/svg+xml',
  '.ico': 'image/x-icon',
  '.woff': 'font/woff',
  '.woff2': 'font/woff2',
  '.txt': 'text/plain; charset=utf-8',
  '.xml': 'application/xml; charset=utf-8',
  '.apk': 'application/vnd.android.package-archive',
}

async function tryFile(path) {
  try {
    const s = await stat(path)
    if (s.isFile()) return s
  } catch { /* not a file */ }
  return null
}

const server = createServer(async (req, res) => {
  const urlPath = decodeURIComponent(new URL(req.url, 'http://localhost').pathname)
  // normalize() collapses any ../ before it can escape ROOT.
  const safe = normalize(urlPath).replace(/^(\.\.[/\\])+/, '')
  const candidates = [join(ROOT, safe)]
  if (!extname(safe)) candidates.push(join(ROOT, safe, 'index.html'))

  for (const c of candidates) {
    const s = await tryFile(c)
    if (s) {
      const body = await readFile(c)
      res.writeHead(200, {
        'Content-Type': TYPES[extname(c)] || 'application/octet-stream',
        'Content-Length': s.size,
      })
      res.end(body)
      return
    }
  }

  // History fallback for client-side routes; real 404 for missing assets so a
  // broken bundle reference is still visible instead of silently returning HTML.
  if (extname(safe) && extname(safe) !== '.html') {
    res.writeHead(404, { 'Content-Type': 'text/plain' })
    res.end('Not found')
    return
  }
  const shell = await readFile(join(ROOT, 'index.html'))
  res.writeHead(200, { 'Content-Type': 'text/html; charset=utf-8' })
  res.end(shell)
})

server.listen(PORT, '0.0.0.0', () => {
  console.log(`serving ${ROOT} on http://0.0.0.0:${PORT} (SPA fallback enabled)`)
})