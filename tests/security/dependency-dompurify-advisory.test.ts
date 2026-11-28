import { describe, it, expect } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const read = (p: string) => readFileSync(resolve(p), 'utf8')

/**
 * The vulnerable range is every dompurify release up to and including 3.4.16
 * (GHSA-cg2g-xh64-v4q7 critical, GHSA-mrv2-3pqr-j5jr high, GHSA-c6gr-qvv4-5v3f
 * low). The first patched release is 3.4.17.
 */
const FIRST_PATCHED = '3.4.17'

const parse = (v: string) => v.split('.').map(Number)
const atLeast = (actual: string, floor: string) => {
  const a = parse(actual)
  const b = parse(floor)
  for (let i = 0; i < 3; i += 1) {
    if ((a[i] ?? 0) !== (b[i] ?? 0)) return (a[i] ?? 0) > (b[i] ?? 0)
  }
  return true
}

/** Lowest version the semver range can resolve to, so `^3.4.16` reads as 3.4.16. */
const rangeFloor = (range: string) => {
  const m = range.match(/(\d+)\.(\d+)\.(\d+)/)
  if (!m) throw new Error(`unparseable semver range: ${range}`)
  return `${m[1]}.${m[2]}.${m[3]}`
}

describe('dompurify advisory floor', () => {
  it('the root override cannot resolve to a vulnerable dompurify', () => {
    const pkg = JSON.parse(read('package.json'))
    const override = pkg.overrides?.dompurify
    expect(override, 'package.json must pin dompurify via overrides').toBeTruthy()
    expect(atLeast(rangeFloor(override), FIRST_PATCHED), `override ${override} still admits a vulnerable release`).toBe(true)
  })

  it('the lockfile resolves dompurify to a patched release', () => {
    const lock = JSON.parse(read('package-lock.json'))
    const entry = lock.packages?.['node_modules/dompurify']
    expect(entry, 'dompurify must be present in the locked tree').toBeTruthy()
    expect(atLeast(entry.version, FIRST_PATCHED), `locked dompurify ${entry.version} is vulnerable`).toBe(true)
  })

  it('jspdf, the production consumer, still reaches dompurify through the override', () => {
    const lock = JSON.parse(read('package-lock.json'))
    const jspdf = lock.packages?.['node_modules/jspdf']
    const requirement =
      jspdf?.dependencies?.dompurify ?? jspdf?.optionalDependencies?.dompurify
    expect(requirement, 'jspdf is the only requirer of dompurify').toBeTruthy()
    // jspdf's own range admits the vulnerable release, so the root override is
    // what lifts the resolved version — removing the override reintroduces the CVE.
    expect(atLeast(rangeFloor(requirement), FIRST_PATCHED)).toBe(false)
    const generator = read('src/lib/PDFGenerator.ts')
    expect(generator).toContain("await import('jspdf')")
  })
  it('the Deno lockfile also resolves only the patched dompurify release', () => {
    const denoLock = JSON.parse(read('deno.lock'))
    expect(denoLock.workspace?.packageJson?.overrides?.dompurify).toBe('^3.4.17')
    expect(denoLock.npm?.['dompurify@3.4.17']).toBeTruthy()
    expect(denoLock.npm?.['dompurify@3.4.14']).toBeUndefined()
  })
})
