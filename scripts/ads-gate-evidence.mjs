const REQUIRED_EVIDENCE = ["cloudflare_production","signup_funnel","consent_measurement","payment_lifecycle","ci_execution","security_rls","revenue_attribution"]
const MAX_AGE_MS = 7 * 24 * 60 * 60 * 1000
const SHA_PATTERN = /^[a-f0-9]{40}$/i

function validateEntry(entry, expectedSha, now, maxAgeMs) {
  if (!entry || typeof entry !== 'object' || Array.isArray(entry)) return { valid: false, reason: 'entry missing' }
  if (entry.status !== 'PASS') return { valid: false, reason: 'status is not PASS' }
  if (!SHA_PATTERN.test(expectedSha || '') || !SHA_PATTERN.test(entry.commit_sha || '')) return { valid: false, reason: 'commit SHA is missing or malformed' }
  if (entry.commit_sha.toLowerCase() !== expectedSha.toLowerCase()) return { valid: false, reason: 'commit SHA does not match checkout' }
  if (typeof entry.verified_at !== 'string' || !Number.isFinite(Date.parse(entry.verified_at))) return { valid: false, reason: 'verified_at is missing or invalid' }
  const verifiedAt = Date.parse(entry.verified_at)
  if (verifiedAt > now + 5 * 60 * 1000) return { valid: false, reason: 'evidence timestamp is in the future' }
  if (now - verifiedAt > maxAgeMs) return { valid: false, reason: 'evidence is stale' }
  if (typeof entry.verifier !== 'string' || !entry.verifier.trim()) return { valid: false, reason: 'verifier is missing' }
  if (typeof entry.summary !== 'string' || !entry.summary.trim()) return { valid: false, reason: 'summary is missing' }
  const links = [entry.url, entry.artifact_url].filter((value) => typeof value === 'string' && value.trim())
  if (!links.length || links.some((value) => {
    try { return new URL(value).protocol !== 'https:' } catch { return true }
  })) return { valid: false, reason: 'a valid HTTPS evidence URL or artifact URL is required' }
  return { valid: true, reason: 'current evidence matches checkout' }
}

export function validateAdsGateEvidence(manifest, expectedSha, now = Date.now(), maxAgeMs = MAX_AGE_MS) {
  const result = Object.fromEntries(REQUIRED_EVIDENCE.map((key) => [key, { valid: false, reason: 'manifest missing' }]))
  if (!manifest || typeof manifest !== 'object' || Array.isArray(manifest)) return result
  if (manifest.schema_version !== 1) {
    for (const key of REQUIRED_EVIDENCE) result[key] = { valid: false, reason: 'unsupported schema_version' }
    return result
  }
  if (typeof manifest.commit_sha !== 'string' || manifest.commit_sha.toLowerCase() !== String(expectedSha || '').toLowerCase()) {
    for (const key of REQUIRED_EVIDENCE) result[key] = { valid: false, reason: 'manifest commit SHA does not match checkout' }
    return result
  }
  for (const key of REQUIRED_EVIDENCE) result[key] = validateEntry(manifest.evidence?.[key], expectedSha, now, maxAgeMs)
  return result
}

export function workflowHasRunnerLabels(source, required) {
  if (!source) return false
  return source.split(/\r?\n/).some((line) => {
    const match = line.match(/^\s*runs-on:\s*\[([^\]]+)\]/i)
    if (!match) return false
    const labels = match[1].split(',').map((label) => label.trim().replace(/^['"]|['"]$/g, '').toLowerCase())
    return required.every((label) => labels.includes(label.toLowerCase()))
  })
}
