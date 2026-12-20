import { readFile } from 'node:fs/promises'

const checks = []
const warnings = []
const read = async (path) => { try { return await readFile(path, 'utf8') } catch { return null } }
const requireText = (label, content, pattern) => checks.push(content && pattern.test(content) ? `PASS: ${label}` : `FAIL: ${label}`)

const capacitor = await read('capacitor.config.ts')
const androidVars = await read('android/variables.gradle')
const androidManifest = await read('android/app/src/main/AndroidManifest.xml')
const androidBuild = await read('android/app/build.gradle')
const iosProject = await read('ios/App/App.xcodeproj/project.pbxproj')
const iosInfo = await read('ios/App/App/Info.plist')
const privacyManifest = await read('ios/App/App/PrivacyInfo.xcprivacy')
const appRoutes = await read('src/App.tsx')
const profile = await read('src/pages/Profile.tsx')
const packageJson = await read('package.json')
const wrangler = await read('wrangler.jsonc')
const pwaManifest = await read('public/manifest.json')
const pwaWorker = await read('public/sw.js')
const pwaInstall = await read('public/install.html')
const pwaInstallScript = await read('public/install.js')
const downloadPage = await read('public/download/index.html')
const marketingHome = await read('src/pages/LandingCanonical.tsx')
const appBoot = await read('public/boot.js')

