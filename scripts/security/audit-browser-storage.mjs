#!/usr/bin/env node
import { execFileSync } from 'node:child_process'
import { readFileSync } from 'node:fs'

const files = execFileSync('git', ['ls-files', '--', 'src'], { encoding: 'utf8' })
  .split(/\r?\n/)
  .filter(Boolean)
  .filter((file) => /\.(tsx?|jsx?)$/.test(file))

const findings = []
const sensitiveKey = /(?:^|[_-])(password|passwd|secret|token|access[_-]?token|refresh[_-]?token|api[_-]?key|private[_-]?key|otp|mfa|backup[_-]?code|authorization|cookie)(?:$|[_-])/i
const sensitiveValue = /(?:^|[_-])(email|phone|name|address|password|token|secret|key|mfa|otp)(?:$|[_-])/i
const legacyKeys = new Set([
  'avenize_pending_business',
  'avenize_oauth_pending',
  'avenize_pending_invite',
])
const explicitlySafeKeys = new Set([
  'avenize_cookie_consent',
  'avenize_consent_preferences',
  'cookie_consent',
])

function stripFullLineComment(line) {
  return /^\s*(?:\/\/|\*|\*\/)/.test(line) ? '' : line
}

function inspectFile(file, source) {
  const lines = source.split(/\r?\n/)
  const constants = new Map()

  // Resolve simple string constants so a safe storage key is evaluated by its
  // actual value, not by a variable name such as CONSENT_STORAGE_KEY.
  for (const line of lines) {
    const match = line.match(/\b(?:const|let|var)\s+([A-Za-z_$][\w$]*)\s*=\s*(['"])([^'"]+)\2/)
    if (match) constants.set(match[1], match[3])
  }

  lines.forEach((rawLine, index) => {
    const line = stripFullLineComment(rawLine)
    if (!line.trim()) return

    const storageCall = line.match(/(?:window\.)?(localStorage|sessionStorage)\.(setItem|getItem|removeItem)\s*\(\s*([^,)]+)/i)
    if (!storageCall) return

    const storage = storageCall[1].toLowerCase()
    const operation = storageCall[2].toLowerCase()
    const keyExpression = storageCall[3].trim()
    const literal = keyExpression.match(/^(['"])([^'"]+)\1$/)
    const key = literal?.[2] ?? constants.get(keyExpression)

    if (!key) return
    const lineNo = index + 1

    if (sensitiveKey.test(key) && !explicitlySafeKeys.has(key)) {
      findings.push(`${file}:${lineNo}: sensitive browser-storage key/pattern`)
    }
    if (storage === 'localstorage' && operation === 'setitem' && sensitiveValue.test(key)) {
      findings.push(`${file}:${lineNo}: likely PII persisted in localStorage`)
    }
    if (storage === 'localstorage' && legacyKeys.has(key)) {
      findings.push(`${file}:${lineNo}: legacy onboarding/invite state must not use localStorage`)
    }
  })
}

for (const file of files) inspectFile(file, readFileSync(file, 'utf8'))

if (findings.length) {
  console.error('SECURITY: insecure browser-storage findings detected:')
  for (const finding of findings) console.error(`- ${finding}`)
  process.exit(1)
}

console.log('SECURITY: browser-storage audit passed — no obvious sensitive storage patterns or legacy persistent onboarding/invite state found.')
