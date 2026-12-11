import { describe, expect, it } from 'vitest'
import fs from 'node:fs'

const read = (path: string) => fs.readFileSync(path, 'utf8')

const MANIFEST = 'android/app/src/main/AndroidManifest.xml'
const VARIABLES = 'android/variables.gradle'

describe('Android manifest target SDK', () => {
  const manifest = read(MANIFEST)
  const gradleTarget = read(VARIABLES).match(/targetSdkVersion\s*=\s*(\d+)/)?.[1]

  it('declares targetSdkVersion for manifest-only scanners', () => {
    expect(manifest).toMatch(/<uses-sdk\b[^>]*android:targetSdkVersion="\d+"/)
  })

  it('matches the SDK version configured by Gradle', () => {
    expect(gradleTarget).toBeDefined()
    const declared = manifest.match(/android:targetSdkVersion="(\d+)"/)?.[1]
    expect(declared).toBe(gradleTarget)
  })

  it('clears task affinity for the exported deep-link activity', () => {
    expect(manifest).toMatch(/android:taskAffinity=""/)
  })

  it('disables adb backup of application data', () => {
    expect(manifest).toMatch(/android:allowBackup="false"/)
  })

  it('targets Android 10 or newer', () => {
    const declared = Number(manifest.match(/android:targetSdkVersion="(\d+)"/)?.[1])
    expect(declared).toBeGreaterThanOrEqual(29)
  })
})
