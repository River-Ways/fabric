import { readFile } from 'node:fs/promises'

const checks = []
const warnings = []
const read = async (path) => { try { return await readFile(path, 'utf8') } catch { return null } }
const requireText = (label, content, pattern) => checks.push(content && pattern.test(content) ? `PASS: ${label}` : `FAIL: ${label}`)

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
requireText('In-app deletion control', profile, /Delete Account|Request account deletion|requestDeletion/)
if (profile && /supabase\.auth\.admin\.deleteUser/.test(profile)) checks.push('FAIL: Client-side Supabase admin deletion is absent')
else checks.push('PASS: Client-side Supabase admin deletion is absent')
requireText('Native Capacitor iOS dependency', packageJson, /\"@capacitor\/ios\"/)
requireText('Native Capacitor Android dependency', packageJson, /\"@capacitor\/android\"/)

warnings.push('WARN: iOS App Store submission must be built with the currently required Xcode/SDK level and have final signing metadata in App Store Connect.')
warnings.push('WARN: Add and verify iOS PrivacyInfo.xcprivacy and all third-party SDK privacy manifests/required-reason API declarations before submission.')
warnings.push('WARN: Paid iOS/Android plans must use the applicable platform billing rules before enabling purchases in the native apps.')
warnings.push('WARN: Store screenshots, descriptions, age/content ratings, Data Safety/App Privacy, support URLs, reviewer notes and production test credentials are console-side launch items.')

const failures = checks.filter((line) => line.startsWith('FAIL:'))
console.log(checks.join('\n'))
console.log(`\nStatic store readiness: ${checks.length - failures.length}/${checks.length} checks passing.`)
console.log(warnings.join('\n'))
if (failures.length) process.exit(1)
