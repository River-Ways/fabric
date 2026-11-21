import { chromium } from 'playwright-core'
import { readFileSync } from 'node:fs'

// Native app artwork consumes the supplied four-part master mark directly.
// The logo geometry is never reconstructed or altered by this generator.
const BRAND_DARK = '#08070C'
const BRAND_LIME = '#C9FA00'
const SOFT_WHITE = '#F5F5F0'
const mark = readFileSync('public/brand/avenize-master-mark.png').toString('base64')
const markData = `data:image/png;base64,${mark}`

const SIZES = { mdpi: 48, hdpi: 72, xhdpi: 96, xxhdpi: 144, xxxhdpi: 192 }
const FG_SIZES = { mdpi: 108, hdpi: 162, xhdpi: 216, xxhdpi: 324, xxxhdpi: 432 }

const browser = await chromium.launch({ executablePath: '/usr/bin/chromium', args: ['--no-sandbox'] })

async function render(html, out, width, height, transparent = false) {
  const context = await browser.newContext({ viewport: { width, height }, deviceScaleFactor: 1 })
  const page = await context.newPage()
  await page.setContent(html, { waitUntil: 'load' })
  await page.locator('img').evaluate((image) => image.decode())
  await page.screenshot({ path: out, omitBackground: transparent })
  await context.close()
  console.log('  wrote', out)
}

function iconPage(size, background, rounded = false, markScale = 0.68) {
  const radius = rounded ? '22%' : '0'
  return `<!doctype html><html><body style="margin:0;width:${size}px;height:${size}px;display:grid;place-items:center;background:${background};border-radius:${radius};overflow:hidden">
    <img src="${markData}" alt="" style="display:block;width:${Math.round(size * markScale)}px;height:${Math.round(size * markScale)}px;object-fit:contain">
  </body></html>`
}

console.log('Android launcher icons from the supplied master mark')
for (const [density, size] of Object.entries(SIZES)) {
  const dir = `android/app/src/main/res/mipmap-${density}`
  await render(iconPage(size, BRAND_DARK, false, 0.70), `${dir}/ic_launcher.png`, size, size)
  await render(iconPage(size, BRAND_DARK, true, 0.70), `${dir}/ic_launcher_round.png`, size, size)
  await render(iconPage(FG_SIZES[density], 'transparent', false, 0.66), `${dir}/ic_launcher_foreground.png`, FG_SIZES[density], FG_SIZES[density], true)
}

console.log('Native splash screens')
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
for (const [directory, [width, height]] of Object.entries(SPLASH)) {
  const markSize = Math.round(Math.min(width, height) * 0.25)
  const wordSize = Math.max(20, Math.round(Math.min(width, height) * 0.075))
  const subSize = Math.max(10, Math.round(wordSize * 0.34))
  const html = `<!doctype html><html><body style="margin:0;width:${width}px;height:${height}px;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:${Math.round(markSize * .08)}px;background:${BRAND_DARK};color:${SOFT_WHITE};font-family:'Hanken Grotesk',system-ui,sans-serif">
    <img src="${markData}" alt="" style="display:block;width:${markSize}px;height:${markSize}px;object-fit:contain">
    <strong style="font-size:${wordSize}px;line-height:1;font-weight:650;letter-spacing:-.05em">avenize</strong>
    <small style="font-size:${subSize}px;line-height:1.4;letter-spacing:.06em;color:rgba(245,245,240,.78)">Business, in sync.</small>
  </body></html>`
  await render(html, `android/app/src/main/res/${directory}/splash.png`, width, height)
}

console.log('iOS universal app icon')
await render(iconPage(1024, BRAND_DARK, false, 0.70), 'ios/App/App/Assets.xcassets/AppIcon.appiconset/AppIcon-512@2x.png', 1024, 1024)

await browser.close()
console.log('Mobile brand asset generation complete')
