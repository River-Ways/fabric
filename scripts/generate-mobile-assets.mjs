import { chromium } from 'playwright-core'
import { mkdirSync, readFileSync } from 'node:fs'
import { dirname } from 'node:path'

// Generate native launcher/splash assets, the iOS icon, and the social preview from the canonical Avenize mark.
const BRAND_DARK = '#111410'
const BRAND_ACCENT = '#D8F45B'

// Use the canonical mark asset, excluding its background plate and title.
// Keep its native 64×64 geometry and use matching viewBoxes in every output.
const source = readFileSync('public/brand/avenize-mark.svg', 'utf8')
const inner = source
  .replace(/<svg[^>]*>/, '')
  .replace(/<title>[\s\S]*?<\/title>/, '')
  .replace(/<rect\b[^>]*\/>/g, '')
  .replace(/<\/svg>\s*$/, '')
  .trim()
if (!inner.includes('M9 20 31.8 8 55 20 32 32 9 20Z') || !inner.includes('M9 29 17 24.8 32 32.6')) {
  throw new Error('Canonical Avenize mark geometry was not found; refusing to generate incorrect layered-mark assets.')
}
if (!source.includes(BRAND_ACCENT) || !source.includes('#F5F5F0')) {
  throw new Error('Canonical Avenize mark colors do not match the approved Obsidian/Lime/Porcelain palette.')
}

const SIZES = { mdpi: 48, hdpi: 72, xhdpi: 96, xxhdpi: 144, xxxhdpi: 192 }
const FG_SIZES = { mdpi: 108, hdpi: 162, xhdpi: 216, xxhdpi: 324, xxxhdpi: 432 }

function svgPage(innerContent, size, markScale, ground, rounded) {
  const cornerRadius = rounded ? 11.75 : 0
  return `<svg xmlns="http://www.w3.org/2000/svg" width="${size}" height="${size}" viewBox="0 0 64 64">
  ${ground ? `<rect width="64" height="64" ${rounded ? `rx="${cornerRadius}"` : ''} fill="${ground}"/>` : ''}
  <g transform="translate(32,32) scale(${markScale}) translate(-32,-32)">${innerContent}</g>
</svg>`
}

// CI and developer environments may install Chromium in different locations.
// Keep the Linux CI default, but allow an explicit executable path for local runners.
const chromiumExecutable = process.env.CHROMIUM_EXECUTABLE_PATH || '/usr/bin/chromium'
const b = await chromium.launch({
  executablePath: chromiumExecutable,
  args: ['--no-sandbox'],
}).catch((error) => {
  throw new Error(
    `Unable to launch Chromium at "${chromiumExecutable}". Install Chromium or set CHROMIUM_EXECUTABLE_PATH to its executable path. Original error: ${error instanceof Error ? error.message : String(error)}`,
  )
})

async function render(html, out, w, h, transparent) {
  mkdirSync(dirname(out), { recursive: true })
  const ctx = await b.newContext({ viewport: { width: w, height: h }, deviceScaleFactor: 1 })
  const p = await ctx.newPage()
  await p.setContent(html)
  await p.waitForTimeout(300)
  await p.screenshot({ path: out, omitBackground: !!transparent })
  await ctx.close()
  console.log('  wrote', out)
}

console.log('Legacy square launcher icons')
for (const [dpi, size] of Object.entries(SIZES)) {
  const dir = `android/app/src/main/res/mipmap-${dpi}`
  const svg = svgPage(inner, size, 1.045, BRAND_DARK, false)
  // rounded variant for ic_launcher_round
  const svgRound = svgPage(inner, size, 1.045, BRAND_DARK, true)
  await render(svg, `${dir}/ic_launcher.png`, size, size, false)
  // Preserve transparent corners for the legacy round icon variant.
  await render(svgRound, `${dir}/ic_launcher_round.png`, size, size, true)
  // adaptive foreground: transparent, mark inside the 66% safe zone
  const fg = svgPage(inner, FG_SIZES[dpi], 0.70, null, false)
  await render(fg, `${dir}/ic_launcher_foreground.png`, FG_SIZES[dpi], FG_SIZES[dpi], true)
}

