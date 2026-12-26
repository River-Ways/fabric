import assert from 'node:assert/strict'
import { existsSync, readFileSync, statSync } from 'node:fs'

function pngSize(path) {
  const bytes = readFileSync(path)
  assert.equal(bytes.subarray(0, 8).toString('hex'), '89504e470d0a1a0a', `${path} must be a PNG`)
  return { width: bytes.readUInt32BE(16), height: bytes.readUInt32BE(20) }
}

function jpeg(path) {
  const bytes = readFileSync(path)
  assert.equal(bytes[0], 0xff, `${path} must be JPEG`)
  assert.equal(bytes[1], 0xd8, `${path} must be JPEG`)
}

function image(path, width, height) {
  assert.ok(existsSync(path), `Missing generated asset: ${path}`)
  const actual = pngSize(path)
  assert.deepEqual(actual, { width, height }, `Unexpected dimensions for ${path}`)
  assert.ok(statSync(path).size > 128, `${path} looks empty or truncated`)
}

function readJson(path) {
  return JSON.parse(readFileSync(path, 'utf8'))
}

assert.ok(existsSync('public/brand/avenize-mark-dark.jpg'), 'Approved dark mark is missing')
assert.ok(existsSync('public/brand/avenize-mark-light.jpg'), 'Approved light mark is missing')
jpeg('public/brand/avenize-mark-dark.jpg')
jpeg('public/brand/avenize-mark-light.jpg')

for (const [density, size] of Object.entries({ mdpi: 48, hdpi: 72, xhdpi: 96, xxhdpi: 144, xxxhdpi: 192 })) {
  image(`android/app/src/main/res/mipmap-${density}/ic_launcher.png`, size, size)
  image(`android/app/src/main/res/mipmap-${density}/ic_launcher_round.png`, size, size)
}
for (const [density, size] of Object.entries({ mdpi: 108, hdpi: 162, xhdpi: 216, xxhdpi: 324, xxxhdpi: 432 })) {
  image(`android/app/src/main/res/mipmap-${density}/ic_launcher_foreground.png`, size, size)
}

for (const path of [
  'android/app/src/main/res/drawable/avenize_splash.jpg',
  'android/app/src/main/res/drawable-nodpi/avenize_mark.jpg',
  'android/app/src/main/res/drawable-port-mdpi/avenize_splash.jpg',
  'android/app/src/main/res/drawable-port-hdpi/avenize_splash.jpg',
  'android/app/src/main/res/drawable-port-xhdpi/avenize_splash.jpg',
  'android/app/src/main/res/drawable-port-xxhdpi/avenize_splash.jpg',
  'android/app/src/main/res/drawable-port-xxxhdpi/avenize_splash.jpg',
  'android/app/src/main/res/drawable-land-mdpi/avenize_splash.jpg',
  'android/app/src/main/res/drawable-land-hdpi/avenize_splash.jpg',
  'android/app/src/main/res/drawable-land-xhdpi/avenize_splash.jpg',
  'android/app/src/main/res/drawable-land-xxhdpi/avenize_splash.jpg',
  'android/app/src/main/res/drawable-land-xxxhdpi/avenize_splash.jpg',
  'ios/App/App/Assets.xcassets/Splash.imageset/avenize-splash-1x.jpg',
  'ios/App/App/Assets.xcassets/Splash.imageset/avenize-splash.jpg',
  'ios/App/App/Assets.xcassets/Splash.imageset/avenize-splash-3x.jpg',
]) {
  assert.ok(existsSync(path), `Missing generated asset: ${path}`)
  jpeg(path)
}

image('public/brand/avenize-icon-192.png', 192, 192)
image('public/brand/avenize-icon-512.png', 512, 512)
image('public/brand/avenize-maskable-512.png', 512, 512)
image('public/brand/avenize-apple-touch-icon.png', 180, 180)
image('public/og-image.png', 1200, 630)
image('ios/App/App/Assets.xcassets/AppIcon.appiconset/AppIcon-512@2x.png', 1024, 1024)

