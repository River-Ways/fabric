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
| Active production promotion | GitHub Actions manual `PROMOTE`, main-only, protected production environment; retained only until CircleCI release parity is independently verified and approved | IMPLEMENTED_UNVERIFIED | Keep manual; no production dispatch from this PR |
| Cloudflare PR preview | Isolated PR Worker workflow exists; latest observed run still stops at deploy-env preflight because `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY` are absent | BLOCKED | Supply approved public build variables through protected preview settings; do not use placeholders or change production config |
| Vercel | Git deployment disabled by repository policy | TESTED (source/config) | Keep disabled |
| Live smoke verification | Managed Challenge returned HTTP 403 to automated probes | BLOCKED | Cloudflare-side challenge policy/verifier access must be resolved |
| CircleCI CI target | `.circleci/config.yml` added in PR #937 as a non-deploying core pipeline; no CircleCI project connection or successful CircleCI run observed yet | IMPLEMENTED_UNVERIFIED | Connect the project and port database, security, schema, preview, performance, mobile and certification gates; keep GitHub Actions active until parity |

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


## Previous exact-head CI evidence — PR #937 (baseline SHA 7f9badb)

**Previous fully observed candidate SHA:** `7f9badb7f840b4193420b5ae47fd1ff87b24ed19`  
**Observed:** 2026-12-09, approximately 09:00 UTC. These are PR checks, not production verification.

**Passed:** CI (including 1,372 tests across 147 files), UX Tests, Store Readiness, Capability Foundation, Dependency Review, Agent Harness Gate, Brand Constitution, Standalone Feature Completeness Gate and CodeQL.

**Failed / unresolved:**
- Cloudflare PR Preview: typecheck, lint and unit tests passed; deployment preflight failed because `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY` were absent. Build, artifact verification, preview deployment and URL publication were skipped. No preview was deployed.
- Launch Security: static 20-point audit still reports warnings for server authorization, tenant isolation, field-tampering/allowlist proof, auth throttling, bot protection and strict server-side input validation. The gate correctly exits non-zero; no warnings were reclassified as passes.
- ASAL-5 / Free Adversarial Security Battery: production audit reports three high-severity vulnerabilities in DOMPurify (<=3.4.18) and React Router (<=7.18.4); full install audit reports 46 findings (11 moderate, 33 high, 2 critical). Existing dependency remediation is tracked in [#902](https://github.com/River-Ways/fabric/pull/902), with related work in [#898](https://github.com/River-Ways/fabric/pull/898) and [#856](https://github.com/River-Ways/fabric/pull/856). Do not hand-edit or independently duplicate the lockfile remediation.
- Schema Drift: database migration chain and RLS attack suite passed, but the cross-module business journey matrix failed; dead-UI gate identified `AttendanceQuickAction.saveTimerSettings`; generated contract manifest and governance registries were stale.
- Operationalization: regeneration changed tracked generated artifacts, and the workflow correctly rejected uncommitted generated changes. It must be reconciled with #905/#907; do not blindly rewrite historical migration `20260822160000_contract_integrity_seed.sql`.
- Chain Verification: browser-storage audit flagged legacy invite state in Join/Onboarding. The consolidated Customer One implementation in [#909](https://github.com/River-Ways/fabric/pull/909) now specifies callback-URL invite handoff with no browser-storage token; verify that exact branch implementation rather than creating a competing token-storage path.
- Free Security Certification: Gitleaks, TruffleHog, MobSFscan and npm high/critical audit failed. TruffleHog reported 15 unverified historical findings and zero verified secrets; these require triage against source/history and must not be treated as confirmed live credentials. Semgrep reported 79 blocking findings; triage changed-file findings and existing accepted-risk policy before any suppression.
- Launch Performance: production build and flamegraph passed, but the local preview server did not start because the package had no `preview` script.
- Acquisition Readiness: 11 pass, 1 fail, 3 blocked, 5 notes. The fail is incomplete dedicated self-hosted certification wiring; Cloudflare live challenge and real payment lifecycle/revenue attribution remain external blockers.

**Repository fixes added after that evidence:**
- Added `npm run preview` as `vite preview --host 127.0.0.1` so local performance smoke tests can start the built Vite app without exposing a public listener.
- Updated `AttendanceQuickAction.saveTimerSettings` to log persistence failure and show the user an explicit error; in-view settings remain usable but the device persistence limitation is no longer silent.
- The source fixes were committed at `58b1c8ffcf86934e9b4bc4079b279b79515a789d`; this register refresh is commit `afb9f4693a9e0a5e298578287647ba74e55cc9a9`. No workflow runs or status checks were returned for the refreshed head at the time of this update, so the fixes remain IMPLEMENTED_UNVERIFIED.

**External configuration and production limits:** Do not inject placeholder Supabase values, bypass deploy preflight, weaken the fail-closed gates, change repository/environment variables, alter Cloudflare challenge settings, modify DNS/routes, apply migrations, merge or deploy to production without separate owner approval. The PR preview can only be verified after the approved public Supabase build configuration is supplied through the appropriate protected environment.

No check above certifies a production deployment or a real customer journey. Update this section only from a new exact-head run.


## Implementation updates — PR #937

**Current candidate SHA:** `86f2ae823c35c93effba07ec1ff66012fcb2f2ac`  
**PR:** [#937](https://github.com/River-Ways/fabric/pull/937) — draft; not merge-ready.  
**Latest run:** GitHub Actions checks have started for this exact candidate. The core CircleCI config is committed but is not yet connected to a CircleCI project, so no CircleCI execution is claimed.

Implemented on the candidate:
- Align Wrangler and static release assertions to the currently routed Cloudflare Worker `fabric`; preserve live routes and production configuration.
- Add the deployment/feature certification standard and status register.
- Add the non-deploying CircleCI core validation pipeline. It does not deploy, modify routes, or require production secrets.
- Keep GitHub Actions as the manual production-promotion path until CircleCI has successful, equivalent build/test/security/schema/preview/certification evidence and separate approval.
- Carry the reviewed patched dependency set from #902 into this candidate; the exact-head Dependency Review and production high/critical dependency audit have passed on the previous fully observed candidate.
- Fix the generic tenant-guard migration so it preserves the dedicated internal/browser authorization boundary for `link_entities`; the database migration test must pass on the current exact head before this is certified.
- Preserve applied migration history during contract generation and refresh the generated production contract manifest.
- Align browser-storage audit rules with consent-preference storage, update the marketing smoke journey to the canonical landing page, add the Vite preview command, and surface attendance timer persistence errors.
- Correct the Ads Readiness runner policy: hosted GitHub Actions is sufficient for release-critical CI; a self-hosted runner is optional, not a release dependency. The gate no longer self-blocks while its own workflow is running.

**Known remaining blockers:** CircleCI project connection and successful run; current GitHub Actions exact-head matrix; preview Supabase public build variables; effective live RLS/authorization/tenant/mass-assignment proof; trusted auth throttling and bot protection; Cloudflare Managed Challenge access for live verification; real payment lifecycle and revenue attribution; review of 9 generated operationalization outputs (PR #905 artifact); historical unverified TruffleHog matches. No production deployment, DNS/route change, secret/config mutation, migration apply, merge, or payment has occurred.

## Evidence discipline

- A state changes only when an evidence URL/artifact, exact SHA, environment and timestamp are recorded.
- Passing checks on a different SHA do not certify the current candidate.
- PR open/closed state does not establish production readiness.
- No row is `PRODUCTION_VERIFIED` in this snapshot.
- Update this register in the same PR that changes the implementation or produces new independent evidence.
