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

## Building Avenize — Lessons 2 continuation (2026-12-29)

- Active implementation PR: [#1203 — atomic approval decisions](https://github.com/River-Ways/fabric/pull/1203), branch `lessons2/approval-event-workflow-integration-20261229-r2`, exact head `024ba8b2f02598e357587edf76e645a14b99e849` at this register snapshot; based on integration `666ad9bbba6c1fe3f17b78e4c80caa97fac40fed`, compare 8 ahead / 0 behind.
- Source audit identified a real active-path integrity gap in `src/pages/Approvals.tsx`: approve and reject used separate browser requests for the audit action and canonical status update. Partial failure could split business state from its audit trail. The page now calls a single authenticated `decide_approval` RPC; the database locks the canonical `approvals` row, resolves actor from `auth.uid()`, checks business membership and existing approval enforcement, then inserts `approval_actions` and updates status/step in one transaction.
- The RPC migration is ordered after existing final-order security closures so later generic guard migrations cannot overwrite its grants or body. Existing final approval enforcement trigger remains the final-status backstop.
- Added frontend source-contract coverage and `tests/database/48_atomic_approval_decision_contract.sql`; wired the database contract test into canonical CI. The SQL test currently verifies function security/grants and required contract clauses. It is not a substitute for authenticated runtime journey fixtures.
- Recovered the seven Lessons 2 capability streams in `docs/operations/AVENIZE_LESSONS2_IMPLEMENTATION_WORKFILE_2026-12-29.md`: workflow/approval integration, event reliability, resource authorization, connected intelligence, module contracts, governed AI actions and cross-module journeys.
- Source readback confirms the Approvals page no longer directly updates `approval_requests` or inserts `approval_actions`; RPC source includes actor resolution, row locking, tenant/authority checks and both writes. This is source-level verification only.
- Exact-head GitHub workflows for the PR were queued at readback (CI, schema drift, Brand Constitution, performance and Cloudflare preview). Vercel status reports the existing Free/Hobby daily deployment quota failure; no paid upgrade was attempted. No automated test is yet recorded as passed for this candidate.
- PR #1203 is open/draft and mergeable. Do not merge until exact-head migration replay, SQL/runtime approval tests, frontend tests, typecheck/lint/build, generated contract/RPC manifest reconciliation and independent review pass.
- No production migration, customer-data mutation, live approval decision, payment, secret, DNS change, paid Vercel upgrade or production release. Production remains **NO-GO**.


### Lessons 2 exact-head correction — 2026-12-29
- The master-register refresh advanced PR #1203 from code head `024ba8b2f02598e357587edf76e645a14b99e849` to documentation head `bafceafbed8b716e5d9dd076fa95e17ac05a6fcb`; no runtime code changed in that register-only commit.
- Current compare against integration `666ad9bbba6c1fe3f17b78e4c80caa97fac40fed`: 9 ahead / 0 behind.
- No Actions workflow runs were returned for the register-only head at the latest readback. Combined status shows Vercel Free/Hobby daily deployment quota failure only; no build/test pass is claimed. Re-run exact-head CI after workflow allocation is available.
- PR #1203 remains open/draft. Keep merge and release blocked pending exact-head checks, generated contract/RPC manifest refresh, runtime approval journeys and independent review.


### Approval integrity hardening — 2026-12-29
- Active branch head at this update: `8d09aafb89f424be3b2715fc1df32ea663ba5f64`; PR #1203 compare against integration `666ad9bbba6c1fe3f17b78e4c80caa97fac40fed` is 17 ahead / 0 behind. PR remains open and draft.
- Rejection no longer calls the approval-only `enforce_approval` path. It checks established approval authority using `can_approve`, then evaluates separation-of-duties using the actual `reject` action.
- Actor resolution now fails closed if the authenticated user has zero or multiple active staff identities in the target business; the staff ID is derived server-side.
- The post-approval `start_approval_protocol` entry point is hardened: the initiator must equal the authenticated active staff identity, and the approval must already be approved in the same business. Anonymous/public execution is revoked; authenticated execution is retained.
- Approvals page read paths now inspect resolved Supabase errors and display a visible retry state rather than silently rendering an empty queue.
- Database contract regression asserts action-specific rejection controls and authenticated protocol initiator/grant contract. This remains static contract coverage, not a runtime authenticated approval journey.
- Exact-head Actions runs for `8d09aafb...` were queued: CI, schema drift, brand constitution, launch performance and Cloudflare PR Preview. No results had completed at readback. Vercel Free/Hobby status remains failed due the build-rate quota. No paid upgrade.
- Remaining before certification: migration replay, execution of SQL contract tests, runtime positive/negative approval journeys (including concurrency and cross-tenant rejection), frontend tests, typecheck/lint/build, generated RPC/contract manifest reconciliation, and independent review. No pass or certification is claimed.
- Production remains **NO-GO**; no production database mutation, customer data, live approval, payment, secret, DNS or release action was performed.


### Runtime approval journey coverage added — 2026-12-29
- Added `tests/database/49_atomic_approval_decision_runtime.sql` and wired it into CI after the privilege/source-contract test. The isolated rollback-only fixture covers final approve, reject, two-step progression, cross-tenant denial, forged protocol initiator denial, and rollback of both action + status when the final approval trigger blocks insufficient authority.
- Normalized null/zero step values in the RPC before step comparisons and made a null action fail explicitly.
- Added a frontend regression for visible/retryable approval queue read failures. Static contract literal corrected to valid SQL string quoting.
- Exact branch head at this record: `c044206fa553c462bcba313dabc77cd77dc09eed`; compare is 25 ahead / 0 behind. GitHub returned no Actions runs for this exact head at readback; combined status shows Vercel Free/Hobby build-rate quota failure only. The runtime SQL file is implemented and wired, not yet executed.
- Still open: fresh migration replay and CI execution; runtime test correction from actual runner output; true two-session concurrency test; frontend tests, typecheck, lint, build, generated RPC/contract manifest refresh and independent review. Production remains NO-GO.


### Concurrent decision race coverage — 2026-12-29
- Added `tests/database/50_atomic_approval_decision_concurrency.sh` and wired it into the database CI job. It creates isolated test fixtures, holds session A's transaction after the decision RPC acquires the row lock, starts session B against the same approval, and asserts B observes the non-pending state while exactly one audit action/status transition commits.
- This is an authored two-session regression, not yet executed. The CI run observed on candidate `2aae325f...` passed Brand Constitution, UI/UX Constitution, Schema Drift Check and Shadowed Columns; its CI/migration jobs were still queued. Subsequent concurrency test + workflow changes advanced the head to `0116d98162588baa0edb6c6e4609e388e8244f82`, so those earlier passes are not exact-head evidence for the latest candidate.
- Latest compare at this update: 31 ahead / 0 behind. No Actions runs were yet returned for `0116d981...`; Vercel status still reports the Free/Hobby build-rate quota failure. No upgrade.
- Next gate: obtain exact-head CI/migration execution; fix any real runner failures; then complete generated production-contract/RPC manifest reconciliation and independent review. Production remains NO-GO.


### Generated contract reconciliation blocker — 2026-12-29
- Schema Drift workflow run `52508500389` on candidate `2aae325f8faeb6441d36696cc51ad560e158ca6e` completed `schema-drift`, `dead-ui`, `shadowed-columns`, `design-constitution` and `pricing-constitution` successfully; `contract-manifest` failed at the generated-artifact committed check. Generator coverage itself passed and identified the new `decide_approval` RPC.
- Generator output changes the production contract and schema/RPC/trigger manifests. Reviewed deltas include the new `decide_approval` RPC, `start_approval_protocol` now defined by the final-order hardening migration, and `approval_actions` no longer marked frontend-referenced because the UI now writes only through the RPC. RPC manifest also contains 40 existing security-sensitive classification flips (mostly generic helper/trigger functions, plus several upgrades to sensitive); these require explicit review before generated artifacts are committed.
- No generated JSON was hand-edited or committed. The CI artifact was downloaded for inspection; its generated outputs are available for review, but the full manifest reconciliation is still open. Do not waive the deterministic generator gate.
- The migration-test job was rerun after cancellation and is queued; the main CI and exact latest-head checks remain pending/cancelled/queued. Vercel Free/Hobby quota failure remains separate from code validation.
- Latest branch remains a draft candidate; no merge or production action. Production remains NO-GO.

### Ads Readiness runner-label regression — 2026-12-29

- `6dd46d2650ecffccbe00d9ed0ed054a4b8cc12ef` — replaced brittle literal `runs-on` substring checks in `scripts/ads-readiness-gate.mjs` with exact label-membership parsing via `scripts/lib/runner-targets.mjs`. The gate now correctly recognizes additional runner labels such as `Windows` and `X64`, while still rejecting a missing or merely similar `avenize-free` label.
- `1a0ed70e2c056077549c7e8f55529fd5a8d8aa21` — added the shared parser, supporting scalar and flow-sequence runner declarations, quoted labels and case-insensitive GitHub label matching.
- `3acb0abf576fe4b35907685e6dab15f9146d6750` — kept the helper import with the module imports.
- `6872762910f55508261eb44e8314aff9c81733fd` — added five Vitest regression cases covering self-hosted membership, hosted scalar equality, substring/missing-label negative controls, quoted/case-insensitive labels and malformed input.
- GitHub readback confirms all three files contain the intended changes. The exact-head Actions lookup returned no workflow runs for `6872762910f55508261eb44e8314aff9c81733`; test execution is therefore **pending**, not passed. This repairs a source-gate false negative without changing the gate's fail-closed intent or claiming the dedicated runner is online.
- No production deployment, migration, payment, customer-data, DNS, secret or billing action was performed. Ads Gate remains **NO-GO** pending exact-head CI, isolated Preview/browser/network evidence, GTM container verification, provider-backed payment/revenue proof and independent review.


### Exact-head workflow allocation checkpoint — 2026-12-29

- The PR workflow suite has now appeared for the updated master integration head containing the runner-label remediation and register update `3318885f706def29d8fe300ae072f31f8093092c`. Key run IDs: CI `52533765040`; Acquisition Readiness `52533765147`; Launch Security `52533765330`; Chain Verification `52533764960`; Schema Drift `52533765284`; Free Adversarial Security Battery `52533765174`.
- At the latest job poll, all executable jobs in these runs remained **queued** with no completed steps. Nuclei and OWASP ZAP were **skipped**, not passed. No exact-head unit/Vitest, typecheck, lint, migration replay, security scan or acquisition result is available yet.
- This supersedes the earlier immediate lookup that returned no workflow runs; the workflow suite was subsequently created. Queued jobs are still not verification evidence. If runner allocation remains unavailable, diagnose the Actions quota/runner state rather than bypassing or relabelling checks.


### Lessons 2 exact-head continuation — 2026-12-29 (latest checkpoint)

- PR #1203 remains open/draft. Current base `7084aaa5b8297f549c6fae87afef2e10d0903a7a`; code/artifact head before this register-only update: `6ddd9f6f6bc8bce2098047d71aa0ab962ca9ed63`, 106 commits ahead / 0 behind.
- Corrected the psql runtime directive and the separate concurrency shell escape. The concurrency harness now contains a single backslash before the psql shell command that creates the row-lock-held marker. This is a source fix only; the two-session race has not run yet.
- Tightened the contract generator to exact operation names, avoiding broad generic classification terms. Reconciled the 11 test-driven security classifications in `production_contract.json` and `rpc-manifest.json`; all 11 are marked security-sensitive, and all 11 are non-repairable in the production contract. This targeted reconciliation is not a substitute for running the canonical generators and requiring deterministic no-diff.
- Current exact-head Actions runs: CI `52534696224`; Schema Drift `52534696260`; Brand Constitution `52534696256`; Performance `52534696283`; Cloudflare PR Preview `52534696393`. At latest poll, all executable jobs were queued. Preview and cleanup jobs were skipped because Preview is disabled. No test or build is yet recorded as passed on this head.
- Next critical order: (1) migration-test + runtime approval SQL; (2) concurrency harness; (3) contract-manifest deterministic generation and full artifact diff; (4) Python security/manifest tests; (5) Type Check, Unit Tests, Lint, UX and Performance; (6) independent authorization/transaction review. Fix source failures rather than weakening checks.
- No production migration, customer-data change, live approval, payment, secret, DNS, paid Vercel upgrade or production release. Production remains **NO-GO**.

### Runner-target parser hardening — 2026-12-29

- `7439a559823dd0b14f6dbd7224bd48bfd68ee5e0` introduced support for scalar, flow-sequence and YAML block-sequence `runs-on` declarations, including inline comments and quoted labels.
- `58ff3942a3ff0b509d309768435637b37672e5dc` corrected parser escaping after GitHub readback exposed that the first generated revision had over-escaped regular-expression tokens. The corrected source was read back from GitHub before continuing.
- `b2afd1dc84411b5e5cfd58f914b738a28b160287` expanded Vitest regression coverage for block sequences, inline comments and quoted values containing commas.
- Local Node smoke validation of the corrected parser passed **9/9** cases. This is a targeted runtime smoke test, not a repository Vitest run; the new Vitest suite still requires exact-head CI execution.
- The previously observed workflow suite belonged to `7084aaa5b8297f549c6fae87afef2e10d0903a7a`; it cannot certify these later commits. At that prior head, CI jobs remained queued and Nuclei/OWASP ZAP were skipped. New exact-head checks are required for the current source.
- No changes to production, customer data, migrations, payment providers, DNS, secrets, hosting plans or billing were made. Ads Gate remains **NO-GO**.

### Exact-head CI allocation refresh — 2026-12-29

- The corrected parser, regression tests and register are present at master integration head `24482f7c2d627d88f051b3a7172494f2d47c84a2`.
- A subsequent GitHub Actions lookup did return the exact-head PR workflow suite (run IDs include CI `52535661878`, Operationalization `52535661967`, Free Adversarial Security Battery `52535661819`, Acquisition Readiness `52535661890`, Chain Verification `52535661854`, Free Security Certification `52535661926`, and Schema Drift `52535661795`).
- Job polling found all executable jobs still **queued**. Nuclei and OWASP ZAP are **skipped**. No exact-head TypeScript, lint, Vitest, migration, Semgrep, secret-scan or acquisition result is available. This is not a pass or fail and does not by itself prove the cause of the queue.
- Combined commit status also reports **Vercel – fabric: failure**, target `https://vercel.com/apped2?upgradeToPro=build-rate-limit`. This remains a Preview build-rate-limit blocker; no paid plan upgrade is authorized.
- Next action: preserve the fail-closed checks and wait for/restore legitimate runner allocation; do not reduce security coverage, falsify check results, or treat skipped scans as passes. Re-run the complete exact-head suite after this register update and use only the resulting commit's evidence.
- Ads Gate and release remain **NO-GO**. No production action or billing change.

### Exact-head security and contract remediation — 2026-12-29

- CI run `52535769967` (merge candidate for PR head `0f8cbb86b6ec428cf4f7890885d4507163daddc4`) completed the fresh PostgreSQL migration chain and all included RLS/security suites successfully: cross-module migration replay, RLS attack suite, public-booking anonymous lockdown, money-table write lockdown, payment E2E closeout contract, own-account security-event isolation, trigger field resolution, checkout rate-limit trigger, and canonical notification route.
- The same run's Security Invariants job failed at the infrastructure scanner because `tests/security/test_historical_secret_scan.py` contained contiguous synthetic credential-shaped test fixtures. Rewrote those fixtures as concatenated string fragments in `3fbb929d` and `ce6f0a45`; GitHub readback confirms no remaining current-file matches for the scanner's AWS/GitHub/Stripe token patterns. This source correction still requires Python tests and a new exact-head security scan.
- Operationalization run `52535770087`: typecheck, lint, production build, and full unit suite passed (153 files / 1,419 tests). It correctly failed its generated-artifact guard rather than writing to the contributor branch. Its attached patch was reviewed. It proposed downgrading numerous previously security-sensitive RPCs to repairable; this is unsafe to accept automatically. It also surfaced 41 additional trigger-manifest entries (count 255 -> 296) and many conservative sensitivity reclassifications.
- Corrected the contract generator in `1ad25c64`: previously reviewed `security_sensitive=true` or `repairable=false` classifications are now monotonic and cannot be downgraded by heuristic regeneration. Added regression coverage in `f2bdcce6`. No generated manifests were blindly committed; the generator and test require exact-head CI, then the remaining generated diff must be reviewed before accepting.
- ASAL-5 run `52535770030`: static ASAL gate, typecheck, lint, seven ASAL contract tests, and production dependency audit passed (0 production dependency vulnerabilities). Its production security probe correctly returned **BLOCKED**, not PASS: Cloudflare Managed Challenge returned HTTP 403 on `https://avenize.com/`, `https://avenize.com/security`, and `https://app.avenize.com/app`. The job remains non-green; do not bypass the challenge or relabel blocked evidence as a pass.
- Acquisition readiness run `52535770089` reports 11 PASS, 3 BLOCKED, 6 NOTE and decision **NO-GO: EXTERNAL EVIDENCE REQUIRED**. The three blockers are live Cloudflare HTTP verification, real production payment lifecycle/revenue attribution, and exact-head GitHub Actions success. This is the intended fail-closed outcome.
- The latest source/test commits are `3fbb929d`, `ce6f0a45`, `1ad25c64`, and `f2bdcce6`. The register update will create a new head; all checks must be evaluated against that resulting head. No production changes, live payment, DNS change, secrets change, or paid Vercel upgrade was performed. PR remains draft and Ads Gate remains **NO-GO**.

### P0 tenant authorization correction ported to master integration — 2026-12-29

- Ported the null-role JWT correction from PR #1206 onto the current master integration branch without merging the divergent PR.
- New append-only migration commit: `f2f6b6307b9a5b63c7a9a05ea2565e7e71f20737`. Its 92-character z-prefix sorts after the existing 80-z final migration, so it becomes the last migration in lexical replay order. It replaces the final `public.link_entities` definition and uses `COALESCE(v_claims->>'role' = 'service_role', false)`; an absent JWT role can no longer turn the membership guard into SQL NULL and skip it. It retains empty-claims internal callers, explicit service_role callers, active-staff membership for other non-empty claims, and PUBLIC/anon EXECUTE revocation with effective-privilege assertions.
- Expanded `tests/database/16_cross_module_journeys.sql` in commit `17a29cf250af1bf5a46f06b4de7103c6e613ea6f`: seed the audit actor in auth.users; directly test explicit service_role graph writes, subject-only target-business member writes, inactive-member denial, anonymous denial, and the original subject-only non-member denial. The internal no-JWT positive control remains.
- Added a transaction-scoped `platform.riverways_admins` fixture to `tests/database/18_service_role_rpc_claim_guards.sql` in commit `9f4941e9565a5bbeaee2ab7fdf0c0483354afa46`; no live River Ways platform roster is required or modified by the test.
- Source readback confirms the null-safe discriminator, new last-order migration, inactive-member and subject-only test assertions, and test-only platform fixture. The current branch is at `9f4941e9565a5bbeaee2ab7fdf0c0483354afa46`.
- Exact-head workflows have been created for that SHA (including CI, Schema Drift, Chain Verification, ASAL-5, Launch Security, Free Security Certification, CodeQL, and Acquisition Readiness), but jobs were still queued at the latest poll. No migration replay or test result is claimed for this new head yet.
- PR #1206 remains open/draft and divergent (13 ahead / 17 behind at the last compare). The specific authorization correction is now ported to master; continue reconciling its remaining test/generator changes selectively. Do not merge the PR wholesale.
- No production migration, ACL change, customer data mutation, payment, DNS, secret, production deployment, or paid-plan upgrade was performed. Ads Gate and release remain **NO-GO**.

### Exact-head queue and branch-divergence refresh — 2026-12-29 14:09 UTC

- The source branch has advanced to `e51da4b17d2d8a117b1f257f6f45e2d7673f7fb8` after the authorization migration, expanded database tests, test fixture and register update.
- GitHub created a new exact-head suite for `e51da4b`: CI `52538099081`, Schema Drift `52538099257`, Chain Verification `52538099332`, ASAL-5 `52538099481`, Launch Security `52538099060`, Free Security Certification `52538099193`, Acquisition Readiness `52538099492`, Operationalization `52538099158`, and related checks. All executable jobs were still queued/pending at the latest poll; none is a pass or fail yet.
- Current branch comparison refresh against integration head `e51da4b`: PR #1206 is 13 commits ahead / 21 behind (merge base `285baa304874f74de90a18d2432247dea0716846`); PR #1200 is 190 ahead / 21 behind on the same merge base. These branches remain divergent. The specific #1206 null-role correction has been ported; do not wholesale merge either PR.
- A repository-wide Actions inventory showed nine workflows still in progress on other candidate branches while the new integration suite remained queued. This is evidence of concurrent workflow activity, not proof of a specific GitHub runner-capacity root cause. Preserve those branches/runs; do not cancel or weaken checks to force green.
- Ads Gate remains **NO-GO** until exact-head migration replay, expanded Journey 8, Python/security/manifest tests, generated-artifact review, production security inspection, live payment lifecycle evidence and independent review complete.


### Lessons 2 — approval/event reliability continuation — 2026-12-29

- Active PR: #1203, branch `lessons2/approval-event-workflow-integration-20261229-r2`. Latest code correction added a forward-only migration to fix a retry-worker lock-order inversion.
- Defect: retry worker previously took a `business_events` row lock before the per-event advisory lock; direct dispatch takes the advisory lock before its row update. Concurrent worker/direct dispatch could deadlock.
- Correction: lock-free candidate discovery, then advisory lock, row lock, and due/error/dead-letter revalidation before calling the canonical processor. Added Python CI source-regression checks for ordering and revalidation.
- Commits: `5cffdcc1` migration; `bf0a1588` test; `3e98f63f` matcher correction. Exact head and Actions results must be refreshed after this register commit.
- Status: **implemented; not yet runtime verified**. Required: exact-head CI/migration replay, true concurrent worker-vs-direct-dispatch regression, Journey 4, approval runtime, two-session decision concurrency, deterministic contract generation, independent security review.
- Production remains **NO-GO**. Do not merge, migrate production, alter customer data, or release on source review alone.

### Lessons 2 exact-head remediation checkpoint — 2026-12-29 14:25 UTC
- Active PR: [#1203 — atomic approval decisions](https://github.com/River-Ways/fabric/pull/1203), branch `lessons2/approval-event-workflow-integration-20261229-r2`, head `8a32f93144d48ae62c5aaa96b7a186b5a9d643eb`; integration base `12e92e7dc59eee3c5d2feac4753314ff7391b309`; compare **132 ahead / 0 behind**. PR remains open and draft; GitHub reports mergeable, with required checks still unstable/pending.
- Implemented: `decide_approval` is the single authenticated decision boundary. It locks the canonical approval row, derives the actor from `auth.uid()`, fails closed on zero/ambiguous active staff identity, checks tenant membership and approval authority, records the action and status transition in one transaction, and emits the durable approval event. The Approvals UI no longer performs a second protocol-start write; it reports follow-up failures as queued for retry.
- Implemented: final approval events start the action protocol through a service-internal, idempotent handler. The authenticated wrapper checks the actor and approved state; the internal starter and event handler are not API-callable. Runtime SQL coverage includes final approve/reject, multi-step progression, cross-tenant denial, forged initiator denial, rollback of both writes, and protocol idempotency.
- Implemented: approval lifecycle events use transaction-scoped logical-emitter idempotency plus a separate per-event dispatch lock. Failures are recorded; the service-role worker retries approval lifecycle events with 5/10/20-minute backoff and dead-letters after three failed retries. pg_cron scheduling is optional; the worker remains service-role callable if pg_cron is unavailable.
- Implemented: concurrent emitter and dispatcher regression harnesses, bounded retry/recovery/dead-letter journeys, and a two-session approval race harness. The race harness now requires session B to be observed waiting on session A's row lock; a later serial failure cannot pass as concurrency evidence. Test cleanup removes protocol, freshness, event and audit fixtures.
- Implemented: appended a final-order, forward-only `link_entities` guard migration. Root cause in the earlier guard was SQL three-valued logic: a subject-only JWT made the comparison to `service_role` evaluate to NULL, skipping the membership branch. The final migration coalesces the service-role check to false and tests no-JWT, explicit service-role, anonymous, member, inactive-member and subject-only non-member contexts. Existing earlier migration content was restored unchanged to preserve migration history.
- Corrected the optional pg_cron contract test to use dynamic SQL, so an absent `cron.job` relation is not parsed as a hard dependency. Corrected the historical-secret negative-control fixture using split fragments and the exact reviewed exception value; the scanner itself was not weakened.
- Generated contract artifacts were reconciled for the new approval/retry functions and indexes, and provenance was updated for the final `link_entities` and event-emitter definitions. The generator now retains prior security-sensitive classifications and scans migration history so an earlier SECURITY DEFINER overload cannot be hidden by a later definition. **Deterministic generator/no-diff validation remains pending**; do not certify the manifests until the canonical job passes.
- Earlier candidate `7a0d0248...` exposed four actionable failures: the cross-tenant subject-only JWT path, static `cron.job` relation parsing, a malformed historical-secret fixture, and generated contract-manifest drift. Source/test corrections are now on the current branch, but those earlier results are not passes for this head.
- Exact-head workflows on `8a32f931...`: CI `52540849750`; Schema Drift `52540849670`; Brand Constitution `52540849715`; Launch Performance `52540849692`; Cloudflare PR Preview `52540849742`. At latest poll, executable jobs were queued: migration apply/clean `162557974817`, Python security/manifest `162557974750`, migration-test `162557970809`, contract-manifest `162557971399`, plus typecheck, lint, unit, UX and design gates. No pass is claimed on this head.
- Vercel status remains failed by the Free/Hobby daily build-rate limit. No paid upgrade was attempted. Cloudflare preview/cleanup are skipped because preview is disabled. No preview or production deployment is claimed.
- Next order: (1) exact-head migration apply and cross-module Journey 8; (2) approval runtime and true two-session concurrency; (3) Python security/manifest tests and deterministic generated-artifact diff; (4) typecheck, lint, unit, UI/UX and performance gates; (5) independent authorization/transaction review. Fix source failures only; do not weaken gates.
- No production migration, customer-data mutation, live approval, payment, secret disclosure, DNS change, paid Vercel upgrade or production release. Production remains **NO-GO**.


### Lessons 2 — latest exact-head implementation update — 2026-12-29 14:40 UTC

- Active PR #1203 remains open/draft on `lessons2/approval-event-workflow-integration-20261229-r2`. Before this documentation update, latest code head was `54f58feadca8e292c59629d41a53ed2df323cc2f`; branch is based on integration `12e92e7dc59eee3c5d2feac4753314ff7391b309`.
- New page fixes: `f9d9f21` resolves AuthContext membership/loading states so missing/deactivated/error membership does not leave the Approvals page spinning indefinitely; `54f58fe` removes the permanently-pending history filter and adds regression coverage for both defects.
- Exact-head checks on `54f58fe`: CI `52543469106` (15 jobs queued), Schema Drift `52543468974` (7 jobs queued), Brand Constitution `52543469163` queued, Launch Performance `52543469129` queued. No pass/fail is claimed from queued jobs. Cloudflare preview remains disabled/skipped.
- Vercel READY comment is tied to preceding head `3e5e860`, not the later UI-fix head; current-head Preview remains unverified until a matching deployment is observed. No paid Vercel upgrade.
- Approval atomicity, event-driven protocol, retry worker, contract reconciliation and concurrency harness remain implemented but not yet certified. Required next: exact-head migration replay and runtime journeys, actual two-session approval race, deterministic manifest/no-diff, all frontend/CI checks, then independent security and browser review.
- Preserve PR #1203 as a draft and reconcile it with master integration through controlled integration. No production migration, live approval, customer-data mutation, payment, DNS, or production release. Production remains **NO-GO**.


### Lessons 2 — exact-head evidence preservation — 2026-12-29 14:42 UTC

- Fresh inspection showed PR #1203's CI, schema-drift, brand and launch-performance workflows still used branch/ref or PR-number concurrency with `cancel-in-progress: true`. This caused the preceding code-head run `52543469106` to cancel Type Check, Build, E2E, UI Contract and UX Gate while the branch advanced.
- Corrected all four active PR check workflows: `e6da606b` CI, `2bce206b` Schema Drift, `2c01af92` Brand Constitution, `0a363d25` Launch Performance. Each now uses event + exact PR head SHA (or push SHA) and `cancel-in-progress: false`. Source readback confirms the changes; assertions and test coverage were not weakened.
- Code/workflow head `0a363d25e352b85c38ae33b5e4541af5c33a546f`: CI `52543856296` (15 queued), Schema Drift `52543856219` (7 queued), Brand `52543856335` queued, Performance `52543856369` queued. No pass claimed. Cloudflare Preview remains disabled/skipped.
- Earlier UI fixes remain in code: `f9d9f21` membership-state handling; `54f58fe` recent-history visibility and regressions. Vercel READY evidence still points to pre-fix head `3e5e860`; current-head deployment is unverified.
- PR #1203 remains draft/open. Next: poll the non-cancelling exact-head suite; fix only observed failures; execute approval runtime, true two-session decision race and worker-vs-dispatch race; require deterministic generated manifests and independent review. Production remains **NO-GO**.


### Lessons 2 — worker/dispatcher overlap regression added — 2026-12-29 14:44 UTC

- Added a third real concurrency case to the existing event-bus shell harness: session A holds the event advisory lock and persists a recovery while session B invokes the service-role retry worker. The expected worker behavior is to wait before taking the row lock, revalidate after A commits, skip the recovered event and return 0.
- Commits: `08751b4d` adds the overlap test; `3d073585` fixes and verifies the psql escape and shell command expansion. The existing Schema Drift migration-test job already runs this harness, so no test was left unwired.
- Readback at `3d073585021ec6d038b318f2cf7a4e3d1f909213` confirms the race test and shell escapes. Test is authored, not yet executed.
- Exact-head checks: CI `52544303941` (15 queued), Schema Drift `52544303956` (7 queued, including migration-test), Brand `52544303962` queued, Performance `52544303926` queued. No pass claimed. The four active workflows now preserve exact-head runs without cancellation.
- Production remains **NO-GO**; PR #1203 remains draft/open. Next: execute the overlap test and approval runtime/concurrency journeys, finish migration replay and deterministic contract generation, inspect all checks, then independent review.


### Lessons 2 — bounded retry schedule assertions — 2026-12-29 14:46 UTC

- Strengthened `tests/database/14_event_bus_duplicate_processing.sql` in commit `1bf0e8c6`: assert the initial 5-minute retry, subsequent 10- and 20-minute backoffs, and dead-letter state/no next retry after the third failed retry. Existing test still checks retry count, four attempts and operator recovery.
- Readback confirms all four schedule assertions. Test is authored, not yet executed.
- Latest code head `1bf0e8c6daf6cfe454332c3899fdc673925c3539` has no Actions run returned yet. Previous `3d073585` exact-head CI/Schema Drift/Brand/Performance runs remained queued at last poll; no prior result is carried forward.
- Event retry/dispatcher concurrency regression is also authored in `tests/database/15_event_bus_concurrent_dispatch.sh` and is wired through Schema Drift migration-test. Production remains **NO-GO**.


### Lessons 2 — deterministic retry/dispatcher race handshake — 2026-12-29 14:48 UTC

- Improved the new event-bus worker/dispatcher overlap test before execution: session A now waits until PostgreSQL confirms session B is actively waiting on the exact advisory lock, rather than relying on a fixed sleep. This avoids a timing-only false negative on slow CI runners.
- Escaped the SQL dollar-quote tag through the unquoted shell heredoc; source readback confirms the psql marker remains a single `\! touch` and the Bash command-array expansion is intact.
- Commits: `9ab535e6` deterministic database-side wait handshake; `2e6d6c35` heredoc dollar-quote correction.
- Exact-head runs on `2e6d6c35972bac5aab41ff18dbbb2338d91b6ca4`: Schema Drift `52544857189` (7 queued, including migration-test), CI `52544857407` (15 queued), Brand `52544857346` queued, Performance `52544857299` queued. No pass claimed.
- Latest candidate remains unverified pending those jobs; production remains **NO-GO**.


### Lessons 2 — KPI refresh JWT boundary reconciled — 2026-12-29 14:52 UTC

- Latest integration delta was seven commits / four files: contract generator, generator classification tests, final-order KPI refresh guard migration, and service-role RPC claim-guard test. All four source changes have been selectively reconciled; no blind merge.
- Commits: `cb0e5204` generator fails closed on malformed prior contract; `aff539d3` malformed-manifest regressions; `c927691f` subject-only KPI JWT denial test; `0102cb4f` final-order `refresh_business_metrics` guard using NULL-safe role comparison, active same-business membership for browser callers, bounded trusted empty-claims session roles, and pinned search_path.
- The KPI migration is lexically last on the branch. Its metric-calculation loop is byte-identical to the existing canonical function; only the authorization gate and function search_path are changed. Readback confirms all changes.
- Generated contract/RPC manifests still point at the older KPI function migration. Canonical regeneration must update provenance and preserve `security_sensitive=true`; do not hand-edit JSON.
- Current source head `0102cb4f46ffeb7de6064d59a241f9a668f0a3bd`; no Actions run returned yet. Two Cloudflare Workers external checks are red; they are not treated as Vercel Preview or application CI evidence. Vercel READY remains for older `3e5e860`.
- PR #1203 remains draft and 159 ahead / 7 behind latest integration; source reconciliation complete, controlled merge pending CI and manifest verification. Production remains **NO-GO**.



### Lessons 2 — contract regression test syntax repair and integration-base drift — 2026-12-29 14:55 UTC

- Review of the selectively reconciled contract-manifest test found a malformed method indentation: the new exact-privilege classification test had been nested inside the preceding test with an invalid body indentation. Corrected the method to class scope and read the committed file back; the new method and body now have valid structural indentation. This is a source correction, not a claimed Python test pass.
- The branch's generator already contains fail-closed validation for malformed prior manifests, including `ValueError`; no duplicate change was made.
- Compared the PR branch with the latest integration branch. PR #1203 is still based on `12e92e7d`, while integration has advanced to `8afc3f49`: 160 commits ahead / 7 behind, and GitHub reports `mergeable=false`. The final-order KPI migration and service-role claim-guard SQL test are identical blobs on both branches; generator and classification-test files overlap but differ; event architecture/catalog documentation also differs. Do not blindly merge or overwrite either branch. Resolve the seven-commit integration delta with a controlled merge/rebase and explicit file-level reconciliation.
- At latest read, PR head was `96836c44f45dc6c40d7e3e44f420183184929505`. Actions runs returned by the head-filtered query were queued/pending on a different SHA (`5a941ce5`), so they are not exact-head evidence. The two Cloudflare Workers external checks on the earlier `60787868` head failed; they are not Vercel Preview evidence and do not certify application tests.
- Current status: test syntax repaired/read back; runtime Python, deterministic generator, clean migration replay, approval/event journeys, both two-session races, and independent review remain unverified. PR remains draft/open; production remains **NO-GO**. Next: reconcile the seven-commit base drift without losing either side's changes, then run all gates on one stable exact head before certification.


### Lessons 2 — KPI same-business positive control and runner block — 2026-12-29 14:56 UTC

- Commit `5a1e0798` adds rollback-scoped org/business/auth-user/staff fixtures to the KPI RPC guard test. It proves subject-only non-member denial, same-user cross-tenant denial, and active same-business member success. Source readback confirms all three assertions; runtime execution pending.
- No Actions run is returned for `5a1e0798`. Latest available CI run `52544955356` is for older head `beaf0283`; its jobs are queued with `runner_id=0` and no runner name. This confirms runner allocation has not occurred, not the exact billing/quota root cause.
- Clean migration replay, KPI runtime, approval runtime/concurrency, retry-worker/dispatcher overlap, Python manifest tests, deterministic generator diff and browser validation remain unverified. Vercel READY remains for older `3e5e860`; Cloudflare external checks are not source CI.
- Restore a real exact-head runner path without bypassing gates; then complete all listed tests and independent review. PR #1203 remains draft/open. Production remains **NO-GO**.


### Lessons 2 — deterministic approval decision race harness — 2026-12-29 14:58 UTC

- Commit `260a48c5` replaces the fixed sleep in `tests/database/50_atomic_approval_decision_concurrency.sh` with a PostgreSQL handshake: session A retains the approval row lock until session B is observed waiting on the specific `transactionid` lock. The dollar-quote and psql shell marker are preserved.
- Readback confirms the handshake and exact wait assertion. Test is authored, not yet executed. CI source confirms test50 is invoked by the database CI job; event worker/dispatcher test15 is invoked by Schema Drift migration-test.
- Latest source head `260a48c56c9bf9636b804a49edbb567bc8caa41e` has no exact-head Actions result returned. Latest available CI run remains queued with `runner_id=0`; runner allocation remains an external execution blocker.
- Runtime, migration, Python manifest and browser validation remain unverified. Production remains **NO-GO**.


### Lessons 2 — approval request view RLS boundary fixed — 2026-12-29 15:02 UTC

- Found a P0 resource-authorization gap: `approval_requests` was a SECURITY BARRIER definer view without `security_invoker=true`; the page's business filter was client-side only and did not constrain a malicious caller.
- Added a final-order migration (140-z prefix): `current_user_can_view_approval(uuid)` allows same-business owner/admin or current authority holders through canonical `can_approve` checks; a SELECT policy exposes current approvers without widening to ordinary members; the view now uses both security_barrier and security_invoker; anon/PUBLIC access revoked, authenticated/service_role SELECT granted.
- Expanded test34 for requester, authorized approver, ordinary same-business member and cross-tenant visibility; added test34 to the GitHub CI database job. Readback confirms the migration is lexically last and CI wiring is present.
- Source head `e9aa7f8837fee2697bb44bf0934431e463560d72`; exact-head Actions not returned. The latest available CI run has runner_id=0; no hosted runner assigned. Test is authored, not executed.
- No current-head Preview or human validation. PR #1203 remains draft/open. Production remains **NO-GO**.


### Lessons 2 — controlled master integration sync — 2026-12-29 15:06 UTC

- Reviewed and selectively reconciled all four files in the seven-commit master integration delta. Created merge commit `5be591a38017f45544012207c4404b35114e20a7` with prior Lessons 2 tip `18646969625f9099b18126d0c9ffd27d6e76c01e` as first parent and integration head `8afc3f49a6e59b70988ef42d00ab5301ef2ab452` as second parent. Existing reviewed tree retained; no source changes discarded.
- PR #1203 now reports mergeable, 175 ahead / 0 behind current integration; remains draft/unmerged.
- Exact-head runs: CI `52548220489` (15 queued), Schema Drift `52548220483` (7 queued), Brand `52548220494` queued, Performance `52548220534` queued. Cloudflare preview-disabled. All jobs are still queued with no runner assigned; no pass claimed.
- Generated contract artifacts need regeneration/review for the KPI guard and approval invoker-view migrations. Runtime, SQL concurrency, Python, lint/type, UX and Preview validation remain pending. Production remains **NO-GO**.


### Lessons 2 — exact-head execution and Preview constraints — 2026-12-29 15:07 UTC

- PR #1203 is mergeable, 175 ahead / 0 behind latest integration; draft/unmerged.
- Exact-head checks on merge commit `5be591a`: CI `52548220489` (15 queued), Schema Drift `52548220483` (7 queued), Brand `52548220494`, Performance `52548220534` queued. GitHub reports runner_id=0 / no runner name for queued jobs; none has started.
- Vercel Preview attempt for `5be591a` returned HTTP 402 `api-deployments-free-per-day`, retry after 24 hours. Existing READY deployment is for older SHA `ed1305f1`; no current-head Preview. No paid plan change.
- Implemented changes remain uncertified until CI runner and Preview become available. Production remains **NO-GO**.


### Lessons 2 — exact-head execution snapshot — 2026-12-29 16:12 UTC

- PR [#1203](https://github.com/River-Ways/fabric/pull/1203), branch `lessons2/approval-event-workflow-integration-20261229-r2`, was at exact head `e0369e48814113db19d795fc4f1acbf4be2626f2) before this documentation refresh. GitHub reports open/draft, mergeable, 179 commits and 33 changed files. Four commits since controlled integration sync `5be591a38017f45544012207c4404b35114e20a7` changed only the workfile and this register; no application code changed in that interval.
- Exact-head workflows: CI `52548526339` (15 queued); Schema Drift `52548526459` (7 queued); Brand Constitution `52548526388` queued; Launch Performance `52548526457` queued; Cloudflare PR Preview `52548526446` queued with preview-disabled, preview and cleanup skipped.
- Job-level inspection confirms no executable job has started. There are no exact-head test passes to record. Source readback of tests 34, 49 and 50 confirms the approval visibility cases, psql fail-fast directive and database-side row-lock handshake are present; this is not execution evidence.
- **Next critical gate:** obtain an executable zero-cost exact-head runner path without weakening CI, then run clean migration replay, SQL tests 18/34/49/50 and event retry/dispatcher test15; deterministic contract/RPC manifest generation; full frontend/type/lint/build/UX/design/performance suite; independent authorization/transaction review; and current-head Preview/browser validation when Vercel Free/Hobby quota permits.
- PR remains draft/open/unmerged. No production migration, customer data, live approval, payment, secret, DNS, paid Vercel upgrade or production release. **Production remains NO-GO.**


### Lessons 2 — approval audit writes restricted to atomic RPC — 2026-12-29

- Security finding: the legacy `approval_actions` INSERT policy allowed any active same-business member to write an action as themselves. Since approval visibility recognizes prior approvers, a caller who knew an approval UUID could self-enrol as a prior approver and potentially gain request visibility without authority.
- Migration `zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_approval_actions_rpc_only.sql`, commit `dd067dd706dad3edd5449b83dc036188bd269ebf`, revokes direct table privileges from PUBLIC/anon/authenticated, restores authenticated SELECT only, drops legacy INSERT/UPDATE policies, and verifies the atomic decision RPC remains executable.
- Regression coverage: test34 commit `c656a6c7183699409c0070dc2288bcda042862d4` checks requester, ordinary member, authorized approver, forged identity and cross-business direct-write denial plus no visibility escalation. Test48 commit `be2b9a7fec30c3ed225c025a79e6de06c4f3834a` enforces the RPC-only write contract.
- Domain documentation updated in commit `a93a39fa248eeaf57535586d124af3afb2e295e6`.
- Static readback only. Migration replay, tests34/48/49/50, legacy database-function write-path audit, manifest regeneration, exact-head CI and independent security review remain outstanding. PR #1203 remains draft/open. Production remains **NO-GO**.


### Lessons 2 follow-up — deterministic retry fixture

- Found a remaining nondeterminism in test15: `-infinity` alone did not guarantee first selection because the retry worker sorts equal timestamps by UUID and limits to one candidate.
- Commit `63df93361ea8be2ad3a72a84bbfe8eeb8d0627a3` changes the retry fixture to the minimum UUID and adds a collision guard, preserving the real advisory-lock wait/revalidation assertions. Exact source readback confirms the patch; execution is still pending and no workflow run was returned for this API-created commit.
- Do not certify test15 until it passes against a clean database. PR remains draft/open/unmerged; production remains NO-GO.


### Lessons 2 — approval concurrency fixture cleanup safety — 2026-12-30

- Static review found test50's fixed UUID fixture and unconditional EXIT cleanup could delete pre-existing records if a fixture ID collided.
- Commits `b12166f`, `427ef684`, `ac075542` add a collision preflight, serialize preflight + setup with a transaction-scoped advisory lock, and gate cleanup on successful fixture-creation commit.
- Exact source readback confirms the protections. This is not shell/runtime evidence; exact-head workflow lookup returned no run for `ac0755428deb2bc8df77fed50ae3eee0719116bb`.
- Next: execute test50 against a clean isolated database; confirm collision-preflight failure leaves pre-existing sentinel rows untouched; rerun tests 34/48/49, clean migration replay, deterministic manifests and full CI. PR #1203 remains draft/open/unmerged. Production remains **NO-GO**.


### Lessons 2 — controlled integration delta reconciliation — 2026-12-30

- Compared the latest integration base `4eb62a804007fccdcf871f44bdde6ddc921dfff2` to common ancestor `8afc3f49a6e59b70988ef42d00ab5301ef2ab452`: 46 commits / 12 changed paths.
- Reconciled subsidiary parent-business RPC arguments, active membership and invite normalization guards, three staff identity/verified-creation/invite migrations, onboarding/subsidiary journey coverage, RPC privilege checks, and expanded historical-secret scanner fixtures.
- Retained exact operation-name security classification instead of the base's broad generic operation substrings; all-migration SECURITY DEFINER overload and exact grant/search_path analysis remains in the branch. This is an intentional conservative classification decision, pending deterministic manifest generation and review.
- Source reconciliation is not ancestry synchronization: branch remains 210 ahead / 46 behind, GitHub mergeable=false. No synthetic merge commit, CI pass or certification claimed.
- Next: finish diff audit, controlled ancestry sync, regenerate/review manifests, execute clean migrations and SQL/frontend/security suites, then independent review and current-head Preview. Production remains **NO-GO**.


### Lessons 2 — KPI fixture collision safety — 2026-12-30

- Hardened `tests/database/18_service_role_rpc_claim_guards.sql` with a transaction-scoped advisory lock and fail-closed preflight for the fixed organization, business, auth-user, and staff identifiers/email.
- Replaced the staff fixture's `ON CONFLICT DO UPDATE` with insert-only conflict handling. The test now refuses to reuse an existing fixture rather than temporarily mutating a pre-existing row. Its existing transaction rollback remains in place.
- Exact source readback confirms the advisory lock, collision preflight, refusal message, insert-only handling and rollback. This is source-level verification only; SQL execution and collision-sentinel validation have not run.
- Branch remains diverged and 46 commits behind the integration base; GitHub still reports mergeable=false. No ancestry sync or merge is claimed. PR #1203 remains draft/open/unmerged. Production remains **NO-GO**.


### Lessons 2 — renewed integration drift and safety hold — 2026-12-30

- Re-read PR #1203 against its actual target branch `integration/avenize-master-workstream-20261228`. The target now resolves to `81d58e7ba16eaa8ffd9e43eb48e6a04566197ca4`; the common ancestor remains `8afc3f49a6e59b70988ef42d00ab5301ef2ab452`.
- The target has advanced by 138 commits / 52 changed paths since that ancestor. The Lessons 2 branch is now 217 commits ahead / 138 behind and diverged; GitHub reports mergeable=false. This supersedes the earlier 46-commit / 12-path drift note.
- The newly discovered integration delta includes material security and platform changes, not merely documentation: River Ways operator roster/MFA enforcement, platform control-plane workflows, atomic Paystack/Paddle settlement and webhook/reconciliation changes, payment status constraints, strict edge JSON validation, public booking lockdown, privacy access/retention controls, Android activity hardening, and additional production safety tests.
- Shared-path readback confirms that some current target versions contain additional changes absent from this Lessons 2 branch. In particular, `tests/database/18_service_role_rpc_claim_guards.sql` now includes River Ways roster/MFA negative and positive controls; `tests/database/16_cross_module_journeys.sql` includes staff identity immutability and event failure/retry coverage; the secret scanner and security audit contain additional historical-fixture cases. These are not yet fully reconciled.
- The earlier 12-path reconciliation remains useful historical work but is not sufficient to declare current integration complete. Do not create a synthetic merge commit, overwrite shared files, or fast-forward the branch until all 52 changed paths and overlapping source/test/migration changes are reviewed and reconciled.
- Exact-head Actions lookup for the current Lessons 2 tip returned no runs. No CI/runtime pass, independent review, certification, ancestry sync or merge is claimed. PR #1203 remains draft/open. Production remains **NO-GO**.
- Ordered next work: (1) reconcile the new target delta, prioritizing platform roster/MFA authority and atomic payment settlement; (2) merge overlapping SQL journey/claim-guard tests without weakening Lessons 2 collision-safe fixtures; (3) reconcile secret scanning, contract generator and generated artifacts; (4) reconcile workflow/control-plane and privacy/booking changes; (5) perform a complete tree/diff and migration-order audit; (6) only then create a true two-parent ancestry sync and run clean migration replay, SQL/security/frontend suites and independent review.


### Lessons 2 — service-role and KPI guard test reconciliation — 2026-12-30

- Reconciled `tests/database/18_service_role_rpc_claim_guards.sql` on the Lessons 2 branch at commit `aea6cfff557749b0493dfe0013a9603d273eb912`.
- Combined the integration branch's River Ways roster/MFA controls (service-role provisioning persistence diagnostics, AAL1 denial, AAL2 admission, inactive-operator denial, ordinary-customer denial and helper grants) with Lessons 2's KPI subject-only JWT tenant controls (non-member denial, other-business denial and same-business active-member positive control).
- Preserved the KPI fixture's transaction-scoped advisory lock, fail-closed collision preflight, insert-only fixture creation, and final transaction rollback. Source readback confirmed both sets of assertions and the safety controls.
- This is a source-level reconciliation only. SQL execution, collision-sentinel validation, and migration replay remain unrun. Exact-head GitHub Actions lookup for `aea6cfff557749b0493dfe0013a9603d273eb912` returned no workflow runs; Cloudflare reports the build skipped/not deployed. An older Vercel Ready preview is not evidence for this head.
- Current PR comparison: 220 commits ahead / 138 behind, 42 PR-changed files; merge base `8afc3f49a6e59b70988ef42d00ab5301ef2ab452`. The target's 138-commit / 52-path delta still requires full review. PR #1203 remains draft/open/unmerged and mergeable=false. Production remains **NO-GO**.
- Next: reconcile test16's identity-immutability and bounded-retry differences without importing unsafe fixture cleanup; inspect payment settlement migrations/handlers and their tests; then reconcile scanner, generator/manifests and remaining workflow/privacy/booking/Android changes before ancestry sync.


### Lessons 2 — fixture collision fail-closed correction — 2026-12-30

- Follow-up commit `77a3bffd0d31a3a4df6f472ec2f8a60b30920c98` removes all four `ON CONFLICT (id) DO NOTHING` clauses from the KPI guard test's fixed-ID organization, business, auth-user and staff fixture inserts.
- The preflight and transaction-scoped advisory lock remain; a late unique-key collision now aborts the test transaction instead of silently accepting an unexpected pre-existing row. This closes the gap between the documented fail-closed fixture policy and actual insert behavior.
- The shared `tests/database/16_cross_module_journeys.sql` branch version contains both staff identity-immutability assertions and the Lessons 2 approval-event retry/backoff/recovery/dead-letter assertions. This is source-level inspection only; full semantic review and PostgreSQL execution remain outstanding.
- Current branch tip must be re-read before the next integration operation. No CI, runtime, migration replay, independent review, certification, merge or production release is claimed. PR #1203 remains draft/open; production remains **NO-GO**.


## Latest evidence refresh — 2026-12-30 14:21 UTC

- PR #1203 live readback: open, draft, unmerged, `mergeable=false`; 225 commits ahead, 144 behind the current integration branch, 42 changed PR files. The divergence is larger than the earlier 138-commit target delta; refresh the full compare and path inventory before any ancestry operation.
- Candidate code head `6e3a1a00c1c07eb8b96cfb6b417dbc145b00b57b`: exact-head GitHub Actions lookup returned zero pull-request workflow runs. Combined status includes Vercel Free/Hobby daily deployment quota failure (`api-deployments-free-per-day`, more than 100 deployments); do not upgrade the plan. Cloudflare reported both `avenize` and `fabric` as **Skipped / Not deployed** for this head. The previously observed Vercel Ready Preview belongs to an earlier commit and is not current-head validation.
- Source readback of `tests/database/18_service_role_rpc_claim_guards.sql`: platform MFA and KPI membership controls both present; collision preflight present; no `ON CONFLICT (id) DO NOTHING` fixture clauses remain.
- Source readback of `tests/database/16_cross_module_journeys.sql`: staff identity-immutability and retry/backoff/dead-letter assertions are both present. Full target-side semantic diff and PostgreSQL execution remain outstanding.
- No CI, SQL execution, clean migration replay, Preview/browser validation, independent review, certification, ancestry sync, merge, or production release is claimed. PR remains draft/open; production remains **NO-GO**.


### 2026-12-30 — platform-operator UUID overload regression closure

- Commit `5258d10cb788002a75e8244857773af0c2a886ae` strengthens `tests/database/18_service_role_rpc_claim_guards.sql` after comparison with the current master integration version.
- Added negative coverage that the `is_riverways_admin(uuid)` overload rejects an MFA-required operator at AAL1, positive coverage that the active AAL2 operator is recognized, and cross-subject denial when the caller supplies another user's UUID.
- Replaced the roster fixture's `ON CONFLICT DO UPDATE` with a plain insert so unexpected fixture collisions fail closed rather than mutating an existing roster row.
- GitHub source readback verified all three assertions and the plain insert at blob `97647f2d091f44f2b197f8988f0817ea9b54aad5`. This is source verification only; SQL execution, migration replay, CI, and independent review remain outstanding. PR #1203 remains draft/open/unmerged; production remains NO-GO.


### 2026-12-30 — restore non-owner staff identity regression coverage

- Compared current master integration branch against Lessons 2 for `tests/database/16_cross_module_journeys.sql`. The master branch had a non-owner staff regression case that was absent from Lessons 2: a regular member attempting to self-promote to owner or move their staff row to another business.
- Commit `8c5a6b415185c02b3ca7b835820b561cd0976506` restores both negative assertions in the existing cross-module journey suite.
- Fixture safety was strengthened: fixed-ID staff fixture uses `ON CONFLICT DO NOTHING`, then validates the exact business, user, role and active state. A mismatched pre-existing row fails closed; it is never overwritten.
- Source readback verified both attempted mutations, both SQLSTATE 42501 expectations, final tenant/role invariant, and fixture collision guard (blob `f5466c4c5a880e0aa0ee192d390295e606e18d69`).
- This restores the missing non-owner identity case while preserving Lessons 2 retry/backoff/recovery/dead-letter coverage and the inactive-member graph-write denial. It is source-verified only, not SQL-executed.
- Current master integration has advanced substantially: branch compare reports 230 commits ahead / 233 behind with merge base `8afc3f49a6e59b70988ef42d00ab5301ef2ab452`; PR changed-file list currently reports 42 paths. Do not merge or synchronize until the full delta is reviewed and real two-parent ancestry is safely reconciled. Exact-head Actions still have no runs returned; production remains NO-GO.


### 2026-12-30 — restore staff-exit event assertion in identity journey

- Further comparison of `tests/database/16_cross_module_journeys.sql` found master integration also asserted that staff deactivation, performed under explicit trusted service-role context, emits and settles the `EmployeeExited` business event. Lessons 2 had the inactive-member access denial but omitted this event-side effect assertion.
- Commit `4a29d35ddbff8289dbfec14723846aed73a032a5` restores the event assertion, switches back to the subject-only JWT before probing inactive-member graph access, and uses explicit service-role context for reactivation before restoring the subject-only JWT.
- Readback verified the `EmployeeExited` processed assertion and the two trusted-context transitions (blob `a307bde151cecb1fa92a2a637c3076b8890b0aee`). Source verification only; SQL execution remains outstanding.
