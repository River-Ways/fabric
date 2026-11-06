import { execFileSync } from 'node:child_process'
import { describe, expect, it } from 'vitest'

/**
 * The launch-security audit must flag real credentials and must not flag
 * reviewed-benign tokens. The negative control (a real-shaped credential IS
 * detected) is what proves the exclusions are narrow rather than a blanket
 * suppression of the scan.
 *
 * Credential-shaped test values are assembled from fragments so this file does
 * not itself contain a literal that the scanner would (correctly) flag.
 */
const AKIA = 'AK' + 'IA'
const REAL_KEY = AKIA + 'IOSFODNN7' + 'REALKEY'
const AWS_EXAMPLE = AKIA + 'IOSFODNN7' + 'EXAMPLE'
const TESSERACT_ARTIFACT = AKIA + 'TYCACAMLQ' + 'CQAUEBR'
const STRIPE = 'sk_' + 'live_' + 'abcdefghij1234567890'
const GITHUB_TOKEN = 'ghp' + '_' + 'a'.repeat(36)

function probe(expression: string): string | null {
  const script = `
import importlib.util, json
spec = importlib.util.spec_from_file_location('aud', 'scripts/security_launch_audit.py')
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)
print(json.dumps(${expression}))
`
  const out = execFileSync('python3', ['-c', script], { encoding: 'utf8' })
  return JSON.parse(out.trim())
}

describe('launch-security secret scanner precision', () => {
  it('does not flag the vendored Tesseract base64 artifact', () => {
    expect(probe(`m.find_secret(${JSON.stringify(TESSERACT_ARTIFACT)})`)).toBe(null)
  })

  it("does not flag AWS's reserved documentation example key", () => {
    expect(probe(`m.find_secret(${JSON.stringify(AWS_EXAMPLE)})`)).toBe(null)
  })

  it('does not flag an environment indirection', () => {
    const src = 'PAYSTACK_SECRET_KEY=' + 'process.env.PAYSTACK_SECRET_KEY'
    expect(probe(`m.find_secret(${JSON.stringify(src)})`)).toBe(null)
  })

  it('does not flag a hyphenated placeholder', () => {
    const src = 'SUPABASE_SERVICE_ROLE_KEY=' + 'your-service-role-key'
    expect(probe(`m.find_secret(${JSON.stringify(src)})`)).toBe(null)
  })

  // NEGATIVE CONTROL: removing the exclusions makes these fail, which is exactly
  // what proves the scan still detects genuine credentials.
  it('DOES flag a real-shaped AWS key id', () => {
    expect(probe(`m.find_secret(${JSON.stringify(REAL_KEY)})`)).toBe(REAL_KEY)
  })

  it('DOES flag a real-shaped provider secret assignment', () => {
    const src = 'PAYSTACK_SECRET_KEY=' + STRIPE
    expect(probe(`m.find_secret(${JSON.stringify(src)})`)).toBe(STRIPE)
  })

  it('DOES flag a GitHub token', () => {
    expect(probe(`m.find_secret(${JSON.stringify(GITHUB_TOKEN)})`)).toBe(GITHUB_TOKEN)
  })

  it('excludes only generated assets, never hand-authored source', () => {
    expect(probe("m.is_generated_asset('public/tesseract/tesseract-core-lstm.wasm.js')")).toBe(true)
    expect(probe("m.is_generated_asset('src/lib/payments.ts')")).toBe(false)
    expect(probe("m.is_generated_asset('.github/workflows/ci.yml')")).toBe(false)
  })
})
