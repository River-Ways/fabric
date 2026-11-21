#!/usr/bin/env node
import { execFileSync } from 'node:child_process'
import { readFileSync } from 'node:fs'

const files = execFileSync('git', ['ls-files', '--', 'src'], { encoding: 'utf8' })
  .split(/\r?\n/).filter(Boolean).filter(file => /\.(tsx?|jsx?)$/.test(file))
const failures = []
const legacyPatterns = [
  { pattern: /\.from\(\s*['"]user_mfa['"]\s*\)/, label: 'client access to retired user_mfa table' },
  { pattern: /getUserMfa|mfaRequired|verifyTotpCode|setMfaVerified|isMfaVerified/, label: 'browser-only MFA trust helper' },
  { pattern: /avenize_mfa_verified_/, label: 'client-controlled MFA verification marker' },
  { pattern: /from\s+['"]otpauth['"]/, label: 'client-side TOTP secret verification' },
]

for (const file of files) {
  const source = readFileSync(file, 'utf8')
  for (const item of legacyPatterns) {
    if (item.pattern.test(source)) failures.push(`${file}: ${item.label}`)
  }
}

const app = readFileSync('src/App.tsx', 'utf8')
const login = readFileSync('src/pages/Login.tsx', 'utf8')
const callback = readFileSync('src/pages/AuthCallback.tsx', 'utf8')
const settings = readFileSync('src/pages/SecuritySettings.tsx', 'utf8')
const native = readFileSync('src/components/NativeMfa.tsx', 'utf8')

if (!app.includes('getAuthenticatorAssuranceLevel') || !app.includes('needsMfaStepUp') || !app.includes('MfaChallengeForm')) failures.push('App route boundary does not enforce native Supabase MFA assurance')
if (!login.includes('getAuthenticatorAssuranceLevel') || !login.includes('MfaChallengeForm')) failures.push('password login does not challenge native Supabase MFA')
if (!callback.includes('getAuthenticatorAssuranceLevel') || !callback.includes('needsMfaStepUp')) failures.push('OAuth/auth callback does not check native MFA assurance')
if (!settings.includes('NativeMfaSettings')) failures.push('Security settings do not expose native MFA enrollment')
for (const method of ['mfa.enroll', 'mfa.challenge', 'mfa.verify', 'mfa.unenroll']) {
  if (!native.includes(method)) failures.push(`native MFA UI is missing ${method}`)
}

if (failures.length) {
  console.error('SECURITY: native MFA migration audit failed:')
  failures.forEach(failure => console.error('- ' + failure))
  process.exit(1)
}
console.log('SECURITY: native MFA migration audit passed — no browser-only MFA trust path remains.')
