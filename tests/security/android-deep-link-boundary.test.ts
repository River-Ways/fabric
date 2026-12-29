import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'

const manifest = readFileSync(new URL('../../android/app/src/main/AndroidManifest.xml', import.meta.url), 'utf8')
const activity = readFileSync(new URL('../../android/app/src/main/java/com/avenize/app/MainActivity.java', import.meta.url), 'utf8')
const entrypoint = readFileSync(new URL('../../src/main.tsx', import.meta.url), 'utf8')

describe('Android exported entrypoint boundary', () => {
  it('exports only the launcher activity and keeps the file provider private', () => {
    expect((manifest.match(/android:exported="true"/g) ?? [])).toHaveLength(1)
    expect(manifest).toContain('android:name=".MainActivity"')
    expect(manifest).toContain('android:exported="false"')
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
