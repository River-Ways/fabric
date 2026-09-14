#!/usr/bin/env node
import './audit-infrastructure.mjs'
import './audit-workflow-safety.mjs'
import { execFileSync } from 'node:child_process'
import { readFileSync } from 'node:fs'

const files = execFileSync('git', ['ls-files', '--', 'src'], { encoding: 'utf8' })
  .split(/\r?\n/).filter(Boolean)
  .filter(file => /\.(tsx?|jsx?)$/.test(file))

const findings = []
const sensitiveKey = /(password|passwd|secret|token|access[_-]?token|refresh[_-]?token|api[_-]?key|private[_-]?key|otp|mfa|backup[_-]?code|authorization|cookie)/i
const sensitiveValue = /localStorage\.(setItem|getItem)\s*\(\s*['"][^'"]*(?:email|phone|name|address|password|token|secret|key|mfa|otp)[^'"]*['"]/i
const forbiddenLegacyKeys = /avenize_(?:pending_business|oauth_pending|pending_invite)/

for (const file of files) {
  const text = readFileSync(file, 'utf8')
  const lines = text.split(/\r?\n/)
  lines.forEach((line, index) => {
    const lineNo = index + 1
    if (sensitiveKey.test(line) && /localStorage|sessionStorage|indexedDB/i.test(line)) {
      findings.push(`${file}:${lineNo}: sensitive browser-storage key/pattern`)
    }
    if (sensitiveValue.test(line)) {
      findings.push(`${file}:${lineNo}: likely PII persisted in localStorage`)
    }
    if (forbiddenLegacyKeys.test(line) && /setItem|set\(/.test(line)) {
      findings.push(`${file}:${lineNo}: legacy onboarding/invite state must not be written to browser storage`)
    }
  })
}

if (findings.length) {
  console.error('SECURITY: insecure browser-storage findings detected:')
  for (const finding of findings) console.error(`- ${finding}`)
  console.error('\nMove sensitive/transient data to memory or a server-controlled mechanism. Do not persist credentials, invitation tokens or sensitive PII in application browser storage.')
  process.exit(1)
}

console.log('SECURITY: browser-storage audit passed — no obvious sensitive storage patterns or legacy invite-token writes found.')