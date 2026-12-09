# Avenize deployment and feature status register

**Snapshot:** 2026-12-09  
**Evidence source:** read-only GitHub and Cloudflare inspection. This is a working register, not a launch certification.

## Deployment infrastructure

| Item | Current evidence | State | Next action |
|---|---|---|---|
| Cloudflare zone | `avenize.com` zone is active | TESTED (control-plane read) | Keep read-only until release approval |
| Production route: apex | `avenize.com/*` → Worker `fabric` | DEPLOYED_UNVERIFIED | Verify served SHA/headers and live journeys after challenge is addressed |
| Production route: app | `app.avenize.com/*` → Worker `fabric` | DEPLOYED_UNVERIFIED | Same |
| Worker `fabric` | Latest observed Wrangler deployment 2026-11-13 | DEPLOYED_UNVERIFIED | Confirm active version/source identity; do not replace without approval |
| Worker `avenize` | Separate Worker has deployment/version 3 dated 2026-12-03; not named by live routes | BLOCKED | Keep isolated; do not promote or delete |
| Wrangler production config | Previously named `avenize`; this branch aligns it to live `fabric` | IMPLEMENTED_UNVERIFIED | CI and review required |
| GitHub production workflow | Manual `PROMOTE`, main-only, protected production environment; uses Wrangler config | IMPLEMENTED_UNVERIFIED | Run non-production validation; no production dispatch |
| Cloudflare PR preview | Workflow exists; latest inspected PR preview stopped at build-env preflight | BLOCKED | Provide approved GitHub Actions build variables via secure repository/environment settings; do not reveal values |
| Vercel | Git deployment disabled by repository policy | TESTED (source/config) | Keep disabled |
| Live smoke verification | Managed Challenge returned HTTP 403 to automated probes | BLOCKED | Cloudflare-side challenge policy/verifier access must be resolved |
| GitHub workflow release evidence | PR #909 had a mix of passing, running, queued and failed checks | BLOCKED | Re-run exact-head checks after remediation |

## Product journeys and feature status

| Journey / capability | Current evidence | State | Required proof |
|---|---|---|---|
| Customer One signup-to-first-win | Consolidated implementation in open PR #909; not merged | IMPLEMENTED_UNVERIFIED | Exact-head CI, preview signup, email confirmation, workspace, membership and first real business action |
| Membership-gated app activation | Guard fix in open PR #936 | IMPLEMENTED_UNVERIFIED | Verify new-owner, existing-member, invitee and failed-membership recovery journeys |
| Workspace profile and brand palette | PR #909 includes persistence changes; schema/policies were read-only checked | IMPLEMENTED_UNVERIFIED | Preview persistence and authorized owner/manager mutation test |
| Workspace tool selections | PR #909 implementation; schema/unique index read-only checked | IMPLEMENTED_UNVERIFIED | Verify per-user/per-workspace isolation and persistence |
| Welcome and invitation email | Queueing code exists in PR #909; live email schema/templates/fanout config and controlled mailbox tests remain unverified | BLOCKED | Approved schema/config setup, active templates, mailbox delivery/retry/bounce evidence |
| Authentication and recovery | Existing implementation and checks; no full independent live certification captured in this snapshot | IMPLEMENTED_UNVERIFIED | Browser journey for signup, verification, login, recovery, OAuth and invitation callbacks |
| Tenant isolation / authorization | Security checks exist; independent full cross-tenant adversarial evidence incomplete | BLOCKED | Prove RLS, Edge Function authorization, role/entitlement boundaries and negative cross-tenant tests |
| Payments/subscriptions | Payment production lifecycle and revenue attribution remain unverified | BLOCKED | Controlled real transaction lifecycle, webhook reconciliation, entitlement change and attribution evidence; separate approval required |
| Marketing analytics / Ads Gate | Historical evidence: app stream receiving traffic; marketing stream and Meta dataset had no verified activity; consent/Zaraz incomplete | BLOCKED | Consent-aware Google/Meta journey with observed events, deduplication, attribution and privacy validation |
| Mobile app | Capacitor static readiness checks exist | IMPLEMENTED_UNVERIFIED | Native build, signing, device journey, store metadata/privacy review |
| Branding and adaptive experience | Brand constitution and checks exist; experience-level validation remains incomplete | IMPLEMENTED_UNVERIFIED | Verify canonical brand, user/workspace theming, role-aware navigation, accessibility and responsive journeys |

## Evidence discipline

- A state changes only when an evidence URL/artifact, exact SHA, environment and timestamp are recorded.
- Passing checks on a different SHA do not certify the current candidate.
- PR open/closed state does not establish production readiness.
- No row is `PRODUCTION_VERIFIED` in this snapshot.
- Update this register in the same PR that changes the implementation or produces new independent evidence.
