#!/usr/bin/env node
import { execFileSync } from 'node:child_process'
import { readFileSync } from 'node:fs'

const files = execFileSync('git', ['ls-files', '--', 'src'], { encoding: 'utf8' })
  .split(/\r?\n/)
  .filter(Boolean)
  .filter((file) => /\.(tsx?|jsx?)$/.test(file))

const findings = []
const sensitiveKey = /(password|passwd|secret|token|access[_-]?token|refresh[_-]?token|api[_-]?key|private[_-]?key|otp|mfa|backup[_-]?code|authorization|email|phone|address)/i
const approvedPersistentKeys = new Set(['cookie_consent', 'avenize_pre_signup'])
const legacyPersistentKeys = new Set(['avenize_pending_business', 'avenize_oauth_pending', 'avenize_pending_invite'])
const storageCall = /\b(?:window\.)?(localStorage|sessionStorage|indexedDB)\.(setItem|getItem|removeItem)\s*\(\s*(['"`])([^'"`]+)\2/g

for (const file of files) {
  const source = readFileSync(file, 'utf8')
  source.split(/\r?\n/).forEach((line, index) => {
    storageCall.lastIndex = 0
    for (const match of line.matchAll(storageCall)) {
      const [, storage, , key] = match
      const lineNo = index + 1
      const isPersistent = storage === 'localStorage' || storage === 'indexedDB'
      if (isPersistent && legacyPersistentKeys.has(key)) {
        findings.push(`${file}:${lineNo}: legacy onboarding/invite state must not use persistent browser storage`)
      }
      if (isPersistent && sensitiveKey.test(key) && !approvedPersistentKeys.has(key)) {
        findings.push(`${file}:${lineNo}: sensitive browser-storage key "${key}"`)
      }
    }
  })
}

if (findings.length) {
  console.error('SECURITY: insecure browser-storage findings detected:')
  for (const finding of findings) console.error(`- ${finding}`)
  process.exit(1)
}
console.log('SECURITY: browser-storage audit passed — no sensitive persistent browser-storage keys or legacy onboarding/invite state found.')
