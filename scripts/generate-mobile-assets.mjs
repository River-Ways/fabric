import { chromium } from 'playwright-core'
import { mkdirSync, readFileSync } from 'node:fs'
import path from 'node:path'

/**
 * Generate Capacitor launcher and splash assets from the approved secondary
 * app mark. The primary public wordmark is text-only and must never be used as
 * a square launcher icon.
 */
const DARK_MARK = readFileSync('public/brand/avenize-mark-dark.svg', 'utf8')
const BRAND_FOREST = '#12372A'
const BRAND_PARCHMENT = '#F5F1E6'

const LEGACY_SIZES = { mdpi: 48, hdpi: 72, xhdpi: 96, xxhdpi: 144, xxxhdpi: 192 }
const FOREGROUND_SIZES = { mdpi: 108, hdpi: 162, xhdpi: 216, xxhdpi: 324, xxxhdpi: 432 }
const SPLASH = {
  drawable: [480, 320],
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

const markUri = `data:image/svg+xml;base64,${Buffer.from(DARK_MARK).toString('base64')}`
const browser = await chromium.launch({ headless: true, args: ['--no-sandbox'] })

async function render(out, width, height, {
  background = 'transparent',
  scale = 1,
  circle = false,
} = {}) {
  mkdirSync(path.dirname(out), { recursive: true })
  const markSize = Math.round(Math.min(width, height) * scale)
  const html = `<!doctype html>
<html><head><meta charset="utf-8"><style>
html,body{margin:0;width:${width}px;height:${height}px;overflow:hidden;background:${background}}
body{display:grid;place-items:center}
img{display:block;width:${markSize}px;height:${markSize}px;object-fit:contain;${circle ? 'border-radius:50%;overflow:hidden' : ''}}
</style></head><body><img src="${markUri}" alt=""></body></html>`
  const context = await browser.newContext({ viewport: { width, height }, deviceScaleFactor: 1 })
  const page = await context.newPage()
  await page.setContent(html)
  await page.locator('img').evaluate(img => img.decode())
  await page.screenshot({ path: out, omitBackground: background === 'transparent' })
  await context.close()
  console.log('  wrote', out)
}

console.log('Android launcher icons — approved lowercase a-wave app mark')
for (const [dpi, size] of Object.entries(LEGACY_SIZES)) {
  const dir = `android/app/src/main/res/mipmap-${dpi}`
  await render(`${dir}/ic_launcher.png`, size, size, { background: BRAND_FOREST })
  await render(`${dir}/ic_launcher_round.png`, size, size, { background: 'transparent', circle: true })
  // The app-mark artwork includes a forest field. At 66% it sits inside the
  // Android adaptive safe zone and blends into the forest background layer.
  await render(`${dir}/ic_launcher_foreground.png`, FOREGROUND_SIZES[dpi], FOREGROUND_SIZES[dpi], {
    background: 'transparent',
    scale: 0.66,
  })
}

console.log('iOS universal app icon')
await render('ios/App/App/Assets.xcassets/AppIcon.appiconset/AppIcon-512@2x.png', 1024, 1024, {
  background: BRAND_FOREST,
})

console.log('iOS launch splash images')
const IOS_SPLASH = [
  ['splash-2732x2732-2.png', 910],
  ['splash-2732x2732-1.png', 1821],
  ['splash-2732x2732.png', 2732],
]
for (const [filename, size] of IOS_SPLASH) {
  await render(`ios/App/App/Assets.xcassets/Splash.imageset/${filename}`, size, size, {
    background: BRAND_PARCHMENT,
    scale: 0.34,
  })
}

console.log('Android splash screens — forest app mark on parchment')
for (const [directory, [width, height]] of Object.entries(SPLASH)) {
  await render(`android/app/src/main/res/${directory}/splash.png`, width, height, {
    background: BRAND_PARCHMENT,
    scale: 0.34,
  })
}

await browser.close()
console.log('Mobile brand assets generated from public/brand/avenize-mark-dark.svg.')
