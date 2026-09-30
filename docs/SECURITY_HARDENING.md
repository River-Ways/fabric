# Avenize Security Hardening Contract

## HTTPS
Production delivery is HTTPS-only. HSTS is emitted by both the Cloudflare Worker and Vercel configuration and includes subdomains.

## Secure cookies
Avenize is a Vite SPA using Supabase Auth. Application code does not write document.cookie. Supabase owns the browser auth session. This must not be represented as an HttpOnly cookie claim.
If a server/edge session cookie is introduced, it MUST use HttpOnly; Secure; SameSite=Lax (or Strict where the flow permits), Path=/ and an explicit expiration/max-age.

## Session management
Supabase Auth uses PKCE, persisted sessions and automatic token refresh. The separate analytics session identifier uses crypto.randomUUID(). Sign-out clears local auth state and sensitive client caches before invoking Supabase sign-out.

## App secrets
VITE_* is browser-visible configuration. Provider secrets, service-role keys, webhook secrets, private API keys and passwords remain server/Edge-only. The security-hardening gate rejects secret-shaped VITE_* variables.

## Error handling
React rendering errors are contained by ErrorBoundary, assigned a correlation ID, sent through the existing QC/Sentry path and presented with recovery. Runtime chunk failures have a one-time cache/service-worker recovery path.

## Dependency security
The repository has lockfile/dependency-integrity validation and the control plane runs npm audit --omit=dev --audit-level=high. The locked graph must remain synchronized with package.json.

## Material and interaction system
Metal, liquid-glass and obsidian are reusable, restrained primitives. Loading remains structural. Direct-manipulation interaction patterns are used for interactive states, while security states expose status and recovery actions.
