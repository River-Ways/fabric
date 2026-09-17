import { readFile } from 'node:fs/promises'

const checks = []
const warnings = []

async function read(path) {
  try {
    return await readFile(path, 'utf8')
  } catch {
    return null
  }
}

function requireText(label, content, pattern) {
  if (!content || !pattern.test(content)) checks.push(`FAIL: ${label}`)
  else checks.push(`PASS: ${label}`)
}

function forbidText(label, content, pattern) {
  if (content && pattern.test(content)) checks.push(`FAIL: ${label}`)
  else checks.push(`PASS: ${label}`)
}

const capacitor = await read('capacitor.config.ts')
const androidVars = await read('android/variables.gradle')
const androidManifest = await read('android/app/src/main/AndroidManifest.xml')
const iosProject = await read('ios/App/App.xcodeproj/project.pbxproj')
const iosInfo = await read('ios/App/App/Info.plist')
const appRoutes = await read('src/App.tsx')
const profile = await read('src/pages/Profile.tsx')
const packageJson = await read('package.json')

requireText('Capacitor bundle id', capacitor, /appId:\s*['"]com\.avenize\.app['"]/)
requireText('Capacitor web output', capacitor, /webDir:\s*['"]dist['"]/)
requireText('Android compileSdk 36', androidVars, /compileSdkVersion\s*=\s*36/)
requireText('Android targetSdk 36', androidVars, /targetSdkVersion\s*=\s*36/)
requireText('Android internet permission', androidManifest, /android\.permission\.INTERNET/)
requireText('Android camera permission', androidManifest, /android\.permission\.CAMERA/)
requireText('Android microphone permission', androidManifest, /android\.permission\.RECORD_AUDIO/)
requireText('iOS bundle id', iosProject, /PRODUCT_BUNDLE_IDENTIFIER\s*=\s*com\.avenize\.app/)
requireText('iOS deployment target', iosProject, /IPHONEOS_DEPLOYMENT_TARGET\s*=\s*15\.0/)
requireText('iOS camera purpose string', iosInfo, /NSCameraUsageDescription/)
requireText('iOS microphone purpose string', iosInfo, /NSMicrophoneUsageDescription/)
requireText('iOS photo library purpose string', iosInfo, /NSPhotoLibraryUsageDescription/)
requireText('Public privacy route', appRoutes, /path=\"\/privacy\"/)
requireText('Public terms route', appRoutes, /path=\"\/terms\"/)
requireText('In-app account deletion surface', profile, /Delete account|Delete Account|showDeleteConfirm|handleDeleteAccount/)
forbidText('No client-side Supabase admin user deletion', profile, /supabase\.auth\.admin\.deleteUser/)

if (!packageJson || !/\"@capacitor\/ios\"/.test(packageJson) || !/\"@capacitor\/android\"/.test(packageJson)) {
  checks.push('FAIL: Native Capacitor platforms declared in package.json')
} else {
  checks.push('PASS: Native Capacitor platforms declared in package.json')
}

warnings.push('WARN: Verify required-reason API declarations from native dependencies and all bundled SDKs before App Store submission; the repository does not currently include an app-target PrivacyInfo.xcprivacy file.')
warnings.push('WARN: No native StoreKit/Google Play Billing implementation was found by the static repository check. Keep paid in-app plans behind platform-compliant billing before enabling subscriptions inside iOS/Android builds.')
warnings.push('WARN: Apple/Google/Samsung/Huawei/Microsoft store metadata, screenshots, privacy declarations, signing, review notes and account-access credentials must still be completed in their developer consoles.')

const failures = checks.filter((line) => line.startsWith('FAIL:'))
console.log(checks.join('\n'))
console.log(`\nStatic store readiness: ${checks.filter((line) => line.startsWith('PASS:')).length}/${checks.length} checks passing.`)
console.log(warnings.join('\n'))

if (failures.length) process.exit(1)