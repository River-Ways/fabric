#!/usr/bin/env node
import { execFileSync } from 'node:child_process'
import { readFileSync } from 'node:fs'

const files = execFileSync('git', ['ls-files', '--', 'src'], { encoding: 'utf8' })
  .split(/\r?\n/)
  .filter(Boolean)
  .filter((file) => /\.(tsx?|jsx?)$/.test(file))

// Match actual storage-key names, not incidental words elsewhere on a line.
// In particular, "cookie_consent" stores consent preferences, and a local
// variable named "key" is not itself evidence that a credential is persisted.
const sensitiveKey = /(?:^|[_-])(?:password|passwd|secret|access[_-]?token|refresh[_-]?token|auth[_-]?token|api[_-]?key|private[_-]?key|otp|mfa|backup[_-]?code|authorization)(?:$|[_-])/i
const sensitiveValue = /(?:^|[_-])(?:email|phone|name|address|password|passwd|token|secret|otp|mfa)(?:$|[_-])/i
const legacyOnboardingKey = /^avenize_(?:pending_business|oauth_pending|pending_invite)$/
const storageCall = /\b(?:window\.)?(?:localStorage|sessionStorage)\.(?:setItem|getItem|removeItem)\s*\(\s*([^,)]+)/g

function resolveKey(argument, source) {
  const value = argument.trim()
  const literal = value.match(/^(['"])(.*?)\1$/)
  if (literal) return { key: literal[2], dynamic: false }

  const template = value.match(/^\x60([^\x60]*)\x60$/)
  if (template) return { key: template[1], dynamic: template[1].includes('${') }

  if (/^[A-Za-z_$][\w$]*$/.test(value)) {
    const escaped = value.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')
    const declaration = source.match(new RegExp('\\b(?:const|let|var)\\s+' + escaped + '\\s*=\\s*([\\x60][^\\x60]*[\\x60]|[\\x27"][^\\x27"]*[\\x27"])'))
    if (declaration) {
      const resolved = declaration[1]
      const quoted = resolved.match(/^(['"])(.*?)\1$/)
      if (quoted) return { key: quoted[2], dynamic: false }
      const prefix = resolved.match(/^\x60([^\x60]*)\x60$/)
      if (prefix) return { key: prefix[1], dynamic: prefix[1].includes('${') }
    }
  }
  return { key: null, dynamic: true }
}

const findings = []
for (const file of files) {
  const source = readFileSync(file, 'utf8')
  source.split(/\r?\n/).forEach((line, index) => {
    storageCall.lastIndex = 0
    let match
    while ((match = storageCall.exec(line)) !== null) {
      const resolved = resolveKey(match[1], source)
      if (!resolved.key) {
        findings.push(`${file}:${index + 1}: dynamic browser-storage key requires review`)
        continue
      }
      const key = resolved.key
      if (legacyOnboardingKey.test(key)) {
        findings.push(`${file}:${index + 1}: legacy onboarding/invite state must not use browser storage`)
      } else if (sensitiveKey.test(key)) {
        findings.push(`${file}:${index + 1}: sensitive browser-storage key`)
      }
      if (/localStorage\.(?:setItem|getItem)\s*\(/.test(line) && sensitiveValue.test(key)) {
        findings.push(`${file}:${index + 1}: likely PII persisted in localStorage`)
      }
    }
  })
}

if (findings.length) {
  console.error('SECURITY: insecure browser-storage findings detected:')
  for (const finding of findings) console.error(`- ${finding}`)
  process.exit(1)
}
console.log('SECURITY: browser-storage audit passed — no credential-bearing browser keys, PII keys, or legacy invite state found.')
