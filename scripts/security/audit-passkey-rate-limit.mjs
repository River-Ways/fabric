import { readFileSync } from 'node:fs'

const webauthn = readFileSync('supabase/functions/webauthn/index.ts', 'utf8')
const limiter = readFileSync('supabase/functions/_shared/passkey-rate-limit.ts', 'utf8')

const checks = [
  ['WebAuthn routes call the shared limiter', (webauthn.match(/consumePasskeyRateLimit\(/g) ?? []).length >= 2],
  ['trusted Cloudflare client IP is required', limiter.includes("headers.get('cf-connecting-ip')")],
  ['untrusted forwarded-for headers are not used', !limiter.includes('x-forwarded-for')],
  ['IP identifiers are SHA-256 hashed', limiter.includes("crypto.subtle.digest('SHA-256'")],
  ['the server-side atomic limiter RPC is used', limiter.includes("client.rpc('consume_auth_rate_limit'")],
  ['missing IP fails closed with 503', /if \(!ip[\s\S]*?status: 503/.test(limiter)],
  ['limiter errors and malformed responses fail closed', /if \(error\)[\s\S]*?status: 503/.test(limiter) && /catch[\s\S]*?status: 503/.test(limiter)],
  ['challenge and login actions have distinct rate-limit buckets', limiter.includes("'passkey_challenge'") && limiter.includes("'passkey_login'")],
]

let failed = 0
for (const [label, passed] of checks) {
  console.log(`${passed ? 'PASS' : 'FAIL'} ${label}`)
  if (!passed) failed += 1
}

if (failed) {
  console.error(`Passkey rate-limit audit failed: ${failed} check(s)`)
  process.exit(1)
}

console.log('PASS trusted-IP, hashed, server-side, fail-closed WebAuthn throttling')
