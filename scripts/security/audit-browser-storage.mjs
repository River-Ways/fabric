#!/usr/bin/env node
import { execFileSync } from 'node:child_process'
import { readFileSync } from 'node:fs'

const files = execFileSync('git', ['ls-files', '--', 'src'], { encoding: 'utf8' })
  .split(/\r?\n/)
  .filter(Boolean)
  .filter((file) => /\.(tsx?|jsx?)$/.test(file))

const findings = []
const sensitiveKey = /(password|passwd|secret|token|access[_-]?token|refresh[_-]?token|api[_-]?key|private[_-]?key|otp|mfa|backup[_-]?code|authorization|cookie)/i
const sensitiveValue = /localStorage\.(setItem|getItem)\s*\(\s*['"][^'"]*(?:email|phone|name|address|password|token|secret|key|mfa|otp)[^'"]*['"]/i
const legacyStorageAccess = /(?:localStorage|window\.localStorage)\.(?:setItem|getItem|removeItem)\s*\(\s*['"]avenize_(?:pending_business|oauth_pending|pending_invite)['"]/i

for (const file of files) {
  const source = readFileSync(file, 'utf8')
  source.split(/\r?\n/).forEach((line, index) => {
    const lineNo = index + 1
    // Consent preferences contain only category booleans and a timestamp.
    // This exact key is necessary to replay and withdraw Consent Mode; it is not a credential.
    const storageCalls = [...line.matchAll(/(?:window\.)?(?:localStorage|sessionStorage)\.(?:setItem|getItem|removeItem)\s*\(\s*(['"])(.*?)\\1/g)]
    const consentPreference =
      ['src/components/CookieConsent.tsx', 'src/lib/metaPixel.ts'].includes(file) &&
      storageCalls.length === 1 &&
      storageCalls[0][2] === 'cookie_consent'

    if (sensitiveKey.test(line) && /localStorage|sessionStorage|indexedDB/i.test(line) && !consentPreference) {
      findings.push(`${file}:${lineNo}: sensitive browser-storage key/pattern`)
    }
    if (sensitiveValue.test(line)) {
      findings.push(`${file}:${lineNo}: likely PII persisted in localStorage`)
    }
    if (legacyStorageAccess.test(line)) {
      findings.push(`${file}:${lineNo}: legacy onboarding/invite state must not use localStorage`)
    }
  })
}

if (findings.length) {
  console.error('SECURITY: insecure browser-storage findings detected:')
  for (const finding of findings) console.error(`- ${finding}`)
  process.exit(1)
}
console.log('SECURITY: browser-storage audit passed — no obvious sensitive storage patterns or legacy persistent onboarding/invite state found.')
