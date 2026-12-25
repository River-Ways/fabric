import { chromium } from '@playwright/test'
import { copyFileSync, mkdirSync, readFileSync } from 'node:fs'

// Build all native launcher and splash artwork from the approved uploaded Avenize mark.
const BRAND = '#12372A'
const PAPER = '#F5F1E6'
const mark = readFileSync('public/brand/avenize-mark-dark.jpg').toString('base64')
const markData = `data:image/jpeg;base64,${mark}`

 // Self-host the variable fonts used by the static marketing surface.
const fontAssets = [
  ['node_modules/@fontsource-variable/fraunces/files/fraunces-latin-wght-normal.woff2', 'public/fonts/fraunces-latin-wght-normal.woff2'],
  ['node_modules/@fontsource-variable/inter/files/inter-latin-wght-normal.woff2', 'public/fonts/inter-latin-wght-normal.woff2'],
  ['node_modules/@fontsource-variable/jetbrains-mono/files/jetbrains-mono-latin-wght-normal.woff2', 'public/fonts/jetbrains-mono-latin-wght-normal.woff2'],
]
mkdirSync('public/fonts/licenses', { recursive: true })
for (const [source, destination] of fontAssets) copyFileSync(source, destination)
copyFileSync('node_modules/@fontsource-variable/fraunces/LICENSE', 'public/fonts/licenses/Fraunces-OFL.txt')
copyFileSync('node_modules/@fontsource-variable/inter/LICENSE', 'public/fonts/licenses/Inter-OFL.txt')
copyFileSync('node_modules/@fontsource-variable/jetbrains-mono/LICENSE', 'public/fonts/licenses/JetBrains-Mono-OFL.txt')
const SIZES = { mdpi: 48, hdpi: 72, xhdpi: 96, xxhdpi: 144, xxxhdpi: 192 }
const FG_SIZES = { mdpi: 108, hdpi: 162, xhdpi: 216, xxhdpi: 324, xxxhdpi: 432 }
// Uses the browser installed by `npx playwright install chromium`.
const browser = await chromium.launch({ headless: true })

async function render(out, width, height, markup) {
  const context = await browser.newContext({ viewport: { width, height }, deviceScaleFactor: 1 })
  const page = await context.newPage()
  await page.setContent(markup)
  await page.screenshot({ path: out, omitBackground: false, ...(out.endsWith('.jpg') ? { type: 'jpeg', quality: 92 } : {}) })
  await context.close()
  console.log('wrote', out)
}
function iconSvg(size, inset = 0) {
  const extent = 1024 - inset * 2
  return `<svg xmlns="http://www.w3.org/2000/svg" width="${size}" height="${size}" viewBox="0 0 1024 1024"><rect width="1024" height="1024" fill="${BRAND}"/><image href="${markData}" x="${inset}" y="${inset}" width="${extent}" height="${extent}" preserveAspectRatio="xMidYMid meet"/></svg>`
}
function pageSvg(width, height) {
  const side = Math.round(Math.min(width, height) * 0.42)
  return `<html><body style="margin:0;width:${width}px;height:${height}px;background:${PAPER};display:grid;place-items:center"><img src="${markData}" style="width:${side}px;height:${side}px;object-fit:contain" /></body></html>`
}

function socialSvg(width, height) {
  const markSize = 250
  return `<html><body style="margin:0;width:${width}px;height:${height}px;background:${BRAND};color:${PAPER};display:flex;align-items:center;justify-content:center;gap:34px;font-family:Arial,sans-serif"><img src="${markData}" style="width:${markSize}px;height:${markSize}px;object-fit:contain" /><div style="font-size:88px;font-weight:600;letter-spacing:-4px">avenize</div></body></html>`
}

for (const [dpi, size] of Object.entries(SIZES)) {
  const dir = `android/app/src/main/res/mipmap-${dpi}`
  await render(`${dir}/ic_launcher.png`, size, size, iconSvg(size))
  await render(`${dir}/ic_launcher_round.png`, size, size, iconSvg(size))
  await render(`${dir}/ic_launcher_foreground.png`, FG_SIZES[dpi], FG_SIZES[dpi], iconSvg(FG_SIZES[dpi], 140))
}

const androidSplash = {
  drawable: [480, 320],
  'drawable-land-mdpi': [480, 320], 'drawable-land-hdpi': [800, 480],
  'drawable-land-xhdpi': [1280, 720], 'drawable-land-xxhdpi': [1600, 960],
  'drawable-land-xxxhdpi': [1920, 1280], 'drawable-port-mdpi': [320, 480],
  'drawable-port-hdpi': [480, 800], 'drawable-port-xhdpi': [720, 1280],
  'drawable-port-xxhdpi': [960, 1600], 'drawable-port-xxxhdpi': [1280, 1920],
}
for (const [dir, [width, height]] of Object.entries(androidSplash)) {
  await render(`android/app/src/main/res/${dir}/avenize_splash.jpg`, width, height, pageSvg(width, height))
}

// Web/PWA icons are emitted as PNG so browser and iOS home-screen consumers
// do not depend on JPEG icon support. Dimensions match the manifest declarations.
await render('public/brand/avenize-icon-192.png', 192, 192, iconSvg(192))
await render('public/brand/avenize-icon-512.png', 512, 512, iconSvg(512))
await render('public/brand/avenize-maskable-512.png', 512, 512, iconSvg(512, 140))
await render('public/brand/avenize-apple-touch-icon.png', 180, 180, iconSvg(180))
await render('public/og-image.png', 1200, 630, socialSvg(1200, 630))

// Xcode's universal app icon and launch-screen image set.
await render('ios/App/App/Assets.xcassets/AppIcon.appiconset/AppIcon-512@2x.png', 1024, 1024, iconSvg(1024))
await render('ios/App/App/Assets.xcassets/Splash.imageset/avenize-splash-1x.jpg', 1366, 1366, pageSvg(1366, 1366))
await render('ios/App/App/Assets.xcassets/Splash.imageset/avenize-splash.jpg', 2732, 2732, pageSvg(2732, 2732))
// Stay below Chromium's maximum screenshot pixel area (4096 × 4096).
await render('ios/App/App/Assets.xcassets/Splash.imageset/avenize-splash-3x.jpg', 4096, 4096, pageSvg(4096, 4096))
await browser.close()
console.log('Native Avenize branding assets generated successfully.')