requireText('Capacitor bundle id', capacitor, /appId:\s*['"]com\.avenize\.app['"]/)
requireText('Capacitor web output', capacitor, /webDir:\s*['"]dist['"]/)
requireText('Android compileSdk 36', androidVars, /compileSdkVersion\s*=\s*36/)
requireText('Android targetSdk 36', androidVars, /targetSdkVersion\s*=\s*36/)
requireText('Android internet permission', androidManifest, /android\.permission\.INTERNET/)
requireText('Android camera permission', androidManifest, /android\.permission\.CAMERA/)
requireText('Android microphone permission', androidManifest, /android\.permission\.RECORD_AUDIO/)
requireText('Android coarse location permission', androidManifest, /android\.permission\.ACCESS_COARSE_LOCATION/)
requireText('Android fine location permission', androidManifest, /android\.permission\.ACCESS_FINE_LOCATION/)
requireText('Android release version metadata', androidBuild, /versionCode\s+1[0-9]*[\s\S]*versionName\s+"1\.0\.0"/)
requireText('Android release build is non-debuggable', androidBuild, /release\s*\{[\s\S]*debuggable\s+false/)
requireText('Android release shrinking enabled', androidBuild, /release\s*\{[\s\S]*minifyEnabled\s+true[\s\S]*shrinkResources\s+true/)
requireText('iOS bundle id', iosProject, /PRODUCT_BUNDLE_IDENTIFIER\s*=\s*com\.avenize\.app/)
requireText('iOS deployment target', iosProject, /IPHONEOS_DEPLOYMENT_TARGET\s*=\s*15\.0/)
requireText('iOS release assertions disabled', iosProject, /ENABLE_NS_ASSERTIONS\s*=\s*NO/)
requireText('iOS release optimization enabled', iosProject, /SWIFT_OPTIMIZATION_LEVEL\s*=\s*"-O"/)
requireText('iOS camera purpose string', iosInfo, /NSCameraUsageDescription/)
requireText('iOS microphone purpose string', iosInfo, /NSMicrophoneUsageDescription/)
requireText('iOS photo library purpose string', iosInfo, /NSPhotoLibraryUsageDescription/)
requireText('iOS location purpose string', iosInfo, /NSLocationWhenInUseUsageDescription/)
requireText('iOS privacy manifest exists', privacyManifest, /NSPrivacyTracking/)
// A privacy manifest file is not sufficient by itself: it must be part of the
// application target's Resources build phase or it can disappear from the
// signed app bundle. Fail closed when target membership is missing.
requireText(
  'iOS privacy manifest target membership',
  iosProject,
  /A11CE0000FAD202600000001\s*\/\* PrivacyInfo\.xcprivacy in Resources \*\//,
)
requireText('Cloudflare Worker config exists', wrangler, /"name"\s*:\s*"avenize"/)
requireText('Cloudflare SPA asset routing', wrangler, /"not_found_handling"\s*:\s*"single-page-application"/)
requireText('Cloudflare production domains', wrangler, /avenize\.com|app\.avenize\.com/)
requireText('Public privacy route', appRoutes, /path="\/privacy"/)
requireText('Public terms route', appRoutes, /path="\/terms"/)
requireText('In-app deletion control', profile, /Delete Account|Request account deletion|requestDeletion/)
if (profile && /supabase\.auth\.admin\.deleteUser/.test(profile)) checks.push('FAIL: Client-side Supabase admin deletion is present')
else checks.push('PASS: Client-side Supabase admin deletion is absent')
requireText('Native Capacitor iOS dependency', packageJson, /"@capacitor\/ios"/)
requireText('Native Capacitor Android dependency', packageJson, /"@capacitor\/android"/)

requireText('PWA manifest starts in the canonical app origin', pwaManifest, /"start_url"\s*:\s*"https:\/\/app\.avenize\.com\/app"/)
requireText('PWA manifest is scoped to the app origin', pwaManifest, /"scope"\s*:\s*"https:\/\/app\.avenize\.com\//)
requireText('PWA manifest includes standard 192px icon', pwaManifest, /icon-192x192\.png/)
requireText('PWA manifest includes standard 512px icon', pwaManifest, /icon-512x512\.png/)
requireText('Web install surfaces expose an Apple touch icon', pwaInstall, /apple-touch-icon[\s\S]*icon-192x192\.png/)
requireText('Main app shell exposes an Apple touch icon', await read('index.html'), /apple-touch-icon[\s\S]*icon-192x192\.png/)
requireText('App host boot registers manifest and service worker', appBoot, /manifest\.json[\s\S]*serviceWorker\.register\('\/sw\.js'\)/)
requireText('Service worker caches install page and PWA icons', pwaWorker, /'\/install\.html'[\s\S]*'\/icons\/icon-192x192\.png'[\s\S]*'\/icons\/icon-512x512\.png'/)
requireText('PWA install page links manifest and install controller', pwaInstall, /rel="manifest"[\s\S]*install\.js/)
requireText('PWA install controller supports native prompt and platform guidance', pwaInstallScript, /beforeinstallprompt[\s\S]*Safari[\s\S]*Chrome or Edge/)
checks.push(downloadPage?.includes('https://app.avenize.com/install.html') ? 'PASS: Marketing download page links to app-origin install flow' : 'FAIL: Marketing download page links to app-origin install flow')
requireText('Marketing home navigation exposes app download', marketingHome, /href="\/download\/"/)

if (privacyManifest && /<key>NSPrivacyAccessedAPITypes<\/key>\s*<array\/>/.test(privacyManifest)) warnings.push('WARN: PrivacyInfo.xcprivacy has no app-level required-reason API entries; audit the final app and every bundled SDK before App Store submission.')
warnings.push('WARN: iOS App Store submission must use the currently required Xcode/SDK level and final signing metadata.')
warnings.push('WARN: Paid iOS/Android plans must follow the applicable platform billing rules before native purchase flows are enabled.')
warnings.push('WARN: Store screenshots, descriptions, age/content ratings, Data Safety/App Privacy, support URLs, reviewer notes and production test credentials remain console-side launch items.')

const failures = checks.filter((line) => line.startsWith('FAIL:'))
console.log(checks.join('\n'))
console.log(`\nStatic store readiness: ${checks.length - failures.length}/${checks.length} checks passing.`)
if (warnings.length) console.log(warnings.join('\n'))
if (failures.length) process.exit(1)
