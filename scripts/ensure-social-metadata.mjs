// Social/answer-engine metadata for the pre-rendered marketing pages.
//
// The 37 pages under public/**/index.html are hand-authored, so their <title>,
// <meta name="description">, <link rel="canonical"> and JSON-LD are already
// correct — but they were written before social previews mattered and most carry
// no Open Graph tags and no Twitter card at all. Sharing
// https://avenize.com/pricing therefore produced no preview.
//
// This runs after `vite build` and only ADDS what is missing, deriving every
// value from the page's own existing metadata (canonical URL, title,
// description). An existing tag is never rewritten, so a page that states its
// own og:title keeps it, and re-running is a no-op.

import { readFile, writeFile, readdir, stat } from 'node:fs/promises'
import { join } from 'node:path'
import { fileURLToPath } from 'node:url'

const SITE = 'https://avenize.com'
const DEFAULT_IMAGE = `${SITE}/icons/icon-512.png`
const LOCALE = 'en_US'

const root = fileURLToPath(new URL('../dist/', import.meta.url))

const decode = (s) =>
  s.replace(/&amp;/g, '&').replace(/&lt;/g, '<').replace(/&gt;/g, '>')
    .replace(/&quot;/g, '"').replace(/&#39;/g, "'").trim()

const escapeAttr = (s) =>
  s.replace(/&/g, '&amp;').replace(/"/g, '&quot;').replace(/</g, '&lt;').replace(/>/g, '&gt;')

function firstMatch(html, re) {
  const m = html.match(re)
  return m ? decode(m[1]) : null
}

// The canonical link is authoritative; fall back to the page's directory.
function canonicalUrl(html, pathname) {
  const declared = firstMatch(html, /<link[^>]+rel=["']canonical["'][^>]*href=["']([^"']+)["']/i)
  if (declared) return declared
  const dir = pathname.replace(/\\/g, '/').replace(/^.*\/dist\//, '').replace(/\/index\.html$/, '')
  return dir ? `${SITE}/${dir}` : `${SITE}/`
}

async function walk(dir, files = []) {
  for (const entry of await readdir(dir, { withFileTypes: true })) {
    const path = join(dir, entry.name)
    if (entry.isDirectory()) await walk(path, files)
    else if (entry.name === 'index.html') files.push(path)
  }
  return files
}

const has = (html, needle) => new RegExp(needle, 'i').test(html)

let touched = 0
let scanned = 0

for (const file of await walk(root)) {
  // The SPA shell already carries a complete social block; leave it alone.
  if (file.replace(/\\/g, '/').endsWith('/dist/index.html')) continue

  scanned += 1
  const html = await readFile(file, 'utf8')

  const title =
    firstMatch(html, /<meta[^>]+property=["']og:title["'][^>]*content=["']([^"']*)["']/i) ??
    firstMatch(html, /<title[^>]*>([^<]*)<\/title>/i)
  const description =
    firstMatch(html, /<meta[^>]+property=["']og:description["'][^>]*content=["']([^"']*)["']/i) ??
    firstMatch(html, /<meta[^>]+name=["']description["'][^>]*content=["']([^"']*)["']/i)

  if (!title || !description) {
    console.warn(`SKIP ${file}: no usable title/description to derive from`)
    continue
  }

  const url = canonicalUrl(html, file)
  const image =
    firstMatch(html, /<meta[^>]+property=["']og:image["'][^>]*content=["']([^"']*)["']/i) ??
    DEFAULT_IMAGE

  const add = []
  if (!has(html, 'property=["\']og:type["\']')) add.push(['property', 'og:type', 'website'])
  if (!has(html, 'property=["\']og:url["\']')) add.push(['property', 'og:url', url])
  if (!has(html, 'property=["\']og:site_name["\']')) add.push(['property', 'og:site_name', 'Avenize'])
  if (!has(html, 'property=["\']og:locale["\']')) add.push(['property', 'og:locale', LOCALE])
  if (!has(html, 'property=["\']og:title["\']')) add.push(['property', 'og:title', title])
  if (!has(html, 'property=["\']og:description["\']')) add.push(['property', 'og:description', description])
  if (!has(html, 'property=["\']og:image["\']')) add.push(['property', 'og:image', image])
  if (image === DEFAULT_IMAGE && !has(html, 'property=["\']og:image:width["\']')) add.push(['property', 'og:image:width', '512'])
  if (image === DEFAULT_IMAGE && !has(html, 'property=["\']og:image:height["\']')) add.push(['property', 'og:image:height', '512'])
  if (!has(html, 'property=["\']og:image:alt["\']')) add.push(['property', 'og:image:alt', title])

  // Twitter reads Open Graph as a fallback, but the card type has no fallback —
  // without it there is no large-image preview on X at all.
  if (!has(html, 'name=["\']twitter:card["\']')) add.push(['name', 'twitter:card', image === DEFAULT_IMAGE ? 'summary' : 'summary_large_image'])
  if (!has(html, 'name=["\']twitter:url["\']')) add.push(['name', 'twitter:url', url])
  if (!has(html, 'name=["\']twitter:title["\']')) add.push(['name', 'twitter:title', title])
  if (!has(html, 'name=["\']twitter:description["\']')) add.push(['name', 'twitter:description', description])
  if (!has(html, 'name=["\']twitter:image["\']')) add.push(['name', 'twitter:image', image])

  if (add.length === 0) continue

  const tags = add.map(([attr, key, value]) => `<meta ${attr}="${key}" content="${escapeAttr(value)}">`).join('')
  // Insert before </head> so the tags stay with the rest of the metadata.
  const next = html.replace(/<\/head>/i, `${tags}</head>`)
  if (next === html) {
    console.warn(`SKIP ${file}: no </head> to insert into`)
    continue
  }
  await writeFile(file, next)
  touched += 1
}

await stat(root)
console.log(`Social metadata: ${touched} of ${scanned} pre-rendered pages updated.`)