console.log('Splash screens')
const SPLASH = {
  'drawable': [480, 320],
  'drawable-land-mdpi': [480, 320],
  'drawable-land-hdpi': [800, 480],
  'drawable-land-xhdpi': [1280, 720],
  'drawable-land-xxhdpi': [1600, 960],
  'drawable-land-xxxhdpi': [1920, 1280],
  'drawable-port-mdpi': [320, 480],
  'drawable-port-hdpi': [480, 800],
  'drawable-port-xhdpi': [720, 1280],
  'drawable-port-xxhdpi': [960, 1600],
  'drawable-port-xxxhdpi': [1280, 1920],
}
for (const [dir, [w, h]] of Object.entries(SPLASH)) {
  const markPx = Math.round(Math.min(w, h) * 0.30)
  const html = `<body style="margin:0;width:${w}px;height:${h}px;background:${BRAND_DARK};display:flex;align-items:center;justify-content:center">
    <svg xmlns="http://www.w3.org/2000/svg" width="${markPx}" height="${markPx}" viewBox="0 0 64 64" aria-label="Avenize layered mark">
      <g>${inner}</g>
    </svg></body>`
  await render(html, `android/app/src/main/res/${dir}/splash.png`, w, h, false)
}
// iOS app icon (single universal 1024×1024 asset referenced by Contents.json).
// iOS applies its own icon mask; provide a full-bleed square source, not pre-rounded corners.
const iosSvg = svgPage(inner, 1024, 1.045, BRAND_DARK, false)
await render(iosSvg, 'ios/App/App/Assets.xcassets/AppIcon.appiconset/AppIcon-512@2x.png', 1024, 1024, false)

// Cross-platform web install assets. Apple touch icons and common PWA install
// surfaces need raster fallbacks even though the manifest also ships SVG icons.
await render(svgPage(inner, 180, 1.045, BRAND_DARK, false), 'public/apple-touch-icon.png', 180, 180, false)
await render(svgPage(inner, 192, 1.045, BRAND_DARK, false), 'public/icons/icon-192.png', 192, 192, false)
await render(svgPage(inner, 512, 1.045, BRAND_DARK, false), 'public/icons/icon-512.png', 512, 512, false)

// Social preview: simple, legible brand lockup at Open Graph's 1200×630 size.
// The canonical mark is normally Porcelain on Obsidian; recolor only its main
// path for the Porcelain social-preview tile so the mark retains contrast.
const ogMark = inner.replaceAll('fill="#F5F5F0"', 'fill="#111410"')
if (!ogMark.includes('fill="#111410"') || !ogMark.includes('fill="#D8F45B"')) {
  throw new Error('Open Graph mark recoloring failed; refusing to generate a low-contrast social preview.')
}
const og = `<!doctype html><html><body style="margin:0;width:1200px;height:630px;background:#111410;color:#F5F5F0;font-family:Arial,Helvetica,sans-serif;display:flex;align-items:center;justify-content:center">
<div style="width:100%;height:100%;box-sizing:border-box;padding:76px 88px;display:flex;align-items:center;gap:52px">
<div style="width:176px;height:176px;border-radius:38px;background:#F5F5F0;display:flex;align-items:center;justify-content:center;flex-shrink:0">
<svg xmlns="http://www.w3.org/2000/svg" width="142" height="142" viewBox="0 0 64 64">${ogMark}</svg>
</div>
<div><div style="font-size:26px;letter-spacing:7px;text-transform:uppercase;color:#D8F45B;font-weight:700;margin-bottom:24px">AVENIZE</div><div style="font-size:58px;line-height:1.08;font-weight:700;max-width:760px">The Business<br/>Operating System</div><div style="font-size:25px;line-height:1.4;color:#C2C8BA;margin-top:26px;max-width:760px">People, customers, money and work — connected.</div></div>
</div></body></html>`
const ogPage = await b.newPage({ viewport: { width: 1200, height: 630 }, deviceScaleFactor: 1 })
await ogPage.setContent(og)
await ogPage.screenshot({ path: 'public/og-image.png' })
await ogPage.close()
await b.close()
console.log('done')