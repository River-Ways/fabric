import { describe, expect, it } from 'vitest'
import fs from 'node:fs'

const read = (p: string) => fs.readFileSync(p, 'utf8')

const MANIFEST = 'android/app/src/main/AndroidManifest.xml'
const VARIABLES = 'android/variables.gradle'

// MobSFscan reads targetSdk only from a <uses-sdk> element. The Capacitor shell
// ships none, so the scanner fell back to a pre-Android-9 default (26) and
// reported StrandHogg task hijacking against a target-36 app, failing the
// Free Security Certification job. These assertions pin the manifest target to
// the Gradle value so the false positive cannot silently return.
describe('Android manifest declares the real target SDK', () => {
  const manifest = read(MANIFEST)
  const gradleTarget = read(VARIABLES).match(/targetSdkVersion\s*=\s*(\d+)/)?.[1]

  it('declares <uses-sdk android:targetSdkVersion> so manifest-only scanners see it', () => {
    expect(manifest).toMatch(/<uses-sdk\b[^>]*android:targetSdkVersion="\d+"/)
  })

  it('matches the targetSdkVersion owned by Gradle', () => {
    expect(gradleTarget).toBeDefined()
    const declared = manifest.match(/android:targetSdkVersion="(\d+)"/)?.[1]
    expect(declared).toBe(gradleTarget)
  })

  it('targets Android 10+ so the StrandHogg checks do not apply', () => {
    const declared = Number(manifest.match(/android:targetSdkVersion="(\d+)"/)?.[1])
    expect(declared).toBeGreaterThanOrEqual(29)
  })
})
