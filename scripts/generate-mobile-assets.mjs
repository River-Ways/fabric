import { chromium } from 'playwright-core'

const BRAND_FOREST = '#12372A'
const PARCHMENT = '#F5F1E6'

const SIZES = { mdpi: 48, hdpi: 72, xhdpi: 96, xxhdpi: 144, xxxhdpi: 192 }
const FG_SIZES = { mdpi: 108, hdpi: 162, xhdpi: 216, xxhdpi: 324, xxxhdpi: 432 }

const browser = await chromium.launch()

async function render(html, out, width, height, transparent = false) {
  const context = await browser.newContext({ viewport: { width, height }, deviceScaleFactor: 1 })
  const page = await context.newPage()
  await page.setContent(html)
  await page.screenshot({ path: out, omitBackground: transparent })
  await context.close()
  console.log('  wrote', out)
}

function wordmarkPage(width, height, { background = PARCHMENT, rounded = false, transparent = false, fontScale = 0.19 } = {}) {
  const fontSize = Math.round(Math.min(width, height) * fontScale)
  const bg = transparent ? '' : `background:${background};`
  const radius = rounded ? 'border-radius:24%;' : ''
  return `<!doctype html><html><head><meta charset="utf-8"><style>
    *{box-sizing:border-box}html,body{margin:0;width:100%;height:100%;overflow:hidden}
    body{display:flex;align-items:center;justify-content:center;${bg}${radius}}
    .wordmark{color:${BRAND_FOREST};font-family:Fraunces,Newsreader,Georgia,serif;font-size:${fontSize}px;
      font-weight:600;letter-spacing:-.065em;line-height:1;white-space:nowrap}
  </style></head><body><div class="wordmark">avenize</div></body></html>`
}

console.log('Generating text-only avenize launcher wordmarks')
for (const [dpi, size] of Object.entries(SIZES)) {
  const dir = `android/app/src/main/res/mipmap-${dpi}`
  await render(wordmarkPage(size, size), `${dir}/ic_launcher.png`, size, size)
  await render(wordmarkPage(size, size, { rounded: true }), `${dir}/ic_launcher_round.png`, size, size, true)
  const fg = FG_SIZES[dpi]
  await render(wordmarkPage(fg, fg, { transparent: true, fontScale: 0.14 }), `${dir}/ic_launcher_foreground.png`, fg, fg, true)
}

console.log('Generating iOS app icon wordmark')
await render(
  wordmarkPage(1024, 1024),
  'ios/App/App/Assets.xcassets/AppIcon.appiconset/AppIcon-512@2x.png',
  1024,
  1024,
)

console.log('Generating iOS parchment splash wordmark variants')
for (const filename of ['splash-2732x2732.png', 'splash-2732x2732-1.png', 'splash-2732x2732-2.png']) {
  await render(
    wordmarkPage(2732, 2732),
    `ios/App/App/Assets.xcassets/Splash.imageset/${filename}`,
    2732,
    2732,
  )
}

console.log('Generating parchment splash screens with the same wordmark')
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
for (const [dir, [width, height]] of Object.entries(SPLASH)) {
  const html = `<!doctype html><html><head><meta charset="utf-8"><style>
    *{box-sizing:border-box}html,body{margin:0;width:100%;height:100%;overflow:hidden}
    body{display:flex;align-items:center;justify-content:center;background:${PARCHMENT}}
    .wordmark{color:${BRAND_FOREST};font-family:Fraunces,Newsreader,Georgia,serif;
      font-size:min(15vw,15vh);font-weight:600;letter-spacing:-.065em}
  </style></head><body><div class="wordmark">avenize</div></body></html>`
  await render(html, `android/app/src/main/res/${dir}/splash.png`, width, height)
}
await browser.close()
console.log('avenize mobile wordmark assets generated')
