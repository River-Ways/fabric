import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { describe, expect, it } from 'vitest'

describe('Android task hijacking protection', () => {
  const manifest = readFileSync(resolve(process.cwd(), 'android/app/src/main/AndroidManifest.xml'), 'utf8')
  const gradle = readFileSync(resolve(process.cwd(), 'android/variables.gradle'), 'utf8')

  it('pins the app target SDK above the vulnerable platform range', () => {
    const targetSdk = Number(gradle.match(/targetSdkVersion\s*=\s*(\d+)/)?.[1] ?? 0)
    expect(targetSdk).toBeGreaterThanOrEqual(29)
  })

  it('disables Android auto-backup for locally cached business and session data', () => {
    expect(manifest).toContain('android:allowBackup=\"false\"')
  })

  it('uses an empty task affinity for the deep-link activity', () => {
    const mainActivity = manifest.match(/<activity[\s\S]*?android:name="\.MainActivity"[\s\S]*?>/)?.[0] ?? ''
    expect(mainActivity).toContain('android:launchMode="singleTask"')
    expect(mainActivity).toContain('android:taskAffinity=""')
  })
})
