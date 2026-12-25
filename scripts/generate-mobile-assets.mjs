import { chromium } from 'playwright-core'
import { readFileSync, writeFileSync } from 'node:fs'
import { execFileSync } from 'node:child_process'

// Generate the Android launcher + splash art from the canonical Avenize mark so
// the installed app uses the same lowercase text-only wordmark identity as the web app.
const BRAND_DARK = '#12372A'
const BRAND_MAIN = '#0F7A55'
const BRAND_ACCENT = '#D9A21B'
const GROUND = '#F5F1E6'

const source = readFileSync('public/logo.svg', 'utf8')
const inner = source.replace(/<svg[^>]*>/, '').replace(/<title>[\s\S]*?<\/title>/, '').replace(/<\/svg>\s*$/, '').trim()

const SIZES = { mdpi: 48, hdpi: 72, xhdpi: 96, xxhdpi: 144, xxxhdpi: 192 }
const FG_SIZES = { mdpi: 108, hdpi: 162, xhdpi: 216, xxhdpi: 324, xxxhdpi: 432 }

function svgPage(innerContent, size, markScale, ground, rounded) {
  return `<svg xmlns="http://www.w3.org/2000/svg" width="${size}" height="${size}" viewBox="0 0 1254 1254">
  <defs>
    <linearGradient id="g" x1="0" y1="0" x2="1254" y2="1254" gradientUnits="userSpaceOnUse">
      <stop offset="0%" stop-color="${BRAND_MAIN}"/><stop offset="100%" stop-color="${BRAND_ACCENT}"/>
    </linearGradient>
  </defs>
  ${ground ? `<rect width="1254" height="1254" ${rounded ? 'rx="230"' : ''} fill="${ground}"/>` : ''}
  <g transform="translate(627,627) scale(${markScale}) translate(-160,-36)">${inner}</g>
</svg>`
}

const b = await chromium.launch({ args: ['--no-sandbox'] })

async function render(html, out, w, h, transparent) {
  const ctx = await b.newContext({ viewport: { width: w, height: h }, deviceScaleFactor: 1 })
  const p = await ctx.newPage()
  await p.setContent(`<style>html,body{margin:0;padding:0}</style>${html}`)
  await p.waitForTimeout(300)
  await p.screenshot({ path: out, omitBackground: !!transparent })
  await ctx.close()
  console.log('  wrote', out)
}

console.log('Legacy square launcher icons')
for (const [dpi, size] of Object.entries(SIZES)) {
  const dir = `android/app/src/main/res/mipmap-${dpi}`
  const svg = svgPage(inner, size, 2.8, GROUND, false)
  // rounded variant for ic_launcher_round
  const svgRound = svgPage(inner, size, 2.8, GROUND, true)
  await render(svg, `${dir}/ic_launcher.png`, size, size, false)
  await render(svgRound, `${dir}/ic_launcher_round.png`, size, size, false)
  // adaptive foreground: transparent, mark inside the 66% safe zone
  const fg = svgPage(inner, FG_SIZES[dpi], 2.6, null, false)
  await render(fg, `${dir}/ic_launcher_foreground.png`, FG_SIZES[dpi], FG_SIZES[dpi], true)
}

console.log('iOS wordmark app icon')
await render(svgPage(inner, 1024, 2.8, GROUND, false), 'ios/App/App/Assets.xcassets/AppIcon.appiconset/AppIcon-512@2x.png', 1024, 1024, false)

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
  const html = `<body style="margin:0;width:${w}px;height:${h}px;background:${GROUND};display:flex;align-items:center;justify-content:center">
    <svg xmlns="http://www.w3.org/2000/svg" width="${markPx}" height="${markPx}" viewBox="0 0 1254 1254">
      <defs><linearGradient id="g" x1="0" y1="0" x2="1254" y2="1254" gradientUnits="userSpaceOnUse">
        <stop offset="0%" stop-color="${BRAND_DARK}"/><stop offset="100%" stop-color="${BRAND_MAIN}"/></linearGradient></defs>
      <g transform="translate(627,627) scale(2.8) translate(-160,-36)">${inner}</g>
    </svg></body>`
  await render(html, `android/app/src/main/res/${dir}/splash.png`, w, h, false)
}
await b.close()
console.log('done')