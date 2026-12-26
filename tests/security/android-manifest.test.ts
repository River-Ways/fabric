import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { describe, expect, it } from 'vitest'

const manifest = readFileSync(resolve(process.cwd(), 'android/app/src/main/AndroidManifest.xml'), 'utf8')
const activity = manifest.match(/<activity\b[\s\S]*?<\/activity>/)?.[0] ?? ''

describe('Android exported entry point', () => {
  it('exports only the required launcher and exact app callback routes', () => {
    expect(activity).toContain('android:name=".MainActivity"')
    expect(activity).toContain('android:exported="true"')
    expect(activity).toContain('android:taskAffinity=""')
    expect(activity).toContain('android.intent.action.MAIN')
    expect(activity).toContain('android.intent.category.LAUNCHER')
    expect(activity).toContain('android:scheme="com.avenize.app" android:host="auth" android:pathPrefix="/callback"')
    expect(activity).toContain('android:scheme="com.avenize.app" android:host="checkout" android:pathPrefix="/return"')
    expect(manifest).toContain('android:allowBackup="false"')
    expect(manifest).toContain('android:exported="false"')
    expect(manifest).not.toMatch(/<(?:service|receiver)\b[^>]*android:exported="true"/)
  })
})
