import { execFileSync } from 'node:child_process'
import { describe, expect, it } from 'vitest'

/**
 * Secret scanner precision contract.
 * Test credentials are assembled from fragments so this file does not itself
 * contain a literal that the scanner should correctly flag.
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
  it('does not flag the reviewed Tesseract byte sequence', () => {
    expect(probe(`m.find_secret(${JSON.stringify(TESSERACT_ARTIFACT)})`)).toBe(null)
  })

  it("does not flag AWS's reserved documentation example key", () => {
    expect(probe(`m.find_secret(${JSON.stringify(AWS_EXAMPLE)})`)).toBe(null)
  })

  it('does not flag environment indirection or a hyphenated placeholder', () => {
    const env = 'PAYSTACK_SECRET_KEY=' + 'process.env.PAYSTACK_SECRET_KEY'
    const placeholder = 'SUPABASE_SERVICE_ROLE_KEY=' + 'your-service-role-key'
    expect(probe(`m.find_secret(${JSON.stringify(env)})`)).toBe(null)
    expect(probe(`m.find_secret(${JSON.stringify(placeholder)})`)).toBe(null)
  })

  it('still detects real-shaped AWS, provider and GitHub credentials', () => {
    expect(probe(`m.find_secret(${JSON.stringify(REAL_KEY)})`)).toBe(REAL_KEY)
    const provider = 'PAYSTACK_SECRET_KEY=' + STRIPE
    expect(probe(`m.find_secret(${JSON.stringify(provider)})`)).toBe(STRIPE)
    expect(probe(`m.find_secret(${JSON.stringify(GITHUB_TOKEN)})`)).toBe(GITHUB_TOKEN)
  })

  it('redacts only the embedded WebAssembly payload, not surrounding JavaScript', () => {
    const payload = 'AGFzb' + 'A'.repeat(100_000)
    const source = 'const wasm = "' + payload + '"; const key = "AKIAIOSFODNN7REALKEY";'
    const redacted = probe(`m.redact_embedded_wasm_payloads(${JSON.stringify(source)})`)
    expect(redacted).not.toContain(payload)
    expect(redacted).toContain('AKIAIOSFODNN7REALKEY')
  })
})
