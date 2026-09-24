// Native configuration contract.
//
// These are supplementary static assertions, not device certification. Their
// job is to catch drift between the web client and the native projects — the
// class of bug where main.tsx routes a deep link that no intent-filter matches,
// or a permission is added to the manifest without a corresponding reason in
// Info.plist. Read alongside docs/mobile/MOBILE_PRODUCTION_CONTRACT.md.

import { describe, it, expect } from 'vitest'
import { readFileSync, existsSync } from 'node:fs'
import { join } from 'node:path'
import {
  NATIVE_CHECKOUT_HOST,
  NATIVE_CHECKOUT_PATH,
  NATIVE_CHECKOUT_SCHEME,
  NATIVE_RETURN_FLAG,
} from '../../../src/lib/nativeCheckoutReturn'

const ROOT = join(__dirname, '..', '..', '..')

function read(rel: string): string {
  return readFileSync(join(ROOT, rel), 'utf8')
}

describe('native configuration contract', () => {
  describe('capacitor config', () => {
    const config = read('capacitor.config.ts')

    it('declares the production application id', () => {
      expect(config).toContain("appId: 'com.avenize.app'")
    })

    it('packages the production web build directory', () => {
      expect(config).toContain("webDir: 'dist'")
    })

    it('serves the WebView over https on both platforms', () => {
      expect(config).toContain("androidScheme: 'https'")
      expect(config).toContain("iosScheme: 'https'")
    })

    it('does not point the WebView at a development server', () => {
      // A `server.url` entry would make the shipped app load a remote origin.
      expect(config).not.toMatch(/server:\s*\{[^}]*url:\s*['"]/)
      expect(config).not.toContain('localhost')
    })
  })

  describe('Android deep links match the client', () => {
    const manifest = read('android/app/src/main/AndroidManifest.xml')

    it('declares the checkout intent-filter the client routes to', () => {
      expect(manifest).toContain(`android:scheme="${NATIVE_CHECKOUT_SCHEME}"`)
      expect(manifest).toContain(`android:host="${NATIVE_CHECKOUT_HOST}"`)
      expect(manifest).toContain(`android:pathPrefix="${NATIVE_CHECKOUT_PATH}"`)
    })

    it('keeps the auth callback filter', () => {
      expect(manifest).toContain('android:host="auth"')
      expect(manifest).toContain('android:pathPrefix="/callback"')
    })

    it('marks every custom-scheme filter BROWSABLE so a browser redirect can reach it', () => {
      const filters = manifest.split('<intent-filter>').slice(1)
      const customScheme = filters.filter((f) => f.includes(`android:scheme="${NATIVE_CHECKOUT_SCHEME}"`))
      expect(customScheme.length).toBeGreaterThanOrEqual(2)
      for (const filter of customScheme) {
        expect(filter).toContain('android.intent.category.BROWSABLE')
        expect(filter).toContain('android.intent.category.DEFAULT')
      }
    })

    it('is not marked debuggable in the release source', () => {
      expect(manifest).not.toMatch(/android:debuggable="true"/)
    })
  })

  describe('iOS configuration', () => {
    const plist = read('ios/App/App/Info.plist')

    it('has exactly one capture surface', () => {
      // Capture is a meeting capability. A second standalone capture surface was
      // removed because it was unreachable and duplicated MeetingCapture/Receipts.
      // This guards against it silently coming back as a competing surface.
      expect(existsSync(join(ROOT, 'src/components/capture'))).toBe(false)
      const appSource = read('src/App.tsx')
      expect(appSource).not.toContain('components/capture')
    })

    it('keeps the version consistent across web, Android and iOS', () => {
      // An artifact that reports a different version per platform cannot be
      // traced back to a source commit during certification.
      const pkgVersion = JSON.parse(read('package.json')).version
      const androidName = /versionName\s+"([^"]+)"/.exec(read('android/app/build.gradle'))?.[1]
      const iosMarketing = /MARKETING_VERSION = ([^;]+);/.exec(
        read('ios/App/App.xcodeproj/project.pbxproj'),
      )?.[1].trim()

      expect(androidName).toBeDefined()
      expect(iosMarketing).toBeDefined()
      expect(androidName).toBe(pkgVersion)
      expect(iosMarketing).toBe(pkgVersion)
    })

    it('keeps build numbers numeric and in step', () => {
      const androidCode = Number(
        /versionCode\s+(\d+)/.exec(read('android/app/build.gradle'))?.[1],
      )
      const iosBuild = Number(
        /CURRENT_PROJECT_VERSION = (\d+);/.exec(
          read('ios/App/App.xcodeproj/project.pbxproj'),
        )?.[1],
      )
      // Both stores reject a non-numeric or decreasing build number.
      expect(Number.isInteger(androidCode)).toBe(true)
      expect(Number.isInteger(iosBuild)).toBe(true)
      expect(androidCode).toBe(iosBuild)
    })

    it('builds the xcodeproj that Capacitor 8 actually generates', () => {
      // Capacitor 8 uses Swift Package Manager; `cap sync ios` writes
      // CapApp-SPM/Package.swift and never an App.xcworkspace (no Podfile).
      // A -workspace flag here targets a path that cannot exist.
      const workflow = read('.github/workflows/mobile-native-build.yml')
      // Only inspect executable lines — the rationale comment above quotes the
      // forbidden flag, and a comment cannot fail a build.
      const commands = workflow
        .split('\n')
        .filter((line) => !line.trim().startsWith('#'))
        .join('\n')
      expect(commands).toContain('-project ios/App/App.xcodeproj')
      expect(commands).not.toContain('-workspace')
      expect(existsSync(join(ROOT, 'ios/App/App.xcodeproj'))).toBe(true)
      expect(existsSync(join(ROOT, 'ios/App/App.xcworkspace'))).toBe(false)
    })

    it('registers the custom scheme used by the deep links', () => {
      expect(plist).toContain(`<string>${NATIVE_CHECKOUT_SCHEME}</string>`)
    })

    it('does not advertise Universal Links it has not configured', () => {
      // Guard against claiming universal-link support: the scheme is the only
      // documented mechanism, and associated-domains needs an entitlement.
      expect(plist).not.toContain('com.apple.developer.associated-domains')
    })

    it('provides a purpose string for every permission string it declares', () => {
      const usageKeys = plist.match(/<key>NS\w+UsageDescription<\/key>/g) ?? []
      expect(usageKeys.length).toBeGreaterThanOrEqual(4)
      for (const key of usageKeys) {
        const name = key.replace(/<\/?key>/g, '')
        const after = plist.split(key)[1] ?? ''
        const value = (after.match(/<string>([^<]*)<\/string>/) ?? [])[1] ?? ''
        expect(value.trim().length, `${name} must carry a purpose string`).toBeGreaterThan(10)
      }
    })
  })

  describe('Android release build hardening', () => {
    const gradle = read('android/app/build.gradle')

    it('ships release non-debuggable', () => {
      expect(gradle).toContain('debuggable false')
    })

    it('keeps minification and resource shrinking on', () => {
      expect(gradle).toContain('minifyEnabled true')
      expect(gradle).toContain('shrinkResources true')
    })

    it('declares no signing material in version control', () => {
      // Signing must arrive from an owner-held keystore, never the repo.
      expect(gradle).not.toMatch(/storeFile\s/)
      expect(gradle).not.toMatch(/storePassword\s/)
      expect(gradle).not.toMatch(/keyPassword\s/)
    })

    it('does not commit a keystore', () => {
      expect(existsSync(join(ROOT, 'android/app/release.keystore'))).toBe(false)
      expect(existsSync(join(ROOT, 'android/app/avenize-release.jks'))).toBe(false)
    })
  })

  describe('payment return flag is a single source of truth', () => {
    it('the client sends only a boolean, never a URL it composed', () => {
      const payments = read('src/lib/payments.ts')
      expect(payments).toContain('nativeApp: Capacitor.isNativePlatform()')
      // The client must not build the callback URL — the server owns it.
      expect(payments).not.toContain('callback_url')
    })

    it('the server appends the flag the client detects', () => {
      const fn = read('supabase/functions/subscription-management/index.ts')
      expect(fn).toContain(`nativeApp?'&${NATIVE_RETURN_FLAG}=1':''`)
    })

    it('the server derives the flag from the request body, not a URL param', () => {
      const fn = read('supabase/functions/subscription-management/index.ts')
      expect(fn).toContain('const nativeApp=body.nativeApp===true')
    })
  })

  describe('no development endpoint is reachable as a backend', () => {
    it('the released client has no staging or preview host wired in', () => {
      const payments = read('src/lib/payments.ts')
      const supabase = read('src/lib/supabase.ts')
      for (const source of [payments, supabase]) {
        expect(source).not.toMatch(/https?:\/\/(localhost|127\.0\.0\.1)/)
        expect(source).not.toMatch(/\.vercel\.app/)
        expect(source).not.toMatch(/staging\./)
      }
    })
  })

  describe('the native shell is not classified as the marketing surface', () => {
    it('checks isNativePlatform before the localhost host branch', () => {
      // Capacitor serves the native app from https://localhost, so a hostname
      // check alone labels the shipped app as the public marketing surface.
      // The native test must come first, or the app-only visual system never
      // applies on device.
      const main = read('src/main.tsx')
      const nativeCheck = main.indexOf("Capacitor.isNativePlatform() || host === 'app.avenize.com'")
      const localhostBranch = main.indexOf("host === 'localhost'")
      expect(nativeCheck).toBeGreaterThan(-1)
      expect(localhostBranch).toBeGreaterThan(-1)
      expect(nativeCheck).toBeLessThan(localhostBranch)
    })
  })
})
