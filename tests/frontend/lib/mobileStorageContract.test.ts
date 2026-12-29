import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const read = (path: string) => readFileSync(resolve(process.cwd(), path), 'utf8')

describe('mobile data protection contract', () => {
  it('does not allow Android backup of business workspace data', () => {
    const manifest = read('android/app/src/main/AndroidManifest.xml')
    expect(manifest).toMatch(/android:allowBackup="false"/)
    expect(manifest).not.toMatch(/android:allowBackup="true"/)
  })

  it('keeps analytics session identifiers in memory rather than browser storage', () => {
    const tracker = read('src/lib/eventTracker.ts')
    expect(tracker).toContain('generateSessionId')
    expect(tracker).not.toMatch(/sessionStorage|localStorage|AsyncStorage/)
  })

  it('uses a modern Android target SDK in Gradle and an isolated task affinity', () => {
    const variables = read('android/variables.gradle')
    const manifest = read('android/app/src/main/AndroidManifest.xml')
    expect(variables).toMatch(/compileSdkVersion\s*=\s*36/)
    expect(variables).toMatch(/targetSdkVersion\s*=\s*36/)
    // Android's target SDK is configured in Gradle, not as a manifest attribute.
    expect(manifest).not.toMatch(/android:targetSdkVersion=/)
    expect(manifest).toMatch(/android:taskAffinity=""/)
  })
})
