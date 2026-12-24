/**
 * Exact-origin CSP source checks shared by deployment/security gates.
 *
 * Do not use substring or unanchored-regex checks for CSP hosts: an attacker-
 * controlled hostname can contain an allowed hostname as a substring.
 */
export function cspAllowsOrigin(policy, directiveName, expectedOrigin) {
  if (typeof policy !== 'string' || typeof directiveName !== 'string') return false

  const directive = policy
    .split(';')
    .map((part) => part.trim().split(/\s+/))
    .find((parts) => parts[0] === directiveName)

  if (!directive) return false

  return directive.slice(1).some((source) => {
    if (!/^https?:\/\//i.test(source)) return false

    try {
      const parsed = new URL(source)
      return parsed.origin === expectedOrigin &&
        parsed.pathname === '/' &&
        parsed.search === '' &&
        parsed.hash === '' &&
        parsed.username === '' &&
        parsed.password === ''
    } catch {
      return false
    }
  })
}

/**
 * Returns true when a directive contains a source expression whose origin
 * matches the target, including path-scoped URL sources. Unlike substring
 * matching, this rejects attacker-controlled hostnames that merely contain
 * the expected hostname in their path or label.
 */
export function cspContainsOrigin(policy, directiveName, expectedOrigin) {
  if (typeof policy !== 'string' || typeof directiveName !== 'string') return false

  const directive = policy
    .split(';')
    .map((part) => part.trim().split(/\s+/))
    .find((parts) => parts[0] === directiveName)

  if (!directive) return false

  return directive.slice(1).some((source) => {
    if (!/^https?:\/\//i.test(source)) return false
    try {
      return new URL(source).origin === expectedOrigin
    } catch {
      return false
    }
  })
}
