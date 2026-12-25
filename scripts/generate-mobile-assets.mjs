import { chromium } from 'playwright-core'
import { readFileSync } from 'node:fs'

const FOREST = '#12372A'
const PARCHMENT = '#F5F1E6'
const WORDMARK_FONT = readFileSync('node_modules/@fontsource-variable/plus-jakarta-sans/files/plus-jakarta-sans-latin-wght-normal.woff2').toString('base64')
const WORDMARK_FONT_STYLE = `<style>@font-face{font-family:'Plus Jakarta Sans Variable';font-style:normal;font-weight:200 800;font-display:block;src:url(data:font/woff2;base64,${WORDMARK_FONT}) format('woff2-variations')}</style>`
const SIZES = { mdpi: 48, hdpi: 72, xhdpi: 96, xxhdpi: 144, xxxhdpi: 192 }
const FG_SIZES = { mdpi: 108, hdpi: 162, xhdpi: 216, xxhdpi: 324, xxxhdpi: 432 }

function iconSvg(size, background, rounded, foreground, fontSize = 210) {
  return `<svg xmlns="http://www.w3.org/2000/svg" width="${size}" height="${size}" viewBox="0 0 1254 1254">
    ${background ? `<rect width="1254" height="1254" ${rounded ? 'rx="230"' : ''} fill="${background}"/>` : ''}
    <text x="627" y="700" fill="${foreground}" text-anchor="middle" font-family="Plus Jakarta Sans Variable, Plus Jakarta Sans, Inter, system-ui, sans-serif" font-size="${fontSize}" font-weight="700" letter-spacing="-10">avenize</text>
  </svg>`
}

const browser = await chromium.launch({ headless: true, args: ['--no-sandbox'] })
async function render(svg, output, width, height, transparent = false) {
  const context = await browser.newContext({ viewport: { width, height }, deviceScaleFactor: 1 })
  const page = await context.newPage()
  await page.setContent(`${WORDMARK_FONT_STYLE}${svg}`)
  await page.evaluate(() => document.fonts.load('700 64px "Plus Jakarta Sans Variable"'))
  await page.screenshot({ path: output, omitBackground: transparent })
  await context.close()
  console.log('wrote', output)
}

console.log('Generating lowercase text-only Avenize launcher assets')
console.log('Generating web-installable PWA icons')
for (const size of [72, 96, 128, 144, 152, 192, 384, 512]) {
  await render(iconSvg(size, FOREST, false, PARCHMENT), `public/icons/icon-${size}x${size}.png`, size, size)
}
await render(iconSvg(512, FOREST, false, PARCHMENT, 155), 'public/icons/icon-512x512-maskable.png', 512, 512)
await render(iconSvg(1024, FOREST, false, PARCHMENT), 'public/icon-1024.png', 1024, 1024)

for (const [dpi, size] of Object.entries(SIZES)) {
  const dir = `android/app/src/main/res/mipmap-${dpi}`
  await render(iconSvg(size, FOREST, false, PARCHMENT), `${dir}/ic_launcher.png`, size, size)
  await render(iconSvg(size, FOREST, true, PARCHMENT), `${dir}/ic_launcher_round.png`, size, size)
  await render(iconSvg(FG_SIZES[dpi], null, false, PARCHMENT), `${dir}/ic_launcher_foreground.png`, FG_SIZES[dpi], FG_SIZES[dpi], true)
}

console.log('Generating the iOS App Store icon')
await render(
  iconSvg(1024, FOREST, false, PARCHMENT),
  'ios/App/App/Assets.xcassets/AppIcon.appiconset/AppIcon-512@2x.png',
  1024,
  1024,
)

const splashSizes = {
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
console.log('Generating Avenize wordmark splash screens')
for (const [directory, [width, height]] of Object.entries(splashSizes)) {
  const size = Math.round(Math.min(width, height) * 0.30)
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="${width}" height="${height}" viewBox="0 0 ${width} ${height}">
    <rect width="100%" height="100%" fill="${PARCHMENT}"/>
    <text x="${width / 2}" y="${height / 2 + size * 0.12}" fill="${FOREST}" text-anchor="middle" font-family="Plus Jakarta Sans Variable, Plus Jakarta Sans, Inter, system-ui, sans-serif" font-size="${size * 0.48}" font-weight="700" letter-spacing="-2">avenize</text>
  </svg>`
  await render(svg, `android/app/src/main/res/${directory}/splash.png`, width, height)
}
await browser.close()
console.log('Avenize mobile assets generated.')
