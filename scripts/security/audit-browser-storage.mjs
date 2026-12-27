#!/usr/bin/env node
import { execFileSync } from 'node:child_process'
import { readFileSync } from 'node:fs'

const files = execFileSync('git', ['ls-files', '--', 'src'], { encoding: 'utf8' })
  .split(/\r?\n/)
  .filter(Boolean)
  .filter((file) => /\.(tsx?|jsx?)$/.test(file))

const findings = []
const sensitiveKey = /(?:password|passwd|secret|token|access[_-]?token|refresh[_-]?token|api[_-]?key|private[_-]?key|otp|mfa|backup[_-]?code|authorization)/i
const sensitiveValue = /(?:email|phone|full[_-]?name|address|password|token|secret|api[_-]?key|mfa|otp)/i
const legacyPersistentKey = /^avenize_(?:pending_business|oauth_pending|pending_invite)$/i
const storageCall = /(?:window\.)?(localStorage|sessionStorage)\.(?:setItem|getItem|removeItem)\s*\(\s*(['"])([^'"]+)\1/g

for (const file of files) {
  const source = readFileSync(file, 'utf8')
  source.split(/\r?\n/).forEach((line, index) => {
    storageCall.lastIndex = 0
    for (const match of line.matchAll(storageCall)) {
      const [, storage, , key] = match
      const lineNo = index + 1
      if (sensitiveKey.test(key)) {
        findings.push(file + ':' + lineNo + ': sensitive storage key "' + key + '" in ' + storage)
      }
      if (storage === 'localStorage' && legacyPersistentKey.test(key)) {
        findings.push(file + ':' + lineNo + ': legacy onboarding/invite state must not use localStorage')
      }
      if (storage === 'localStorage' && sensitiveValue.test(key)) {
        findings.push(file + ':' + lineNo + ': likely PII persisted under localStorage key "' + key + '"')
      }
    }
  })
}

if (findings.length) {
  console.error('SECURITY: insecure browser-storage findings detected:')
  for (const finding of findings) console.error('- ' + finding)
  process.exit(1)
}
console.log('SECURITY: browser-storage audit passed — no obvious sensitive storage keys or legacy persistent onboarding/invite state found.')
