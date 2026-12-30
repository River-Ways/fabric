import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { describe, expect, it } from 'vitest'

const manifest = readFileSync(resolve(process.cwd(), 'android/app/src/main/AndroidManifest.xml'), 'utf8')
const activity = readFileSync(resolve(process.cwd(), 'android/app/src/main/java/com/avenize/app/MainActivity.java'), 'utf8')
const entrypoint = readFileSync(resolve(process.cwd(), 'src/main.tsx'), 'utf8')

describe('Android exported entrypoint boundary', () => {
  it('exports only the launcher activity and keeps the file provider private', () => {
    expect((manifest.match(/android:exported="true"/g) ?? [])).toHaveLength(1)
    expect(manifest).toContain('android:name=".MainActivity"')
    expect(manifest).toContain('android:exported="false"')
    expect(manifest).toMatch(/<!-- nosemgrep: java\.android\.security\.exported_activity\.exported_activity:[^>]*--><activity[\s\S]{0,600}android:exported="true"/)
    expect(manifest).toContain('android.intent.action.MAIN')
    expect(manifest).toContain('android.intent.category.LAUNCHER')
  })

  it('limits external deep links to the application auth and checkout callback paths', () => {
    expect(manifest).toContain('android:scheme="com.avenize.app" android:host="auth" android:pathPrefix="/callback"')
    expect(manifest).toContain('android:scheme="com.avenize.app" android:host="checkout" android:pathPrefix="/return"')
    expect(activity).toMatch(/extends BridgeActivity\s*\{\s*\}/)
    expect(entrypoint).toContain('nativeCheckoutReturnPath(url)')
    expect(entrypoint).toContain("parsed.host !== 'auth' || parsed.pathname !== '/callback'")
  })
})
