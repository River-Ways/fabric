import { readFile } from 'node:fs/promises'

const checks = []
const warn = []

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

const capacitor = await read('capacitor.config.ts')
const androidVars = await read('android/variables.gradle')
const androidManifest = await read('android/app/src/main/AndroidManifest.xml')
const iosProject = await read('ios/App/App.xcodeproj/project.pbxproj')
const iosInfo = await read('ios/App/App/Info.plist')
const privacyManifest = await read('ios/App/App/PrivacyInfo.xcprivacy')

requireText('Capacitor bundle id', capacitor, /appId:\s*['"]com\.avenize\.app['"]/)
requireText('Capacitor web output', capacitor, /webDir:\s*['"]dist['"]/) 
requireText('Android compileSdk 36', androidVars, /compileSdkVersion\s*=\s*36/)
requireText('Android targetSdk 36', androidVars, /targetSdkVersion\s*=\s*36/)
requireText('Android internet permission', androidManifest, /android\.permission\.INTERNET/)
requireText('Android camera permission', androidManifest, /android\.permission\.CAMERA/)
requireText('Android microphone permission', androidManifest, /android\.permission\.RECORD_AUDIO/)
requireText('Android coarse location permission', androidManifest, /android\.permission\.ACCESS_COARSE_LOCATION/)
requireText('Android fine location permission', androidManifest, /android\.permission\.ACCESS_FINE_LOCATION/)
requireText('iOS bundle id', iosProject, /PRODUCT_BUNDLE_IDENTIFIER\s*=\s*com\.avenize\.app/)
requireText('iOS project has deployment target', iosProject, /IPHONEOS_DEPLOYMENT_TARGET\s*=\s*15\.0/)
requireText('iOS camera purpose string', iosInfo, /NSCameraUsageDescription/)
requireText('iOS microphone purpose string', iosInfo, /NSMicrophoneUsageDescription/)
requireText('iOS photo library purpose string', iosInfo, /NSPhotoLibraryUsageDescription/)
requireText('iOS location purpose string', iosInfo, /NSLocationWhenInUseUsageDescription/)

if (!privacyManifest) warn.push('WARN: iOS PrivacyInfo.xcprivacy is not present in the application target; verify required-reason API coverage from Capacitor and all bundled SDKs before App Store submission.')

const failures = checks.filter((line) => line.startsWith('FAIL:'))
console.log(checks.join('\n'))
if (warn.length) console.log(warn.join('\n'))
console.log(`\nStore readiness: ${checks.filter((line) => line.startsWith('PASS:')).length}/${checks.length} static checks passing.`)

if (failures.length) process.exit(1)
