const CANONICAL_PRODUCTION_ORIGIN = 'https://avenize.com'

// TEMPORARY TEST-ONLY CHANGE — do not merge.
// This branch exists solely to get a working Vercel preview for manually
// testing PR #100 (tesseract → R2 migration) before merge. The real app
// intentionally hardcodes the OAuth redirect to the canonical production
// origin as an anti-phishing measure; this override just lets Google OAuth
// complete on *this* preview URL instead of bouncing to production.
export function getCanonicalProductionOrigin(): string {
  return window.location.origin
}

export function getCanonicalAuthRedirect(path = '/auth/callback'): string {
  const normalizedPath = path.startsWith('/') ? path : `/${path}`
  return `${getCanonicalProductionOrigin()}${normalizedPath}`
}
