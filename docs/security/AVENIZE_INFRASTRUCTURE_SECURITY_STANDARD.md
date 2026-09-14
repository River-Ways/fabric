# Avenize Infrastructure & Perimeter Security Standard

**Status:** Mandatory for production
**Scope:** DNS, domains, origin routing, browser perimeter, deployment artifacts, information disclosure, and reconnaissance resistance.

## 1. Public infrastructure is intentional

A public DNS record or Vercel edge address is not a secret. Security must not depend on hiding a public IP. The requirement is that knowing a public address cannot bypass authentication, authorization, RLS, rate limits, WAF/edge controls, or application security.

## 2. DNS inventory

Every production hostname must have an owner, purpose, target, and lifecycle state. A/AAAA/CNAME/MX/TXT/NS records are reviewed before launch. CNAME targets must remain owned and resolvable. Abandoned third-party records are removed rather than left dangling.

The reviewed application hostname inventory is:

| Hostname | Purpose | Lifecycle | Security boundary |
|---|---|---|---|
| `avenize.com` | Canonical public site | Active | Public edge only |
| `app.avenize.com` | Application entry point | Active | Public edge only |
| `avenize.riverwayse.com` | Legacy redirect | Transitional | Public edge only; no private origin |

Public A/AAAA/CNAME records for these hosts are expected to be discoverable. Discoverability is not treated as a vulnerability. A hostname is a finding only when it is unreviewed, dangling, points to a private/unexpected origin, or creates an authentication/security bypass.

## 3. Origin protection

The public application domain is the supported entry point. No private origin, database, service-role endpoint, internal hostname, development runtime, or deployment environment may be embedded in browser code. Supabase browser endpoints may be public where required by the client architecture; privileged keys and direct database connection strings may never ship to the browser.

If an infrastructure provider exposes a shared edge IP, that address must not be relied upon as an origin secret. Direct-origin protection must come from provider routing, authenticated application controls, database/RLS authorization, rate limiting, and appropriate edge controls.

## 4. Information disclosure

Production responses must not disclose stack traces, source paths, private IPs, internal hostnames, database errors, secrets, deployment credentials, or unnecessary framework/version details. Production builds must not publish source maps. Detailed health and diagnostics require authenticated/operator access; public health responses remain generic.

## 5. Browser perimeter

Avenize must enforce HTTPS, HSTS, MIME sniffing protection, frame protection, restrictive referrer policy, cross-origin isolation policies appropriate to OAuth/popups, resource policy, and a least-privilege Permissions-Policy. CSP is introduced in report-only mode first, based on observed production dependencies, and only then enforced after violation review.

## 6. Reconnaissance resistance

Robots and metadata must not advertise private infrastructure. Public AI/search files may describe public product routes but must never contain credentials, private endpoints, internal deployment hosts, or test accounts. Test scripts containing credentials or private runtime URLs are prohibited from the repository.

## 7. Automated gate

`Avenize Security Gates` must run browser-storage, dependency, secret-pattern, infrastructure-exposure, CodeQL, and dependency checks. The infrastructure gate validates the reviewed hostname inventory, private-IP exposure, dangling CNAMEs, tracked environment/source-map artifacts, debug hosts, credentials, and required response headers. Production deployment must depend on the exact successful security workflow SHA.

## 8. Incident rule

If a real credential is ever committed, deleting the file is insufficient. Revoke/rotate the credential immediately, investigate its use, remove the exposed material from reachable repository history where appropriate, and record the incident. Test credentials must be clearly synthetic and must never reuse production identities or passwords.