const androidManifest = readFileSync('android/app/src/main/AndroidManifest.xml', 'utf8')
assert.ok(androidManifest.includes('@mipmap/ic_launcher'), 'Android manifest must use the generated launcher icon')
assert.ok(androidManifest.includes('@mipmap/ic_launcher_round'), 'Android manifest must use the generated round launcher icon')
assert.ok(androidManifest.includes('@style/AppTheme.NoActionBarLaunch'), 'Android manifest must use the branded launch theme')

for (const path of [
  'android/app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml',
  'android/app/src/main/res/mipmap-anydpi-v26/ic_launcher_round.xml',
]) {
  const xml = readFileSync(path, 'utf8')
  assert.ok(xml.includes('@drawable/avenize_mark'), `${path} must reference the approved Avenize mark`)
  assert.ok(xml.includes('@color/ic_launcher_background'), `${path} must reference the approved forest background`)
}
const androidStyles = readFileSync('android/app/src/main/res/values/styles.xml', 'utf8')
assert.ok(androidStyles.includes('@drawable/avenize_splash'), 'Android launch theme must use the generated Avenize splash')

const manifest = readJson('public/manifest.json')
for (const icon of manifest.icons) {
  const path = `public${icon.src}`
  assert.ok(existsSync(path), `Manifest references missing icon: ${icon.src}`)
  const dimensions = pngSize(path)
  const expected = Number(icon.sizes.split('x')[0])
  assert.deepEqual(dimensions, { width: expected, height: expected }, `Manifest size mismatch: ${icon.src}`)
}

const appIcon = readJson('ios/App/App/Assets.xcassets/AppIcon.appiconset/Contents.json')
for (const entry of appIcon.images) assert.ok(existsSync(`ios/App/App/Assets.xcassets/AppIcon.appiconset/${entry.filename}`), `iOS AppIcon references missing file: ${entry.filename}`)
const iosLaunch = readFileSync('ios/App/App/Base.lproj/LaunchScreen.storyboard', 'utf8')
assert.ok(iosLaunch.includes('image="Splash"'), 'iOS launch storyboard must use the Splash image set')
assert.ok(iosLaunch.includes('<image name="Splash"'), 'iOS launch storyboard must declare the Splash image resource')
const androidColors = readFileSync('android/app/src/main/res/values/colors.xml', 'utf8')
assert.ok(androidColors.includes('#12372A'), 'Android primary color must use forest')
assert.ok(androidColors.includes('#0F7A55'), 'Android accent color must use emerald')

const splash = readJson('ios/App/App/Assets.xcassets/Splash.imageset/Contents.json')
for (const entry of splash.images) {
  const path = `ios/App/App/Assets.xcassets/Splash.imageset/${entry.filename}`
  assert.ok(existsSync(path), `iOS splash catalog references missing file: ${entry.filename}`)
  jpeg(path)
}

const html = readFileSync('index.html', 'utf8')
for (const path of ['/brand/avenize-icon-192.png', '/brand/avenize-apple-touch-icon.png', '/og-image.png']) {
  assert.ok(html.includes(path), `Web document does not reference expected brand asset: ${path}`)
}

console.log('Brand asset validation passed: web, PWA, Android, iOS, and social image assets are present and correctly sized.')

for (const path of [
  'public/fonts/fraunces-latin-wght-normal.woff2',
  'public/fonts/inter-latin-wght-normal.woff2',
  'public/fonts/jetbrains-mono-latin-wght-normal.woff2',
  'public/fonts/licenses/Fraunces-OFL.txt',
  'public/fonts/licenses/Inter-OFL.txt',
  'public/fonts/licenses/JetBrains-Mono-OFL.txt',
]) {
  assert.ok(existsSync(path), `Missing self-hosted typography asset: ${path}`)
  assert.ok(statSync(path).size > 1024, `${path} looks empty or truncated`)
}
