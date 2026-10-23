import { chromium } from 'playwright-core'
import { readFileSync, mkdirSync, existsSync, copyFileSync } from 'node:fs'
import { dirname } from 'node:path'

// Regenerate all first-party app raster assets from the *selected* four-panel
// lime symbol. NEVER source from tenant-provided business branding.
const OBSIDIAN = '#0B0F0D'
const LIME = '#D9F319'
const MIST = '#F5F5F0'
const markSVG = readFileSync('public/brand/avenize-mark.svg', 'utf8')
if (!markSVG.includes('avenize-lime') || !markSVG.includes('#D9F319')) {
  throw new Error('Cannot generate branding assets from an unexpected logo source')
}

const candidates = [
  process.env.CHROMIUM_PATH,
  '/usr/bin/chromium',
  '/usr/bin/google-chrome',
  'C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe',
  'C:\\Program Files (x86)\\Microsoft\\Edge\\Application\\msedge.exe',
].filter(Boolean)
const executablePath = candidates.find(p => existsSync(p))
if (!executablePath) throw new Error('Set CHROMIUM_PATH to an installed Chromium/Chrome/Edge executable')

const browser = await chromium.launch({ executablePath, args: ['--no-sandbox'] })
async function render(out, width, height, body, transparent = false) {
  mkdirSync(dirname(out), { recursive: true })
  const ctx = await browser.newContext({ viewport: { width, height }, deviceScaleFactor: 1 })
  try {
    const page = await ctx.newPage()
    await page.setContent(`<!doctype html><html><head><meta charset="utf-8"><style>
      *{box-sizing:border-box}html,body{margin:0;width:100%;height:100%;overflow:hidden}
      body{font-family:"Hanken Grotesk Variable",ui-sans-serif,system-ui,-apple-system,"Segoe UI",sans-serif}
      .mark{display:block;flex:none}.mark svg{display:block;width:100%;height:100%}
    </style></head><body>${body}</body></html>`)
    await page.screenshot({ path: out, omitBackground: transparent })
    console.log('wrote', out)
  } finally {
    await ctx.close()
  }
}
function centeredMark(iconPixels, width, height, background = OBSIDIAN, radius = 0) {
  const style = [
    `width:${width}px;height:${height}px;display:flex;align-items:center;justify-content:center`,
    background ? `background:${background}` : '',
    radius ? `border-radius:${radius}px` : '',
  ].filter(Boolean).join(';')
  return `<div style="${style}"><span class="mark" style="width:${iconPixels}px;height:${iconPixels}px">${markSVG}</span></div>`
}

// Web app, PWA, and Apple install icon
for (const [name, size] of [['public/apple-touch-icon.png', 180], ['public/icons/icon-192.png', 192], ['public/icons/icon-512.png', 512]]) {
  await render(name, size, size, centeredMark(Math.round(size * 0.74), size, size))
}

// Android launcher raster assets: adaptive foreground must fit into safe zone.
const DPI = { mdpi: 48, hdpi: 72, xhdpi: 96, xxhdpi: 144, xxxhdpi: 192 }
const FG = { mdpi: 108, hdpi: 162, xhdpi: 216, xxhdpi: 324, xxxhdpi: 432 }
for (const [dpi, size] of Object.entries(DPI)) {
  const dir = `android/app/src/main/res/mipmap-${dpi}`
  await render(`${dir}/ic_launcher.png`, size, size, centeredMark(Math.round(size * .74), size, size))
  await render(`${dir}/ic_launcher_round.png`, size, size, centeredMark(Math.round(size * .74), size, size, OBSIDIAN, size / 2))
  const fgSize = FG[dpi]
  await render(`${dir}/ic_launcher_foreground.png`, fgSize, fgSize,
    centeredMark(Math.round(fgSize * .52), fgSize, fgSize, null), true)
}

// Splash art preserves the selected Obsidian + neon identity in all orientations.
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
for (const [dir, [w,h]] of Object.entries(SPLASH)) {
  const icon = Math.round(Math.min(w,h)*.29)
  await render(`android/app/src/main/res/${dir}/splash.png`, w,h,
    centeredMark(icon,w,h))
}

// Capacitor iOS: same rounded lime-on-Obsidian mark at App Store size.
// Splash references three density filenames; make all 2732px files identical
// so the storyboard never falls back to the superseded blue brand artwork.
await render('ios/App/App/Assets.xcassets/AppIcon.appiconset/AppIcon-512@2x.png',
  1024, 1024, centeredMark(Math.round(1024 * .76), 1024, 1024))
const iosSplashDir = 'ios/App/App/Assets.xcassets/Splash.imageset/'
await render(iosSplashDir + 'splash-2732x2732.png',
  2732, 2732, centeredMark(Math.round(2732 * .24), 2732, 2732))
copyFileSync(iosSplashDir + 'splash-2732x2732.png', iosSplashDir + 'splash-2732x2732-1.png')
copyFileSync(iosSplashDir + 'splash-2732x2732.png', iosSplashDir + 'splash-2732x2732-2.png')

// Distinctive social card; no tracking assets or external network resources.
const ogBody = `<div style="width:1200px;height:630px;background:${OBSIDIAN};padding:58px">
 <div style="width:1084px;height:514px;border:2px solid #233025;border-radius:38px;display:flex;align-items:center;position:relative">
 <div style="position:absolute;left:-1px;top:0;bottom:0;width:11px;background:${LIME};border-radius:6px"></div>
 <span class="mark" style="width:250px;height:250px;margin-left:72px">${markSVG}</span>
 <div style="margin-left:42px"><div style="font-size:96px;font-weight:750;letter-spacing:-3px;color:${MIST};line-height:1.15">Avenize</div>
 <div style="font-size:28px;letter-spacing:1px;color:#AEB5AC;margin-top:10px">THE BUSINESS OPERATING SYSTEM</div></div>
 </div></div>`
await render('public/og-image.png', 1200, 630, ogBody)
await browser.close()
console.log('Avenize neon-lime identity assets generated')
