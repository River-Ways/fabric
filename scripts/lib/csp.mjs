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
