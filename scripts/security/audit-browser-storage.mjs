#!/usr/bin/env node
import { execFileSync } from 'node:child_process'
import { readFileSync } from 'node:fs'

const files = execFileSync('git', ['ls-files', '--', 'src'], { encoding: 'utf8' })
  .split(/\r?\n/)
  .filter(Boolean)
  .filter((file) => /\.(tsx?|jsx?)$/.test(file))

const findings = []
const sensitiveKey = /(password|passwd|secret|token|access[_-]?token|refresh[_-]?token|api[_-]?key|private[_-]?key|otp|mfa|backup[_-]?code|authorization|cookie(?!_consent))/i
const sensitiveValue = /localStorage\.(setItem|getItem)\s*\(\s*['"][^'"]*(?:email|phone|name|address|password|token|secret|key|mfa|otp)[^'"]*['"]/i
// Reads/writes of obsolete invite/OAuth credentials are forbidden. removeItem is intentionally excluded because attribution bootstrap deletes legacy values.
const legacyStorageAccess = /(?:localStorage|window\.localStorage)\.(?:setItem|getItem)\s*\(\s*['"]avenize_(?:pending_business|oauth_pending|pending_invite)['"]/i
// This key is a random, pseudonymous analytics correlation ID, not an auth
// session token or credential. It is tab-scoped and is never accepted for auth.
const approvedPseudonymousKeys = new Set(['avenize_session_id'])
const storageCall = /(?:window\.)?(?:localStorage|sessionStorage)\.(?:setItem|getItem|removeItem)\s*\(\s*(['"])([^'"]+)\1/gi

for (const file of files) {
  const source = readFileSync(file, 'utf8')
  source.split(/\r?\n/).forEach((line, index) => {
    const lineNo = index + 1
    for (const match of line.matchAll(storageCall)) {
      const key = match[2]
      if (sensitiveKey.test(key) && !approvedPseudonymousKeys.has(key)) {
        findings.push(`${file}:${lineNo}: sensitive browser-storage key '${key}'`)
      }
    }
    if (sensitiveValue.test(line)) findings.push(`${file}:${lineNo}: likely PII persisted in localStorage`)
    if (legacyStorageAccess.test(line)) findings.push(`${file}:${lineNo}: legacy onboarding/invite state must not use localStorage`)
  })
}

if (findings.length) {
  console.error('SECURITY: insecure browser-storage findings detected:')
  for (const finding of findings) console.error(`- ${finding}`)
  process.exit(1)
}
console.log('SECURITY: browser-storage audit passed — no sensitive credentials or legacy persistent invite/OAuth state found.')
