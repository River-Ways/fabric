# Avenize master workstream register — 2026-12-29

This is the single ordered control register for the Avenize master workstream. It records current commit-level evidence. Status terms remain separate: **implemented** is not **verified**; **verified** is not **independently validated**; none of these means **released**.

## Current release decision

**PRODUCTION: NO-GO.** No production release, DNS change, Cloudflare Worker change, production database migration, customer-data change, payment operation, secret change, or paid Vercel upgrade is authorized or evidenced in this continuation. Cloudflare production traffic remains untouched. Vercel remains the intended Preview lane, Free/Hobby only.

## Ordered workstream

| Priority | Workstream | Current evidence | Status | Next required action |
|---|---|---|---|---|
| P0 | Brand v4 rebranding source and integration — [PR #1156](https://github.com/River-Ways/fabric/pull/1156), [PR #1164](https://github.com/River-Ways/fabric/pull/1164) | #1156 source head `05a689bf603b4e364e11f3197b792af872f6928a`, open/draft, 446 commits/209 changed files. It contains Brand Constitution v4.0: lowercase text-only `avenize`, “Your business, in clear view.”, forest/parchment/obsidian/slate/emerald/gold palette, Newsreader/Plus Jakarta Sans/JetBrains Mono, secondary a-wave mark, no gradients/glass. Exact-head Brand Constitution, Dependency Review, Standalone Feature Completeness and Capability Foundation passed on the preceding head. Fresh database migration replay failed before migrations because `tests/database/ci_shim.sql` had malformed `auth.role()` dollar quoting; fixed in `05a689b`. The exact-head rerun is queued. Acquisition Readiness remains NO-GO on external evidence; Free Adversarial Security Battery/TruffleHog reported 0 verified and 21 unverified findings (verification affected by network/DNS failures); ASAL-5 and other security/chain/CI checks remain open. #1164 integration head `dc1979f698205ad42661dfe59a9455fb5f93c377`, open/draft, base main. Its current Brand Constitution job passed, but the checked integration source still contains the v3 Hanken/neutral-first checker and old CSS entrypoint; this pass does not certify v4 rebranding. | **v4 implemented in source PR; not yet reconciled or certified in master integration.** | Preserve both PRs. Reconcile the complete v4 identity as a coherent change, not a checker-only patch. Use a conflict-aware integration plan; do not retarget or merge the 446-commit source branch blindly. Validate fonts, tokens, public/auth lockups, static SEO, PWA/native assets, responsive UI, accessibility and exact-head builds. Investigate #1156 database/security failures at source. |
| P1 | Public booking and public-table ACL closure — [PR #1171](https://github.com/River-Ways/fabric/pull/1171) | Current head `151863e571d27f34efdfe85ead859eddaa7bacca`, open/draft, based on the integration branch. Its earlier fresh-database test failed before migration execution on the same malformed CI `auth.role()` shim; corrected on the shared base in `6b281c46b24a11f38912115493073965673489b1`, so a rerun is required. Implements default and table ACL revocation for client special privileges, removes anonymous direct DML from selected tables, and adds regression coverage. Current exact-head run has 28 checks queued/pending; no exact-head migration/RLS pass is yet established. Cloudflare provider build checks currently report failure; this is not evidence of a source build failure or a valid Preview. | **Implemented; exact-head verification pending; independent review open.** | Complete fresh migration replay, full RLS and public-booking regression suite, then independently review ACL/default-privilege semantics and service-role positive controls. Keep production-backed Cloudflare Preview disabled. |
| P2 | Staff tenant identity and invitation guard — [PR #1166](https://github.com/River-Ways/fabric/pull/1166) | Current head `efa97893619f1262e1ba7af3dace305d0363023e`, open/draft. Prior head `e5d38a7` passed 16/16 PR CI jobs, including clean migration replay and RLS attack suite. The current head has a new 16-job push CI run: Type Check and Agent Harness passed; Unit Tests and UX Gate are in progress; most remaining jobs are queued. Cloudflare provider checks report failure but are not the authoritative Preview lane. A previously identified review finding was fixed and its thread resolved, but current-head verification and independent review are still open. | **Earlier head verified; current head not yet fully verified; unmerged.** | Finish current-head CI/E2E, inspect any failing jobs, obtain independent security review, then integrate through the controlled master path. Preserve platform-admin separation: only authorized River Ways personnel may hold platform-admin authority. |
| P3 | Schema-drift workflow security hardening — [PR #1172](https://github.com/River-Ways/fabric/pull/1172) | New draft PR head `e9d658b1ccf45777d7ad7a845aa404168cec4390`. Adds workflow-wide `contents: read`, replaces pull-request branch-name checkout expressions with immutable head-SHA expressions in both jobs, and retains `persist-credentials: false`. Source inspection confirms the untrusted branch-ref expressions are gone. Exact-head CI, CodeQL and schema-drift checks are queued. | **Implemented; source-level check complete; automated verification pending.** | Review scanner results and all exact-head workflow jobs. Keep permissions read-only; do not grant write access to make artifact upload work. |
| P4 | Master integration and operationalization — [PR #1164](https://github.com/River-Ways/fabric/pull/1164) | Current head `6b281c46b24a11f38912115493073965673489b1`, open/draft, base main. Current Brand Constitution passed; Store Readiness, Dependency Review, Agent Harness and Standalone Feature Completeness passed. Current CI and schema-drift checks are queued; Chain Verification, Launch Security, Acquisition Readiness, Performance and other gates are still running/queued. Operationalization failed because deterministic generation changed four tracked files: `supabase/constitution/rpc-manifest.json`, `supabase/constitution/trigger-manifest.json`, `supabase/contract/production_contract.json`, and `supabase/migrations/20261228210000_contract_integrity_seed_refresh.sql`. This is generated-source drift, not permission to let CI write to the branch. | **Integration candidate; generated artifacts and several gates unresolved; draft/unmerged.** | Review and reconcile the four generated artifacts on the source branch, rerun generation and operationalization, and inspect remaining gate failures. Do not suppress the drift check or give CI write permissions. |
| P5 | Ads Gate / Vercel Preview — [PR #1146](https://github.com/River-Ways/fabric/pull/1146) | Consent-aware Pixel behavior, Vercel Preview-only build checks, auth recovery and artifact verification are implemented on the source branch. The combined integrated Preview remains blocked by Vercel Hobby deployment rate limit. Real browser password-reset/PKCE and integrated Preview validation remain outstanding. | **Source implementation present; integrated Preview and human journey not certified.** | Retry Preview when Free/Hobby quota permits, using isolated Preview Supabase credentials; validate reset email, PKCE callback, password update and consent/network behavior in a real browser. No paid upgrade. |
| P6 | Ads Gate end-to-end certification | Historical partial evidence: no-consent and analytics-only 0/0; granted positive control 2 requests/1 beacon; withdrawal 0 new; negative control caught. Gate 4 duplicate suppression 6/6; Gate 6 CSP 5/5 plus ASAL-5 and Cloudflare config 31/31; Gate 7 groundwork 7/7. Meta CAPI still has no caller. These are not current integrated certification. | **Partially verified historically; overall Ads Gate NOT certified.** | Complete integrated Preview/human session, recheck exact-candidate consent behavior, obtain real provider-verified transaction evidence, and secure outside review after publication. |
| P7 | Production schema/RLS and platform security | Production schema drift and tenant/RLS/grant risks remain documented. Current work is limited to isolated CI/test migrations and source changes. No production migration or permission change has been applied. | **Open production blocker.** | Continue read-only evidence gathering and forward-only migration/test design. Do not replay historical migrations wholesale, change production ACLs, or certify security from static markers alone. |

## Immediate next actions

1. Complete current-head verification for #1166 and #1171; fix failures at their source.
2. Review #1156 failed migration/security/acquisition checks and align the v4 identity with #1164 without broad blind merging.
3. Reconcile the four generated operationalization artifacts on a controlled source branch and rerun generation.
4. Complete #1172 security scanning and exact-head CI.
5. Keep Ads Gate and production release NO-GO until Preview, human, provider-backed and independent evidence exists.

## Evidence and safety rules

- Preserve all source branches and PRs until their own acceptance criteria are met; reconcile rather than delete or blindly merge.
- Brand Constitution v4.0 is authoritative. Do not roll back to the retired neutral-first/Hanken v3 identity to make an obsolete checker green.
- Keep Brand, UX/UI, Design, Visual System and AEEC as separate domain authorities.
- Do not treat skipped/failed Cloudflare provider build checks as successful application builds or as proof of a source-code failure. Require executed build records and logs for build claims.
- Do not enable Cloudflare Preview while its captured `avenize` build environment points at production Supabase.
- Do not infer Ads Gate certification from unit tests or source-branch Preview results.
- No customer receives River Ways platform-admin privileges; platform administration remains limited to authorized River Ways personnel.
- Vercel remains Free/Hobby; do not purchase an upgrade. Preview validation must use isolated credentials.
- Production release requires exact-head integrated checks, verified Preview, human browser validation, real provider-backed transaction evidence, independent review, and explicit production-cutover approval.

## Continuation update — 2026-12-29: GTM → Meta Pixel bridge

- Integration branch: `integration/avenize-master-workstream-20261228`.
- `389d72a063539018b49b02bb1459cb43a045af44` — GTM now loads when either analytics OR marketing consent is granted; its bootstrap event carries both consent states rather than hard-coding analytics consent to true. Stored-consent replay and save ordering ensure consent state is queued before Meta events.
- `b585404cc3ce20f3a741e150e00133c90a2da7eb` — Meta Pixel application events now publish `avenizeMetaEvent` and `avenizeMetaConsentUpdate` through the shared GTM dataLayer. The app no longer injects `fbevents.js` directly. The existing `VITE_META_PIXEL_ID` remains the fail-closed enablement control; Purchase still requires the existing server-verified call path and per-reference deduplication.
- `69d6906fd6cdc7749d8cc07761de2254c468b8d1` — regression tests rewritten for the GTM bridge, marketing consent, withdrawal, route restrictions, payload mapping and Purchase deduplication.
- Exact files were fetched back from GitHub after each write and their final blob SHAs matched the resulting commits.
- No GitHub Actions push or pull-request workflow run was returned for the latest commit at the time of this register update. These changes are **implemented; exact-head CI verification pending**.
- The source currently references GTM container `GTM-P5V9QWQX`. The GTM container's live tag configuration has not been inspected or changed. The older separately recorded `GTM-KJT3DL6K` identifier must be reconciled against the actual GTM account before claiming the external container is configured.
- Required GTM container work: create/verify the Meta base tag using Pixel ID `1406504881658302`; map `avenizeMetaEvent` to Meta standard events using `metaEventName` and `metaEventParams`; handle `avenizeMetaConsentUpdate` grant/withdrawal; ensure GA4 tags require analytics consent and Meta tags require marketing consent; test analytics-only, marketing-only, reject-all, withdrawal and re-consent.
- No production deployment, GTM publish, DNS, Cloudflare Worker, payment, customer-data or secret changes were made.

**Updated status:** application-side GTM event bridge implemented. External GTM tag configuration, exact-head CI, integrated Preview network validation and independent certification remain open. Ads Gate and production remain **NO-GO**.

### GTM → Meta continuation — 2026-12-29 follow-up

- Added `docs/analytics/GTM_META_PIXEL_CONFIGURATION.md` in commit `765d14747edc175e8442e343c15ddf98224a9e63`. It documents the application dataLayer contract, GTM variables/triggers, Meta grant/revoke/event mapping, GA4 consent separation and the required Preview test matrix. It explicitly blocks publishing until the real container identity and existing tag configuration are reviewed.
- Added an analytics-only negative-control regression test in `eec4105e8c338b8a73d4f754f28eab5a5205188f`; it asserts GA4 consent alone does not emit Meta events.
- The branch advanced concurrently during documentation creation; the GitHub contents API rejected a stale expected head, so the file was re-fetched and the documentation was then committed against the updated branch. No force update or history rewrite was used.
- Exact-head workflow status: no workflow runs were returned for `eec4105e8c338b8a73d4f754f28eab5a5205188f`. The preceding workflow set associated with `a82bf345d90f51f50fb355de99574e1d267371de` was cancelled after the branch advanced, except Brand Constitution PASS; Acquisition Readiness failed and the two security scans were still running. None of that certifies the GTM changes.
- External dependency: no GTM container-management connector was available. The source currently references `GTM-P5V9QWQX`; the older record `GTM-KJT3DL6K` remains unreconciled. Do not publish or claim external tag configuration without the current GTM export/account evidence.
- State: application bridge and regression coverage implemented; exact-head CI, actual GTM tag configuration, real network tests, integrated Preview and independent review remain open. Ads Gate remains NO-GO.

### CI/security remediation continuation — 2026-12-29

- Inspected the failed workflow logs rather than treating red checks as generic failures.
- ASAL-5's production probe failed closed because Cloudflare Managed Challenge returned HTTP 403 for `avenize.com/`, `avenize.com/security` and `app.avenize.com/app`. The probe explicitly states it could not inspect origin security headers; this is **externally blocked evidence**, not a confirmed vulnerability and not a pass. Do not weaken the gate or disable the challenge to make CI green.
- Acquisition Readiness reports 11 PASS, 0 failed checks, 3 BLOCKED and 6 NOTE. Its NO-GO is driven by external blockers: Cloudflare challenge, real production payment lifecycle/revenue attribution, and no exact-head CI success. Preserve NO-GO until independent evidence resolves these.
- Free Adversarial Security Battery: Semgrep found 15 blocking findings in the scanned PR revision: mutable GitHub Action references, dynamic urllib URL handling, and one subprocess environment taint finding. Dependency/repository hygiene passed; dynamic ZAP/Nuclei scans were skipped.
- Downloaded and inspected the Semgrep artifact (run 52410166166, artifact 18098136374). Applied hardening in the integration branch:
  - `151260564c5634a620c8de30be4845db1cbe8c33` — edge inventory probes now use an opener restricted to HTTP/HTTPS handlers.
  - `c3834ecd86c28bd67d99d95b79f6d1ea144f3b81` — production certification probes use the same HTTP/HTTPS-only transport.
  - `136caac270b6ded07b336b0a3c99bc20ab33b21c` — Supabase Security Advisor retrieval uses HTTP/HTTPS-only transport.
  - `03419c4ba9229c7b321709c2624cfc5136aa7a55` — RPC presence probes use HTTP/HTTPS-only transport.
  - `46df169b9b08b3de20bdb4db76e5701939853aee` — production column probes use HTTP/HTTPS-only transport.
  - `a3533cf5fb4af802517282e5b56ee345eabae196` — production contract probes use HTTP/HTTPS-only transport.
  - `a7fc7612c11a286cb0956cb80562d37e372ac333` — convergence validator no longer copies the entire inherited environment into a subprocess; the child inherits its environment normally while the command remains a fixed executable + fixed script path with no shell.
- Verified all six transport changes are committed sequentially to the integration branch. Semgrep rerun on the resulting exact head is still required; do not mark security gate passed based on code inspection alone.
- Mutable-action findings need to be reconciled against the exact scanned revision. The current fetched versions of the three affected workflows show full 40-character SHA pins for every `uses:` reference, so do not blindly alter already-pinned actions. Confirm exact scan revision and rule output before changing.
- Vercel status context reported `failure` with target URL `https://vercel.com/apped2?upgradeToPro=build-rate-limit`. This indicates a Vercel build-rate-limit failure on that run; no plan upgrade or production change authorized. Investigate preview build history and reduce/retry only when the free-tier quota permits.
- CI Type Check and Schema Drift Check passed in the recorded CI run; the rest of the CI matrix was cancelled, so the matrix is incomplete.
- No production/DNS/Cloudflare configuration/payment/customer-data changes were made.

**Current state:** source-level security hardening implemented; no exact-head rerun or independent validation yet. External production challenge and payment evidence remain blockers. Ads Gate stays **NO-GO**.

### Canonical GA4 → GTM → Meta alignment — 2026-12-29

- `355bf24f092d3b39caf6a5445cf135176b77acf1` — `src/lib/ga4.ts` now emits each canonical GA4 event to the shared dataLayer as `avenizeAnalyticsEvent` with the original event name and parameters, while retaining the existing `gtag('event', ...)` call. The GTM bridge is independent of GA4 consent so marketing-only visitors can still generate a Meta event when marketing consent is granted; the GTM Meta tags must enforce marketing consent separately.
- `6431ef014e021190e23f2b2f7c839a767a2535a2` — removed the second direct Meta Purchase call from `payments.ts`. Purchase is emitted once from the canonical GA4 event after server verification; GTM maps it to Meta only for marketing-consented visitors. This removes the two-emitter duplicate risk.
- `410ee81eba205cda15daac3b481bf5c12c352bce` and `c5f38bacdc3e4e6b087857387fa56ba6fc06dbef` — added regression coverage proving GA4 events are mirrored into the GTM dataLayer and remain available to the GTM bridge when the GA4 gtag function is absent.
- `0280f922d02c2f9706f4ec7c31d193878cc30a9e` — Vite now accepts the existing public `META_PIXEL_ID` deployment variable as a compatibility alias, while `VITE_META_PIXEL_ID` remains canonical. This prevents a configured Pixel ID from silently disappearing at build time due to the variable prefix mismatch.
- `f8c68acec5b8ba68263c1d24c280f4d93bfd85a6` — updated the GTM configuration contract with the canonical GA4 event trigger and the approved mapping: `signup_started → Lead`, `sign_up → CompleteRegistration`, `begin_checkout → InitiateCheckout`, `trial_started → StartTrial`, `subscription_started → Subscribe`, and verified `purchase → Purchase`. Payment-verified, login, workspace activation, entitlement and retention events are not sent to Meta by default.
- The direct Meta Pixel bridge remains responsible for explicit marketing-consent transitions and public PageView events. Meta event tags must be gated by `avenizeMarketingConsent=true`; GA4 tags remain governed by `analytics_storage`. Do not configure both a direct GA4 snippet and a duplicate GTM GA4 event tag.
- Validation boundary: source and test changes are committed; exact-head CI, TypeScript/build/test execution, GTM Preview, real browser network evidence, Meta Test Events and GA4 DebugView remain pending. No claim of a live Meta event is made.

### Consent separation correction — 2026-12-29

- `1e5f840bbb8efaf4fc20bd70e28971e24bfc5dc8` — `ga4.emit()` now checks the stored explicit analytics choice before calling `gtag('event', ...)`. It still publishes the canonical event to the GTM dataLayer so GTM can independently deliver Meta events when (and only when) marketing consent is granted. This closes the previous marketing-only path where a GA4 gtag call could emit Consent Mode pings despite analytics not being selected.
- `c4d71dd4856991c01d40ebc577a18a7ef62d010c` — added a regression test proving marketing-only consent keeps the GTM source event but sends no GA4 gtag event.
- `fa0c6ec8829c00a4a686c18aea843439014bbbea` — corrected the container contract: keep the existing direct GA4 gtag sender as the only GA4 sender; Meta Pixel delivery belongs to GTM only. Do not create duplicate GA4 tags in GTM.
- This is a source-level consent correction; no browser/network proof yet. Need verify: reject-all sends no GA4/Meta requests; analytics-only sends GA4 only; marketing-only sends Meta only; both sends both; withdrawal blocks subsequent events; re-consent resumes once.

### Build configuration follow-up — 2026-12-29

- `321bfbee1038eb6c9783dff66b18ae7d2fbe579f` — formatted and retained the Vite build-time Pixel ID mapping.
- `ac3806f05948adeca02c04c4592db25f3b2d79b4` — updated `.env.example` to document GTM-owned Pixel delivery and the `META_PIXEL_ID` compatibility alias.
- The application reads `VITE_META_PIXEL_ID`; Vite now resolves it from either canonical `VITE_META_PIXEL_ID` or legacy `META_PIXEL_ID` at build time. This is code-level compatibility, not proof of the currently configured Vercel environment or embedded Preview artifact.
- Exact current master PR head after the latest source commits must be refreshed before the next CI assessment. The existing Vercel status still reports the Hobby build-rate limit; no paid upgrade or production action.

### Latest control-point snapshot — 2026-12-29

- Master integration PR: [#1164](https://github.com/River-Ways/fabric/pull/1164), draft, base `main`, head branch `integration/avenize-master-workstream-20261228`.
- Latest verified PR head at this snapshot: `262691c17678a3f65806b13141b10fee4893f83c`.
- GitHub Actions lookup for this exact head returned no pull-request workflow runs. This is **no CI evidence**, not a pass or a fail.
- Combined commit status contains only Vercel – fabric = failure, with target `https://vercel.com/apped2?upgradeToPro=build-rate-limit`. No Pro upgrade authorized.
- The PR is mergeable according to GitHub metadata, but remains draft and is not approved for merge/release. This does not override the Ads Gate NO-GO decision.
- Current open source-side work: exact-head CI must be made to run and pass; Vercel Free/Hobby Preview must be retried only when quota permits; external GTM container identity/tag configuration and browser/Meta/GA4 evidence remain outstanding.

### Control-point continuation — 2026-12-29 (latest evidence)

- **Master integration branch** advanced to 28976e989d8a197a1a994b0134d95094308e7cf4 after generator corrections and test-fixture hardening. Refresh the exact current branch/PR head before interpreting checks; GitHub Actions runs are branch-head-specific.
- **CI SQL shim:** master integration, staff-security, and public-table-security branches contain valid dollar-quoted auth.role() SQL ($$ ... $$). The rebranding branch still had the malformed single-dollar body despite the earlier integration fix; it is now corrected at b8643a7471edfc2f520425901954f0be15c232e9. Fresh exact-head migration checks are still required.
- **Staff invite RLS test:** 9137ddc5018270fba4df8a6c3052f08fd3b1c4a7 (integration) and 4a6d8bb7e2eba1d87f6375c5b7dedc9951f4098d (staff branch) reassert the manager JWT immediately before create_invite() and fail explicitly if the manager fixture/active Business A staff row is missing. This is diagnostic hardening, not proof that the authorization test passes.
- **Contract inventory:** production_contract.json and rpc-manifest.json include guard_staff_identity_scope and classify has_business_role / is_business_member as security-sensitive, non-repairable. trigger-manifest.json removes the retired staff_role_immutability trigger and records staff_identity_scope_guard. Commits: ad9d77fb86393258183eb74594f212301ce76b54, 0334b92c49e800dadcbbc9fa9a33d5fc11a9fa9d, 9eb76cfb07f159ed193564cd429755b3a3920e9d.
- **Generator source fixes:** 883ab7a20324ec3d5ed7a555bd34d27bd37db365 scopes security-name classification by object kind so generic table names such as portal_*, sso_* and session_* are not marked security-sensitive solely by name. 28976e989d8a197a1a994b0134d95094308e7cf4 replays CREATE/DROP TRIGGER statements in source order so the generated trigger inventory reflects final migration state.
- **Infrastructure audit:** 0876f5ff39b8e0598d2115f5c18632c7607bfdc8 adds an explicit assertion that Vercel Git auto-aliasing remains disabled alongside the main-branch Git deployment guard.
- **Fresh master checks:** run 52413987439 showed Schema Drift, Design Constitution, Dead UI, Shadowed Columns and Pricing Constitution PASS; migration-test and contract-manifest were still running at last poll. Operationalization failed because contract/RPC/trigger artifacts still differed after generation (3 files; 39 insertions/44 deletions). Generator source was corrected after this run; a fresh exact-head run is required. CI did not write artifacts to contributor branches.
- **Rebranding PR:** latest inspected head e1571ae5cdb96edbf254c546a8dbeabc0121681f had Brand Constitution, Agent Harness, Standalone Feature Completeness, UX, Performance, Store Readiness, Dependency Review and CodeQL PASS. CI/migration failed on malformed shim; branch fix is committed at b8643a7... and fresh checks must be read from the new head. Remaining failures include security scans, ASAL-5/launch security, Cloudflare Preview, acquisition readiness and native build; triage independently, do not waive.
- **Security evidence boundaries:** ASAL-5 production probes were blocked by Cloudflare Managed Challenge (HTTP 403), preventing inspection of origin headers. Acquisition Readiness remains NO-GO with external Cloudflare and payment lifecycle blockers. TruffleHog reported 0 verified and 21 unverified findings, with Supabase DNS verification failures; do not label the scan clean. Static launch audit intentionally returns non-zero while unresolved WARN/BLOCKED controls remain.
- **Vercel:** Preview-only build remains constrained by Hobby build-rate limit; no paid upgrade, DNS change, production promotion or Worker cutover is authorized.
- **Release state:** implementation and source-level checks are in progress; no merge, production migration, payment operation, production release or Ads Gate certification is authorized by this register update. Ads Gate remains NO-GO.
### Latest generator/test correction — 2026-12-29

- `15bea871f197e936ebf478a48f23ffe4e7d12ac5` — table security classifier explicitly retains staff, businesses, authority graph, API keys, rate limits and privileged admin tables while avoiding generic portal/SOO/session-name overclassification.
- `ff0b89817d59be013fad5f6360c5d7a1f73c7d53` — added regression cases for generic portal/SOO/session tables and positive controls for protected rate-limit/admin/HR-sensitive tables. This is the latest master PR head at this register update.
- Fresh master workflow set for ff0b89817d59be013fad5f6360c5d7a1f73c7d53 is queued; migration, contract-manifest, full CI and security results are not yet available. Do not reuse outcomes from prior heads.
- Rebranding branch advanced to 253f9eb4aa18477d5993c22b5315012443f849e8 after the shim fix; fresh checks are queued/running. Earlier checks on e1571ae... are not exact-head evidence.
- Current integration PR #1164 was updated with the root causes, fixes, evidence boundaries and no-production-change statement (comment 8168711552).
- Next priority: obtain exact-head migration + contract-manifest results for master and rebrand; if contract-manifest still fails, inspect generated diff artifact and correct generator semantics rather than manually forcing generated JSON. Then triage the fresh staff/public-privilege security suites. Preserve all NO-GO gates.

## Ads Gate continuation — 2026-12-29 (payment integration candidate)

- **Current master integration PR #1164 head:** `3d07ca066959274b86c887c2a3e6063c11ba54f2`. This includes the newer JWT-role-aware business-access and service-role RPC guard migrations, historical secret-scan regression fixes, and contract-generator corrections. Do not merge older duplicate remediation drafts #1185–#1194; they are retained as superseded provenance.
- **Active payment implementation:** PR #1200, branch `fix/continuous-operationalization-ads-gate-20261229-r6`, code candidate `226f24dda855c44d05eb333fb4b8a61cbe8006e6` (subsequent commits only extend pre-merge workflow coverage and update this register). It is based on the current integration head and carries:
  - Service-role-only `settle_provider_payment` RPC with event/ledger row locking and atomic payment, subscription, entitlement, receipt, invoice and accounting updates.
  - Paystack webhook, browser verification, manual reconciliation and cron reconciliation routed through the RPC.
  - Paddle transaction-completed webhook routed through the RPC; checkout now requires the canonical ledger/reference to be persisted before redirect.
  - Actual gross settled amounts are passed separately from canonical expected amounts across all Paystack/Paddle paths, including cron. Pending/unknown Paystack reconciliation responses are no longer failed merely because a transient response omits amount fields.
  - SQL contract/runtime coverage and payment-entrypoint audit assertions, including service-role-only execution and amount mapping.
- **Test-fixture cleanup:** PR #1200 also isolates the staff-identity guard only during teardown of the two-business test fixture. This is test-database-only; the production trigger and authorization rules remain enabled and unchanged.
- **Exact-head CI:** CI, migration replay/tests, contract-manifest, Edge Function typecheck, schema drift, Brand Constitution, Chain Verification, Launch Security and operationalization workflows for PR #1200 are queued; no queued result is a pass or fail. The latest run set has not started executing, so all automated results remain unverified.
- **Pre-merge security coverage:** the payment-entrypoint audit is called directly by the existing CI workflow for PR #1200. The 20-point launch-security and chain-verification workflows have also been triggered for PR #1200's latest head after their `integration/**` filters were added; future integration PRs inherit the same coverage.
- **Generated contract:** adding `settle_provider_payment` changes the canonical RPC/production contract. The contract-manifest job must provide the exact generated diff; refresh only the generated artifacts from that run and add a focused integrity-rule registration for this security-sensitive RPC. Do not import the older 994 KB blanket seed-refresh migration without review.
- **Vercel Preview:** exact-head Preview creation was attempted for PR #1200, but Vercel returned HTTP 402 `api-deployments-free-per-day` (over 100 deployments; retry after 24 hours). No deployment was created, no paid upgrade was attempted, and no production alias or domain was changed. The last READY integration Preview is older SHA `ee196c61540d15f075e3e5956fb5605dfb8fde15`; it is UI reference only, not exact-head certification.
- **External deployment checks:** Cloudflare Workers Builds statuses remain failed. They are external to the selected Vercel deployment path; no Cloudflare production traffic/configuration was changed. The acquisition source gate also previously reported Cloudflare Managed Challenge HTTP 403, preventing automated production HTTP verification.
- **Provider evidence:** the SQL runtime tests are not a real Paystack/Paddle provider transaction. Sandbox provider-backed verification remains required. No production payment or money movement was performed; any live production transaction requires explicit approval.
- **Other open evidence:** real authenticated browser consent/recovery and network journey, production schema/RLS reconciliation, independent reviewer, and final certification remain open. The Android MobSF minimum-SDK finding is a separate native-mobile release issue; do not raise the minimum Android version without a compatibility decision.

**Decision: Ads Gate remains NO-GO / NOT CERTIFIED.** Do not promote or release to production until exact-head CI, generated contract, Vercel Preview when quota permits, provider-backed evidence, browser consent evidence, database security reconciliation and independent review all pass.


## Ads Gate continuation — 2026-12-29 (exact-head CI remediation)

- Active candidate: PR #1200, `fix/continuous-operationalization-ads-gate-20261229-r6`; current head at register update: `97263a81b3e5c6a5625448d1eacc19846580a4d8`; base integration head: `3d07ca066959274b86c887c2a3e6063c11ba54f2`.
- Implemented remediation commits on this branch:
  - `5d7fff0` — replaced fragile `pg_get_functiondef` formatting checks for `refresh_business_metrics` with catalog-backed volatility/search_path verification and explicit caller-role/tenant guard checks. This addresses the exact migration replay failure observed at `service_role_rpc_claim_guards.sql:422`; replay is pending.
  - `5e421c8` — excludes the security-audit script's own historical detector definitions from its historical secret scan and adds one exact, previously documented Tesseract WASM false-positive literal exception. All other concrete secret patterns remain active.
  - `97263a8` — adds a regression test for that exact documented WASM false positive; the existing concrete AWS-key negative control remains.
- Prior exact-head findings on `76f35e9`: Brand Constitution PASS; Security Invariants PASS; migration replay failed on the metrics guard verifier; Launch Security failed because the historical scanner reported known false positives while current-tree hits were none. The migration and scanner fixes are implemented but have not yet been independently verified.
- Latest checks observed for `97263a8`: 23 GitHub checks queued, 0 running, 0 successful, 0 failed at the time of readback; two Cloudflare Workers Builds checks had already failed. Vercel status remained a daily deployment-quota failure from the earlier exact-head attempt; no new Vercel deployment or paid upgrade was attempted.
- Release gate remains NO-GO / NOT CERTIFIED. Do not merge PR #1200 until migration replay, SQL settlement tests, payment-entrypoint audit, contract/schema checks, full CI, launch security, chain verification, independent review and safe provider sandbox proof pass. Production payment, production migration, DNS change and production release remain untouched.


### Paddle identity test strengthening — 2026-12-29

- `1d1ab00` extends the atomic settlement runtime test so the Paddle fixture supplies both `provider_subscription_id` and `provider_customer_code`, then asserts both values are persisted on the canonical business subscription row.
- This directly exercises the two identity fields required by the Paddle lifecycle webhook's exact-match guard; the earlier test asserted only the subscription ID and could not prove the customer binding.
- Latest candidate head: `1d1ab00139fcd1a96e430e1e1e6da2ce78f748c9`. Exact-head CI, migration replay, runtime SQL tests and payment-entrypoint audit are queued; this test change is implemented but not yet verified.
- Vercel status remains blocked by the Hobby daily deployment quota (HTTP 402). No paid plan, deployment alias, DNS or production state changed.


## Ads Gate continuation — 2026-12-29 (integration security reconciliation)

- PR #1200 has been reconciled with the latest integration branch. Merge commit: `5dd7bac36cb17dc73534171e4c3be6872eec3872`; first parent is the payment candidate branch, second parent is integration head `8418c8add391ca94ef0b2eb81b10012dd99b2b83`. GitHub compare confirms 41 commits ahead and 0 behind the current integration head; PR mergeability is true (checks still unstable/pending).
- Reconciled integration security changes include role-aware membership and `link_entities` JWT checks, hardened legacy RLS helper search paths, the cross-module anonymous-JWT/search-path attack tests, service-role RPC claim guards, and the latest financial/legal/HR contract classifications.
- Preserved the payment candidate's catalog-aware `refresh_business_metrics` verifier, actual-versus-expected payment settlement controls, payment RPC classification, and exact regression coverage.
- Historical secret scanner was reconciled to the latest integration implementation, including path/context-scoped reviewed false-positive handling and environment-indirection/placeholder tests. The broad global literal exception was not retained.
- Latest exact merge-commit check readback: 28 checks queued, 0 running, 0 passed, 2 failed (Cloudflare Workers Builds integrations); all core migration, schema, Python security, launch security, and payment checks were still queued at readback. No new verification result may be inferred from queue status.
- PR #1200 remains draft/unmerged. No production migration, real payment, Vercel deployment, paid plan upgrade, DNS change, or production release was performed. Ads Gate remains NO-GO / NOT CERTIFIED.


- Integration follow-up: incorporated latest integration security commit `44178192a6eb998e0a39a4038f6a27e2a03e5279` (scoped historical negative-control exceptions) into the candidate before final ancestry reconciliation. Exact-head checks were re-triggered; queued results are not passes.


- Final ancestry reconciliation for this continuation: merge commit `0b78830158b0cdaa88c5a0958fdd940964554435` includes integration parent `4cb57c3b5933cc75264833ecca68be6af80de246`; the candidate compares 47 commits ahead / 0 behind the integration head at reconciliation. The latest scoped historical negative-control implementation and tests are included. PR #1200 remains draft and must not merge until exact-head checks and provider evidence pass.


## Ads Gate continuation — 2026-12-29 (fresh failure triage and corrective commits)

- Active candidate: PR #1200, exact head `818620e569f63d4dafc4f1b98b77c27f17713c30`, base integration `4cb57c3b5933cc75264833ecca68be6af80de246`. The branch advanced during this review; all next checks must be read against the latest head, not prior SHA outcomes.
- Exact-head evidence from preceding candidate `f890e8f1b7e50d524b10234b4dee071eca330e28`:
  - Fresh migration chain replay: PASS; schema drift: PASS; TypeScript: PASS; lint: PASS; Edge Functions typecheck: PASS; Brand Constitution: PASS; Design Constitution: PASS; UI/UX Constitution: PASS; Anti-Slop: PASS; Agent Harness: PASS; Session Lifecycle Contract: PASS; UI Contract: PASS; Localization Catalog: PASS.
  - Launch Security failed on historical scanner negative controls (scanner test fixtures and historical detector patterns; current-tree secret hits were none). Chain Verification's migration job passed, but Security Invariants failed on the same infrastructure scanner finding in `tests/security/test_historical_secret_scan.py`.
  - Python Security and Manifest Tests failed only the generic `portal_accounts` table being overclassified as security-sensitive; the root cause was the generic `accounts` token in the table-name regex.
  - Unit Tests: 1,411 passed / 1 failed. The failing edge-request test asserted removed `pendingClaim`/`processingClaim` code in Paystack verification instead of the current strict request validation + exact membership + atomic settlement contract.
- Corrective commits now present after that candidate:
  - `abf9673` — remove generic `accounts` from broad table-sensitive classifier; dedicated account-balance and account-deletion patterns remain.
  - `39bce27` — update Paystack verification regression assertions to current strict JSON allowlist, business membership, requested-amount validation, verification event and atomic settlement RPC contract.
  - `440a4ce` — scope infrastructure credential-scan exception to the dedicated synthetic secret-scanner regression fixture; other tracked files remain scanned.
  - `27a9089` — reconcile historical scanner negative-control fixtures to exact reviewed paths/context.
- These fixes are implemented, not yet verified. Fresh exact-head CI, manifest, launch-security, chain-verification and migration checks were queued for `818620e569f63d4dafc4f1b98b77c27f17713c30` at last readback. Do not infer results from queue state.
- Vercel Preview became READY for the earlier `f890e8f` candidate at `https://fabric-git-fix-continuous-operationalization-ads-fb2d1e-apped2.vercel.app`. This is not exact-head evidence for `818620e569f63d4dafc4f1b98b77c27f17713c30`; deploy quota had previously blocked attempts. No production alias, domain, or paid plan changed.
- Remaining concerns: fresh exact-head regression results; current-head Preview; generated production contract/RPC manifest diff and focused integrity-rule registration; sandbox provider transaction; authenticated consent/recovery browser evidence; live production schema/RLS reconciliation; independent review.
- PR #1200 remains draft/unmerged. Ads Gate remains NO-GO / NOT CERTIFIED. No production migration, customer data mutation, real payment, DNS change or production release.


### Verification/deployment readback after register refresh — 2026-12-29

- Current PR #1200 head: `5be1ec9ab0a164d4ff930aba345bc1d9294c5305`. The current head is a documentation-only register refresh on top of code candidate `27a90895718f7835b8b8bf84089d69b842d7ed22`; no runtime code changed in this register commit.
- Fresh exact-head checks were triggered for the register head. At readback: Design Constitution PASS and dead-UI gate PASS; launch security was running; contract manifest, migration test, schema drift, pricing constitution, full CI, unit tests, Edge Functions, UX and chain/security-invariant checks remained queued. No queued item is a pass.
- Vercel Preview lookup found no deployment for the current code candidate. A direct Preview creation attempt for `27a9089` returned HTTP 402 `api-deployments-free-per-day` (retry after 24 hours). The READY Preview for `f890e8f` remains older and cannot certify the new fixes. No paid upgrade was attempted.
- Continue to preserve the existing Cloudflare production serving path until Vercel Preview, routes, headers, SEO, authentication, assets, rollback and independent review are certified. No production cutover or DNS change.

### Historical-secret scanner follow-up — 2026-12-29 (latest source correction)

- Current PR #1200 head at this update: `d030d99feb6ec5750c2fc7fe8e4e75b503218133`; base remains integration `4cb57c3b5933cc75264833ecca68be6af80de246`. PR remains open/draft.
- `fa1349b` changed the historical-secret scanner to continue searching after narrowly scoped benign fixtures, so a synthetic fixture earlier in a blob cannot mask a later credential-shaped match.
- Source review caught a newline-counting defect in that follow-up (`'\\\\n'` counted a literal backslash sequence rather than actual line breaks). `d030d99` corrects it to count actual newline characters. This is a source correction, not a test pass.
- Earlier exact-head workflow attempts were cancelled as the branch advanced. The latest head currently has no associated pull_request or push workflow runs in the Actions readback; therefore no automated result is claimed for this head. Trigger/obtain a fresh exact-head run before considering the scanner remediation verified.
- Next: run Python security/manifest tests and the infrastructure + 20-point launch-security gates against `d030d99`; verify a real credential after a benign fixture is still found; verify fixture exceptions remain limited to exact paths/lines; inspect any generated contract diff from the new head.
- PR #1200 remains draft/unmerged. No production migration, customer data mutation, real payment, DNS change, paid Vercel upgrade, or production release. Ads Gate remains **NO-GO / NOT CERTIFIED**.

### Exact-head CI and Cloudflare build classification — 2026-12-29

- Correction to the prior readback: GitHub Actions checks did exist for exact head `7de5464b56fab0aa31be26d58ef35c70843f7314`. The check suite began with 25 checks; latest poll observed 7 PASS, 2 FAIL, 5 IN PROGRESS and 11 QUEUED. Completed passes included Brand Constitution, Design Constitution, UI Contract, Session Lifecycle Contract, Anti-Slop Release Gate, Evidence-first Agent Harness and Standalone Feature Registry. CI, migration replay, Python security/manifest, schema drift, UX and remaining checks were not yet complete at the poll.
- The two failed statuses are Cloudflare Workers Builds checks for `avenize` and `fabric`. Direct read-only Cloudflare build inspection shows both builds stopped with `build_outcome: skipped`, empty logs, and configured deploy command `npx wrangler preview`. Read-only deployment inventories show the latest existing production deployments predate this branch (avenize: 2026-12-03; fabric: 2026-11-13). No deployment from this branch is evidenced; no production Worker release occurred.
- Cloudflare build checks remain red in GitHub and must be reconciled with the user's Vercel-first deployment direction. Do not change Cloudflare account triggers, deploy hooks, DNS, or production Worker state as a workaround. Resolve the CI integration at repository/configuration level only after confirming intended Preview provider and branch trigger policy.
- Latest head recorded at this register snapshot: `7de5464b56fab0aa31be26d58ef35c70843f7314`. Any new commit triggers a new exact-head verification cycle; do not carry these results forward to a later SHA.
- Ads Gate remains **NO-GO / NOT CERTIFIED**. PR #1200 remains draft/unmerged.


### Integration reconciliation — 2026-12-29

- Reconciled the latest integration branch into PR #1200 with merge commit `7bf965648df84d688b5106c3c00a854d4c5a20ef`; parents are integration `634f947177012e2cfdcc142f1b8edd243ee42bd9` and prior candidate `b85a0c7eb40f55f6e4c9288ec853bbd1056f1e75`. The candidate is now ahead of the current integration branch with zero commits behind; GitHub reports the PR mergeable.
- Preserved the latest integration security hardening: history scanner advances beyond benign fixture matches, requires every path in a multi-path blob to qualify before ignoring a match, validates real later matches on separate lines/context, and keeps secret-shaped test fixtures non-literal. The generic portal-account classifier and explicit customer-success account protection are retained.
- Reconciled the payment contract on top of that base: the generator and regression suite explicitly classify `settle_provider_payment` and the other payment/HR/automation operations as security-sensitive while preserving the core `accounts` and `customer_success_accounts` controls.
- Kept the launch-security workflow's integration-branch trigger while restoring the latest base's `always()` audit steps so dependency and secret scans still execute after a static-audit failure.
- Exact merge-commit checks were triggered. At first readback, all GitHub Actions jobs were queued. GitHub displayed the Cloudflare Workers external checks as `failure`, but Cloudflare's build API confirms both builds were `skipped` with no build logs; classify these as skipped legacy-provider checks, not code build failures. Fresh migration, manifest, security, unit and UX evidence remains pending.
- PR #1200 remains draft/unmerged. No production migration, customer data change, real payment, DNS change, paid Vercel upgrade or production release. Ads Gate remains NO-GO / NOT CERTIFIED.

### Exact-head continuation — 2026-12-29 (security classifier and generated-manifest review)

- Current PR #1200 head at this register update: `2c0005fc658dd3f0641c00eda7dbe7d408d66374`; base `4cb57c3b5933cc75264833ecca68be6af80de246`. The head is 84 commits ahead and 0 behind the current integration base in the GitHub compare response. PR remains open/draft; no merge.
- Security-classifier remediation is implemented: `8705043` expanded explicit sensitive RPC-name coverage for payment, subscription, HR, automation and webhook operations; `47afc41` added regression coverage to prevent non-definer invoker trigger helpers being overclassified. The subsequent current-head commits `1b0814b` and `2c0005f` further scope historical-secret fixture exceptions and add regression coverage. Treat all as implemented; current-head checks are queued, not passed.
- Generated operationalization evidence from run `52503335384` produced a review patch affecting `production_contract.json`, `rpc-manifest.json` and `trigger-manifest.json`. It identified 41 additional trigger entries and materially changed RPC sensitivity classifications. The diff has not been blindly committed. Review each true→false classification against the exact migration definition, explicit grants/revokes and security-definer inventory; review trigger source-order parsing; then commit only regenerated deterministic artifacts once all deltas are explained.
- Focused review confirmed the generator's function classification is based on explicit sensitive-name rules, the function's own SECURITY DEFINER declaration, and exact function-scoped GRANT/REVOKE or search_path statements across migrations. The new negative regression cases cover `br_set_risk_score`, `check_staff_automations`, `create_default_channel`, `set_first_response` and `trigger_deal_automation`; these are intended to remain non-sensitive absent a security-definer/privilege signal. Do not widen the classifier to all mutating or trigger functions.
- Exact-head checks for `2c0005f` were newly queued at readback: migrations apply clean, Python security/manifest tests, unit tests, typecheck, lint, edge-function checks, schema drift, UX/design and contract gates. Cloudflare Workers external checks are red; historical read-only provider inspection found their builds were skipped with empty logs, not deployed. Reconfirm their classification for this head and keep Vercel as the intended Preview path.
- Vercel previously produced a READY Preview for an earlier branch candidate, but no Preview is evidenced for current head `2c0005f`. The older URL is not current-head certification. Keep Preview-only, main production deployment disabled, auto-alias disabled; no paid upgrade, production alias or DNS change.
- Next critical sequence: (1) finish current-head Python security/manifest and migration runtime checks; (2) review and reconcile the three generated artifacts; (3) resolve/accurately classify legacy Cloudflare checks without enabling deployment; (4) obtain a Vercel Preview for the exact candidate when quota permits; (5) continue payment/provider, consent and human-session evidence. No production migration, customer-data change, live payment or release.
- PR #1200 remains draft/unmerged. Ads Gate remains **NO-GO / NOT CERTIFIED**.


### Exact-head remediation — 2026-12-29 (platform-admin roster and security fixture integrity)

- Candidate baseline: PR #1200, branch `fix/continuous-operationalization-ads-gate-20261229-r6`, head `e0e137d1a5938a806863c531fe34c96946cc7036`; PR remains open/draft/unmerged.
- Exact-head migration replay passed, including the cross-tenant RLS attack suite and atomic Paystack/Paddle settlement contract/runtime tests. CI also passed Python security/manifest tests, unit tests, UX, lint, TypeScript/Edge checks, build and migration-apply-clean. Do not carry those results to a later SHA.
- The same run exposed a real missing dependency: `control_plane_set_riverways_admin` referenced `platform.riverways_admins`, but no canonical migration created the roster. The service-role RPC test therefore failed at runtime. The remediation reuses the existing RLS-protected `public.riverways_admins` roster used by `is_riverways_admin()`, requires MFA (JWT `aal2`), and restricts the service-role bridge to disposable certification identities. It does not create a second platform-admin source of truth. The SQL contract test provisions a disposable auth identity inside a rolled-back transaction and verifies activation, MFA and deactivation.
- Historical secret scanning found known synthetic fixtures/placeholders in old Git objects; the current source-tree scan was clean and the dependency audit reported zero high-severity production dependency findings. Current test literals are split into fragments and historical fixture recognition is limited to exact path/content cases. Shared-blob path resolution and unreviewed paths remain fail-closed.
- The generated operationalization artifact from run `52507834418` is retained for review only. It changes `rpc-manifest.json`, `trigger-manifest.json` and `production_contract.json`; do not commit the broad classification diff until each true-to-false RPC classification and trigger-source-order delta is reconciled against actual migration definitions and grants.
- Ads Gate remains **NO-GO / NOT CERTIFIED**. Vercel exact-head Preview is still blocked by the Hobby daily deployment quota; no paid upgrade, production migration, production payment, customer-data mutation, DNS change or production release has occurred.


### Follow-up exact-head scanner correction — 2026-12-29

- Candidate head after platform-admin roster remediation: `70e4ae3d9eba51b75ef80730807ce4984cc9f6a4`.
- The fresh infrastructure audit found one remaining complete synthetic AWS-shaped value in the historical-secret scanner's negative-control test (`fixture_with_unexpected_token`). It was test data, but it must not remain as a complete credential-shaped literal in tracked source. The fixture is now assembled from fragments; regression semantics remain unchanged.
- The historical scanner's exception for the retired `supabase/functions/.env.example` line is now literal/path-specific rather than relying on an over-escaped regex. Additional tests assert the legacy docs, unit-test, GH-pattern and placeholder exceptions are rejected outside their reviewed paths.
- The platform-admin roster migration and strengthened SQL test are present but remain pending exact-head migration/security verification. Do not call either certified until the fresh migration and security suites pass.
- PR #1200 remains draft/unmerged. Production state remains untouched; Ads Gate remains **NO-GO / NOT CERTIFIED**.


### Production Control Plane safety hardening — 2026-12-29

- Baseline exact head e0e137d1a5938a806863c531fe34c96946cc7036: core CI completed successfully, including Playwright E2E and clean migration replay with cross-tenant RLS and atomic payment-settlement runtime contracts. This does not certify production readiness.
- Control Plane run 52507834337 completed with FAIL; its artifact 18140250882 explicitly records production-certification: BLOCKED and production-e2e: BLOCKED. The required Supabase public key was unavailable and no E2E identity credentials were supplied. The run therefore did not enter the temporary River Ways admin, disposable business/records, or checkout paths. No production mutation or checkout initialization is evidenced by its logs/report.
- The same report showed security-launch-audit exiting with code 2 because the 20-point audit deliberately blocks on unresolved WARN controls (tenant isolation, auth throttling, bot protection, strict per-route validation, and related evidence). The Control Plane wrapper incorrectly mapped every non-zero code to FAIL. The audit itself did not report a hard-fail control in the captured output. The wrapper now maps exit code 2 to BLOCKED while preserving exit code 1 as FAIL; this correction awaits exact-head verification.
- Implemented safeguards on this branch: production mutation checks now require a manual workflow_dispatch boolean opt-in defaulting false; service-role credentials and persistent E2E identities are no longer loaded on push/scheduled runs; public production credential hydration is conditional on opt-in; the control plane marks mutation checks BLOCKED when opt-in is absent; direct production certification and E2E scripts fail closed without the opt-in; persistent/dedicated E2E identities are refused by the mutating E2E script; disposable cleanup is checked and failures are surfaced; certification cleanup is registered for normal exit and SIGINT/SIGTERM; the workflow no longer cancels an in-flight run when a later run queues.
- These changes are implemented but not yet verified at the final candidate SHA. Latest candidate before this register update: 2f6a019597d3e33ca75c1288f3ec65103545103b. Exact-head CI and Control Plane checks are queued/in progress; no result is carried forward from earlier SHAs.
- Next order: (1) finish exact-head workflow/CI and verify default run does not hydrate secrets or execute mutation scripts; (2) diagnose and remediate the historical security-launch audit failure; (3) review generated contract/RPC/trigger manifest deltas before committing; (4) reconcile the Vercel Preview quota blocker; (5) continue independent consent, provider and production-session evidence.
- PR #1200 remains open/draft/unmerged. No production migration, customer-data mutation, real payment, DNS change, paid Vercel upgrade or production release is authorized. Ads Gate remains NO-GO / NOT CERTIFIED.


### Governance-manifest parser correction — 2026-12-29

- Review of the exact-head operationalization artifact from run `52510460988` found that the new `CREATE TABLE platform.riverways_admins` and its index were incorrectly recorded as objects named `platform`. The underlying migration applied, but the generated governance manifests would have misidentified the schema name as the table. Do not commit that artifact as-is.
- Correct the contract and Supabase-manifest parsers to preserve non-public schema qualification (for example, `platform.riverways_admins`), classify the bare table name as security-sensitive, and avoid probing non-public schemas through the public PostgREST Data API. Add regression tests for the schema-qualified table, index and verifier behavior.
- Re-run the operationalization generator and review the regenerated five-file diff before committing manifests. The prior trigger and RPC classification review remains provisional until the corrected exact-head artifact is deterministic.
- The latest Control Plane hardening now requires explicit manual opt-in before production mutation tests, refuses persistent E2E identities, verifies disposable cleanup, and reports missing production certification as BLOCKED rather than a false PASS. These changes are implemented; exact-head checks are still pending.
- PR #1200 remains draft/unmerged; no production migration, production data mutation, payment, DNS change or release. Ads Gate remains **NO-GO / NOT CERTIFIED**.


### Canonical River Ways admin roster correction — 2026-12-29

- The exact generated artifact exposed a duplicate-authority risk: existing `public.riverways_admins` is the canonical allowlist used by `public.is_riverways_admin()`, while the initial remediation briefly introduced a second `platform.riverways_admins` table. That duplicate design is rejected and the new-table migration is removed.
- The replacement migration adds `mfa_required` to the existing RLS-protected roster, requires JWT `aal2` for `is_riverways_admin()`, revokes direct table access from API roles (including service_role), and redefines the service-role-only bridge to add/remove only reserved disposable emails (`avenize-cert-<timestamp>@example.com` or `e2e-<timestamp>@example.com`). It refuses to overwrite or remove a manually maintained River Ways admin.
- If a legacy `platform.riverways_admins` table already exists in production, the migration fails closed and requires manual reconciliation; it never drops or merges that table automatically.
- Production certification now refuses persistent E2E identities, attempts to recover a disposable user ID if the creation response omits it, retains the identity for retry if admin deactivation fails, and reports cleanup failure as BLOCKED rather than passing.
- SQL tests prove ordinary customers cannot be promoted, password-only `aal1` sessions are denied, MFA-verified `aal2` sessions pass, and disposable roster entries are removed.
- Schema-qualified manifest parser support remains general-purpose; regression tests use synthetic SQL fixtures rather than creating a second live admin roster.
- PR #1200 remains draft/unmerged; no production migration, production data mutation, real payment, DNS change or production release has occurred. Ads Gate remains **NO-GO / NOT CERTIFIED**.


### Native River Ways MFA enrollment and certification — 2026-12-29

- Platform-admin MFA has an authenticated setup route: roster members at AAL1 are redirected to `/riverways-admin/mfa`, where Supabase Auth TOTP is enrolled or challenged; the control plane opens only after the status RPC confirms AAL2.
- `riverways_admin_access_status()` returns only the signed-in caller's roster membership, MFA requirement and current assurance level; it does not expose the roster or another user's details.
- Production certification now enrolls and verifies a temporary native TOTP factor and uses the resulting AAL2 access token for governance probes. Deleting the disposable auth identity removes its factor.
- A missing/404 admin-deactivation RPC is a cleanup failure, not success; the temporary identity is retained and certification is BLOCKED until deactivation is confirmed.
- No production mutation has been run. Certification still requires explicit `ENABLE_PRODUCTION_MUTATION_TESTS=1`.


### Native River Ways MFA enrollment and certification — 2026-12-29

- Platform-admin MFA has an authenticated setup route: roster members at AAL1 are redirected to `/riverways-admin/mfa`, where Supabase Auth TOTP is enrolled or challenged; the control plane opens only after the status RPC confirms AAL2.
- `riverways_admin_access_status()` returns only the signed-in caller's roster membership, MFA requirement and current assurance level; it does not expose the roster or another user's details.
- Production certification now enrolls and verifies a temporary native TOTP factor and uses the resulting AAL2 access token for governance probes. Deleting the disposable auth identity removes its factor.
- A missing/404 admin-deactivation RPC is a cleanup failure, not success; the temporary identity is retained and certification is BLOCKED until deactivation is confirmed.
- No production mutation has been run. Certification still requires explicit `ENABLE_PRODUCTION_MUTATION_TESTS=1`.


### Exact-head CI cancellation hardening — 2026-12-29

- Candidate head: `d89d48e3834e687db89bcd4c7bdadf8daafba4f8`, PR #1200, branch `fix/continuous-operationalization-ads-gate-20261229-r6`; open/draft/unmerged.
- Found a remaining cancellation defect in `.github/workflows/avenize-chain-verification.yml`: concurrency was grouped only by `github.ref` with `cancel-in-progress: true`. A later run on the same ref could cancel the security-invariants and fresh-migration evidence run.
- Corrected it to group by event plus exact PR head SHA (falling back to `github.sha`) and set `cancel-in-progress: false`. Commit: `d89d48e3834e687db89bcd4c7bdadf8daafba4f8`. Readback confirms the exact policy.
- The two other security cancellation defects were already corrected: ASAL-5 commit `c4c12a8fc6296a87695513a6111902e9bb4e4566`; 20-point launch security commit `d59493927fbe19f2c591f33e09494d203acea0c0`. CI, schema-drift, acquisition-readiness and operationalization workflows also already use exact event/SHA groups and `cancel-in-progress: false`.
- Fresh push and PR workflow suites were created for `d89d48e`. At first readback, CI, chain verification, ASAL-5, launch security, schema drift, acquisition readiness, brand constitution, performance and operationalization were queued/pending. No result is yet a pass/fail; earlier SHA results are not carried forward.
- Next order: (1) allow exact-head jobs to run and inspect each failed step; (2) fix source defects only and rerun on a new exact SHA; (3) independently validate production blockers (schema drift, export OPTIONS 405, Cloudflare challenge, Vercel quota); (4) complete provider transaction and consent evidence; (5) obtain independent review. PR remains draft; Ads Gate **NO-GO / NOT CERTIFIED**. No production migration, customer data change, payment, DNS change, security weakening, paid Vercel upgrade or production release.


## Payment webhook retry-safety correction — 2026-12-29

- **Active candidate:** PR #1200, branch `fix/continuous-operationalization-ads-gate-20261229-r6`; payment implementation head before this register update: `bda84335a40a2168ac1b9f4a7df699758bc3d666`.
- **Defect found by source review:** Paystack and Paddle webhook handlers read `payment_transactions` but ignored the Supabase query error. A transient database/network failure could therefore be misclassified as an unknown payment reference, marked ignored, and acknowledged with HTTP 200; the provider would not retry and a valid payment could remain unsettled.
- **Fix implemented:** Both handlers now return HTTP 500 when the ledger read errors, leaving the event retryable. A genuine no-row result remains an explicit ignored/unknown-reference outcome.
- **Regression guard:** `scripts/security/audit-payment-entrypoints.mjs` now fails if either webhook loses the explicit ledger-error check and retryable response.
- **Commits:** Paddle webhook `976fe9a`; Paystack webhook `675a1b9`; payment-entrypoint audit `bda8433`.
- **Verification boundary:** Source readback confirms both guards and both audit assertions on `bda8433`. Exact-head CI, migration replay, Edge Function typecheck and the payment-entrypoint audit have not yet completed; fresh push runs are queued/pending. Vercel reports the Free-plan daily deployment limit, so no Preview exists for this candidate. No production payment, data mutation, migration, deployment or release was performed.
- **Next priority:** Obtain exact-head CI and database/Edge Function results; fix only observed failures. Keep PR #1200 draft and Ads Gate NO-GO until the full evidence chain and independent review pass.


## Paystack transient verification retry correction — 2026-12-29

- **Candidate PR:** #1200, branch `fix/continuous-operationalization-ads-gate-20261229-r6`; implementation commits `93eb1381628024d66e45a95854d9e75fc946a64f` and regression guard `12ed30419523d7be7036a455aef9b080f808e85b`.
- **Defect found:** the Paystack webhook treated an unsuccessful/temporarily unavailable verification API response as a failed payment and returned HTTP 409. That could permanently stop webhook retries while the provider's verification service was temporarily unhealthy or not yet consistent with a signed `charge.success` event.
- **Fix implemented:** non-2xx, malformed, or unsuccessful Paystack verification responses now return HTTP 502; a signed `charge.success` event not yet confirmed as successful returns HTTP 503. Neither path mutates the payment ledger or marks the webhook event complete. Permanent amount/currency mismatches remain rejected separately.
- **Regression guard:** payment entrypoint audit asserts the transient verification retry response remains present.
- **Verification boundary:** source changes committed; exact-head Actions runs are not present for the latest SHA, and Vercel remains blocked by the Free-plan build-rate limit. This is implementation plus source-level guard only, not CI/runtime certification. No production payment, database mutation, deployment or release was performed.

- **Regression-guard follow-through:** corrected the audit expression to match the actual HTTP 503 response shape; final audit assertion commit `8b582648241d24099d50e84cfb83edf91f0b2b72`. This assertion still requires the exact-head CI run to execute before it can be counted as passed.


## Ads Gate continuation — Paystack webhook persistence retry hardening (2026-12-29)

- Candidate: PR #1200, branch `fix/continuous-operationalization-ads-gate-20261229-r6`; implementation commit `872dd7c0f32f5487e0da488e1287b2e60966239f`; payment audit assertion commit `d28de09e21d75dde08ad1a0850b1129ee844ef31`.
- Source defect found during exact-head review: Paystack `charge.failed` handling ignored errors when persisting the failed ledger state, and the webhook-event `finish` helper ignored errors when recording processing outcomes. This could acknowledge a delivery even though the ledger/event state had not been durably recorded.
- Fix: check the failed-ledger update result and return HTTP 500 on failure; make webhook outcome persistence return its database error and return HTTP 500 for unknown-reference, failed-event, and mismatch outcome-write failures. Provider retries can then redeliver instead of receiving a false acknowledgement.
- Added a static payment-entrypoint audit assertion requiring both retryable persistence guards.
- Exact-head source readback on `d28de09e21d75dde08ad1a0850b1129ee844ef31` confirms all three source guards and the audit assertion are present. This is source-level verification only; no local execution or CI pass is claimed.
- Fresh exact-head CI, operationalization, Brand Constitution, UX, feature completeness, agent harness and control-plane runs have been created; at readback they were queued/pending. Await their conclusions before considering this remediation verified.
- PR #1200 remains open, draft and unmerged. No production payment, database migration, customer data, secrets, DNS, paid Vercel upgrade or production release was performed. Ads Gate remains NO-GO / NOT CERTIFIED.


## Ads Gate continuation — provider failure-persistence hardening (2026-12-29)

- Candidate: PR #1200, branch `fix/continuous-operationalization-ads-gate-20261229-r6`; current source head before this register update: `c452cd567145022214511b7f2dae97a5debe2bd4`.
- Paddle webhook: changed the event-outcome persistence helper to check the database update result and throw on failure. This causes the Edge Function request to fail rather than acknowledge a delivery whose processing outcome was not durably recorded. Applies to all existing awaited `finish(...)` paths.
- Paystack browser verification: checks failed-ledger update errors and returns HTTP 500 instead of returning a normal provider status after a failed persistence operation.
- Paystack manual reconciliation: checks failed-ledger update errors and records the item as an error rather than reporting it as failed when the database update did not persist.
- Regression assertions added to `scripts/security/audit-payment-entrypoints.mjs` for all three paths.
- Commits: Paddle webhook `3698f73`; Paystack verify and manual reconciliation fixes `3698f73` (same grouped update); audit assertions `c452cd5`. Exact-head source readback on `c452cd567145022214511b7f2dae97a5debe2bd4` confirms all six source/audit guards. No local execution or CI pass is claimed.
- Previous fresh workflow suite belongs to the earlier candidate and must not be reused. Await the new exact-head workflow runs after this commit.
- PR #1200 remains open/draft/unmerged. No production payment, production migration, customer data, secret, DNS, paid Vercel upgrade or production release was performed. Ads Gate remains NO-GO / NOT CERTIFIED.


## Ads Gate continuation — migration replay failure remediation (2026-12-29)

- Candidate: PR #1200, branch `fix/continuous-operationalization-ads-gate-20261229-r6`; observed failing workflow candidate `708af8f520d03dbd2c4d20aa43cc9727ec7c5a1b`; remediation commit `87ae9e2e8d032cbd4e5fe84020b488ea6fae2a89`.
- Exact-head CI on the earlier candidate exposed 3 migration replay failures out of 484: (1) the staff identity scope migration called an ambiguous `is_riverways_admin()` overload; (2) the MFA/control-plane bridge attempted a `CREATE OR REPLACE` that changed an existing function's parameter defaults; (3) the subsequent service-role RPC guard verification failed because the control-plane function had not been replaced with the caller-JWT-role implementation after the prior migration error.
- Source comparison confirmed the first issue was already corrected on the newer branch state: `is_platform_admin()` resolves the UUID and zero-argument overloads dynamically. The earlier failing workflow was on a stale migration blob and is not a current-head result.
- Fix committed: `87ae9e2` now explicitly drops only `public.control_plane_set_riverways_admin(uuid, boolean)` before recreating the same SECURITY DEFINER function signature, then reapplies the restricted service_role EXECUTE grant. This avoids PostgreSQL's inability to remove/reshape existing input-parameter defaults via CREATE OR REPLACE. No CASCADE, customer data, or production mutation is involved.
- Exact source readback confirms the DROP + CREATE change. The service-role guard migration itself remains unchanged; its function-body assertion is expected to evaluate against the corrected definition once the timestamped MFA bridge applies successfully.
- CI/operationalization on `87ae9e2` were requested by the branch update; the workflow API readback has not yet returned a stable exact-head result. Do not count any prior-head checks as current-head passes. The Vercel READY Preview is for older commit `708af8f`, not `87ae9e2`; it is useful for smoke-testing that artifact only, not evidence for the current candidate.
- Earlier exact-head CI on `708af8f`: 11 CI jobs passed, but `Migrations Apply Clean` failed; Build and E2E were skipped. Schema Drift Check passed. Acquisition Readiness reported 11 PASS, 3 BLOCKED, 6 NOTE and remained NO-GO because live Cloudflare HTTP verification, a real production payment lifecycle, and exact-head CI success were still unproven.
- PR #1200 remains open/draft/unmerged. No production migration, payment, customer-data change, security weakening, DNS change, paid Vercel upgrade or production release was performed. Ads Gate remains NO-GO / NOT CERTIFIED.


## Migration failure root-cause correction and minimal DDL follow-through — 2026-12-29

- Re-read the original failed migration job log (`52530083417`, job `162520982015`) rather than relying on the earlier summary. It confirms:
  1. The staff scope guard's earlier direct zero-argument call was ambiguous because the legacy UUID overload still had a default argument.
  2. The MFA bridge's earlier `CREATE OR REPLACE is_riverways_admin(uuid)` could not remove that default; PostgreSQL explicitly advised dropping the UUID overload first.
  3. The final service-role claim assertion failed as a downstream consequence because the preceding MFA bridge had not applied, leaving the old control-plane function body in place.
- Current branch source already contains the appropriate narrow corrections for the first two root causes: exact dynamic dispatch in `is_platform_admin()`, and `DROP FUNCTION IF EXISTS public.is_riverways_admin(uuid)` followed by recreation without a default. The third assertion should therefore be re-evaluated after the timestamped bridge succeeds; it is not evidence of an independent defect yet.
- Follow-through correction: the first remediation attempt also dropped/recreated `control_plane_set_riverways_admin(uuid, boolean)`. The original log does not identify that function as the source of the parameter-default error. To minimize DDL and preserve any database dependencies/ACL continuity, commit `541bb9b5fdcb9da4f0afa7cb49571d1a39c3a2e3` restores `CREATE OR REPLACE` for that unchanged control-plane signature. The UUID `is_riverways_admin` overload remains the only function explicitly dropped/recreated.
- Commit `87ae9e2` therefore must not be described as the definitive root-cause fix by itself; the minimal current candidate includes both the existing scoped overload corrections and the follow-through `541bb9b`.
- Current candidate must receive a fresh exact-head migration replay. Earlier failure logs are diagnostic evidence only; queued runs from prior SHAs are not passes for the current candidate.
- No production database changes or customer-data mutations were made. PR #1200 remains draft/unmerged; Ads Gate remains NO-GO / NOT CERTIFIED.


## Exact workflow queue and deployment status readback — 2026-12-29

- PR #1200 current branch head is `a9171f075c7bd8ad92ccd67744235691fc6c16c4` (register-only update); latest code-bearing candidate remains `87ae9e2e8d032cbd4e5fe84020b488ea6fae2a89`.
- GitHub Actions runs created for the code-bearing candidate: CI `52542045966` (15 jobs queued), Schema Drift Check `52542046138` (7 jobs queued), Operationalization `52542046018` (1 job queued). These jobs show runner_id=0, no runner assignment and no steps yet; this is a queue/runner-start blocker, not a test result. Do not call these checks passed or failed.
- Agent Harness, Standalone Feature Completeness, Brand Constitution and UX runs in the same suite were cancelled; they are not passes.
- Cloudflare Workers and Pages check suite for `87ae9e2` completed failure. This is the configured `npx wrangler preview` integration check; previous read-only build inventory showed stopped/skipped with no build logs and no production deployment. Do not conflate it with production Worker deployment.
- Vercel status on current PR head `a9171f0` is failure: “Deployment rate limited — retry in 24 hours.” This is the Free-plan daily deployment quota. No paid upgrade was attempted; no Preview exists for the current candidate. Keep the earlier READY Preview labelled as an older SHA only.
- Source review of the MFA bridge confirms the recreated control-plane RPC checks the request JWT role for `service_role`, accepts only disposable certification identities, prevents replacing existing River Ways administrators, and grants EXECUTE only to service_role. The zero-argument MFA-aware admin authority remains separate; the UUID compatibility overload rejects IDs other than `auth.uid()` and delegates to that authority.
- Current verification boundary: migration fix is committed and source-read back; migration replay is still unverified because Actions jobs have not started. No production migration, customer-data change, payment, DNS change, security weakening, paid plan upgrade or release was performed. PR remains draft/unmerged; Ads Gate NO-GO / NOT CERTIFIED.


## Current candidate source validation and exact-head queue — 2026-12-29

- Current PR #1200 head: `9927c0d84d174f1458ce41e641b037c6a7270900`; latest code-bearing correction: `541bb9b5fdcb9da4f0afa7cb49571d1a39c3a2e3` (the head after it is register-only documentation commit `9927c0d84d174f1458ce41e641b037c6a7270900)).
- Independent source readback against current head completed with 7/7 focused static assertions:
  - the staff scope guard dynamically selects the exact UUID or zero-argument River Ways admin overload;
  - only the legacy UUID compatibility overload is dropped/recreated, without a default;
  - the control-plane RPC retains its existing signature and now checks the request JWT role;
  - the final service-role claim guard verifies JWT-role checks and rejects legacy `current_user` authorization patterns;
  - service-role EXECUTE grants are explicitly verified.
- Important precision: this is static source verification, not PostgreSQL execution. The exact-head database migration replay remains pending.
- Current exact-head CI run: `52542870169`; all 15 jobs were queued at readback, including `Migrations Apply Clean` job `162564905643`. Operationalization run `52542870040` was queued. Brand Constitution, UX, Agent Harness and Standalone Feature Registry jobs were also queued. No pass is claimed.
- Current-head Vercel status: Free-plan deployment quota failure (“retry in 24 hours”); no paid upgrade and no current-head Preview. Current-head Cloudflare integration check suite is failed; this is a separate preview/build integration check and does not evidence a production deployment. Do not change production Cloudflare security or DNS to clear it.
- The source changes are minimal: the staff-scope dynamic overload resolution and UUID compatibility overload removal are the fixes for the first two original migration errors; the final claim-guard failure is expected to clear only if the MFA bridge applies successfully. If replay still fails, diagnose the new exact error before changing SQL.
- PR #1200 remains open/draft/unmerged. No production migration, customer data mutation, payment, DNS change, security weakening, paid Vercel upgrade or production release. Ads Gate remains NO-GO / NOT CERTIFIED.
