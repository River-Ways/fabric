import { execFileSync } from 'node:child_process'
import { describe, expect, it } from 'vitest'

describe('production payment proof tooling', () => {
  it.skipIf(process.platform === 'win32')('keeps the production E2E shell script syntactically valid', () => {
    expect(() => execFileSync('bash', ['-n', 'scripts/e2e-production.sh'])).not.toThrow()
  })

  it('keeps the payment proof JavaScript syntactically valid', () => {
    expect(() => execFileSync(process.execPath, ['--check', 'scripts/payment-production-proof.mjs'])).not.toThrow()
  })
})
