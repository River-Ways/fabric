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

### Lessons 2 — retry-worker lock-order correction — 2026-12-29

- Executed Schema Drift migration-test run `52548526459` passed the SQL event-bus guard's five checks but failed the true-overlap worker/dispatcher case. Log evidence: job `162584437725`, failure `retry worker did not wait on the dispatcher's per-event advisory lock`.
- Root cause: `retry_failed_approval_events(integer)` acquired `FOR UPDATE SKIP LOCKED` row locks before the per-event advisory lock used by `process_business_event()`, reversing lock order.
- Source correction committed on PR #1203: `9b159f3cb3c1671b0d31ee1ab325b4d1b28d21f6`. Retry worker now selects candidate IDs without row locks, acquires the canonical event advisory lock, revalidates and locks the row, then dispatches. This is **implemented, not yet executed**.
- The same historical merge-candidate run failed design constitution because its `Approvals.tsx` had six hardcoded `#111111` values. Current PR branch readback has zero hex literals and uses `--av-*` tokens; require a fresh current-head gate rather than patching against stale merge-candidate evidence.
- Contract-manifest job produced review artifact `18157650477` from earlier source head `e0369e4`; all seven generated outputs need deterministic reconciliation. Do not hand-edit generated artifacts.
- No new Actions runs were returned for connector-created commit `9b159f3`; exact-head validation remains open. PR #1203 draft/open/unmerged; production **NO-GO**.


### Lessons 2 — retry-worker test isolation correction — 2026-12-29

- Further inspection found the later canonical migration `zzzzzzzzzz_event_bus_retry_worker_lock_order.sql` already acquires the per-event advisory lock before the row lock. The earlier failed test did not prove a remaining production-function lock inversion.
- The overlap harness invoked the global retry worker with limit 1 but did not force its fixture to be first in the ordered due-event scan. The immediate worker result `1` may represent another due fixture, so the assertion was not isolated.
- Reverted the unnecessary edit to the superseded migration (`c0839e7511c73092c934fb40c27ad7b1a9c59a30`). Updated test15 to set its own due timestamp to `-infinity`, making it the first candidate and preserving the required wait/commit/revalidation assertions (`6d6c567e8e2bcd22b9cb5964553e5bb50a8274f8`).
- Test correction is **implemented, not executed**. Re-run Schema Drift migration-test against the exact updated head; only then confirm whether the concurrency gate passes or identify the next root cause. Previous SQL event-bus guard passed 5/5; concurrency harness did not.
- PR #1203 remains draft/open/unmerged. Current-head checks, deterministic manifest reconciliation and independent review remain outstanding. Production **NO-GO**.


### 2026-12-29 continuation — exact-head integration evidence and security triage

- **Master integration PR #1164** now points at f28f6986648df28993322ad2b0b597f1c4a67c55 on integration/avenize-master-workstream-20261228. The previous exact-head candidate 4eb62a804007fccdcf871f44bdde6ddc921dfff2 produced a useful executed result set:
  - Schema Drift migration-test PASS; schema-drift, design-constitution, dead-ui, shadowed-columns and pricing-constitution PASS.
  - Main CI: Agent Harness, Type Check, Design Constitution, UI/UX Constitution, UX Gate, Python Security/Manifest Tests, Localization, Migrations Apply Clean, UI Contract, Lint, Session Lifecycle, Schema Drift, Unit Tests, Anti-Slop and Edge Function Type Check PASS. Playwright E2E was still in progress at last inspection; do not infer its result.
  - Brand Constitution, Store Readiness, Dependency Review, CodeQL, Capability Foundation, Chain Verification, Launch Performance and UX Tests PASS on that candidate.
- **Generated contract blocker:** contract-manifest failed on that exact candidate. The generated artifact is 18161801970 (run 52560996257). Only three tracked artifacts differ: supabase/constitution/rpc-manifest.json, supabase/constitution/trigger-manifest.json, and supabase/contract/production_contract.json. The generated trigger inventory contains 296 entries versus 255 committed; RPC inventory remains 647, and production contract inventory remains 1,207 objects. Generator output also updates defined_in provenance for functions/triggers. This requires source-to-artifact review and deterministic regeneration; no JSON was hand-edited or forced.
- **Historical scanner false-positive correction:** Launch Security reported old quoted Tesseract WASM fixture lines in tests/security/test_historical_secret_scan.py as AWS-key matches. Added a path- and exact-line-scoped exception in commit 4ca0de8192f544b25c3fa8e61b30f03481d7c612 and a positive/negative regression in f28f6986648df28993322ad2b0b597f1c4a67c55. The fix does not suppress arbitrary AKIA-shaped test content. Exact-head workflows on f28f698 are still pending/in progress; no pass is claimed.
- **Gitleaks is a separate unresolved gate:** run 52560996106 reported 150 historical matches (77 generic API-key, 58 AWS, 13 Stripe, one JWT and one curl-auth) across old commits. Its redacted artifact is 18162006019. Initial spot checks show some matches are public Supabase publishable keys, workflow secret references and explicit placeholder test values; the full set is not yet classified. Do not blanket-allowlist, disable scanning or rewrite repository history. Keep the gate open until every finding is classified and any real credential is revoked/rotated.
- Semgrep reported 0 findings across 412 rules / 1,567 files on the preceding candidate. MobSF still fails on Android static findings (including tapjacking/minimum-SDK checks); these require triage, not waiver.
- ASAL-5 and Acquisition Readiness probes were blocked by Cloudflare Managed Challenge (HTTP 403) on public URLs; origin response headers could not be inspected. This is BLOCKED, not a pass or proof of a source defect.
- Vercel combined status remains blocked by the Free/Hobby daily build-rate limit. No paid upgrade. PR #1203 (Lessons 2) is closed, not merged; its branch and commits are preserved. PR #1206 remains a separate draft security change based on an older integration base and must be compared before selective integration.
- No production migration, ACL change, customer-data mutation, payment operation, secret change, DNS/Worker change, paid upgrade or production release. Production remains NO-GO.


### 2026-12-29 continuation — production E2E account isolation

- Master integration PR #1164 advanced to c9b88c997e39451f2a82ca0a67d7c624e395860f on integration/avenize-master-workstream-20261228.
- A safety review found scripts/e2e-production.sh could delete the resolved business and create CRM, deal, task, calendar and checkout records when run with a configured reusable E2E account. This could mutate an account that was not provisioned as disposable.
- Selectively ported the safety correction from PR #1206: business deletion now requires both a disposable user and business ID; CRM/task/calendar writes and checkout initialization run only for a newly provisioned disposable user. A configured reusable E2E account is restricted to read-only membership and RPC checks. Commit 4d374c0bbe12b2ecde172a25c0534ac6b1cb0349.
- Added tests/security/test_production_e2e_safety.py to the existing unittest discovery path. It checks Bash syntax, the cleanup guard, and that all business writes and checkout initialization remain inside the disposable-user guard. The final test correction is commit c9b88c997e39451f2a82ca0a67d7c624e395860f; source readback confirms the test and guard markers. These checks are authored, not executed.
- The long-named link_entities_null_role_claim_guard migration from PR #1206 is already present on the integration branch with blob 9bb8617c2926a78959d492d3554ba172f9c8d70b. Do not duplicate it. The remaining PR #1206 changes must be compared and selectively reconciled; do not merge the older-base PR wholesale.
- GitHub returned no workflow run for connector-authored head c9b88c9. Exact-head Bash/Python/CI execution remains pending. The earlier 4eb62a8 migration-test pass does not validate these later changes.
- No production E2E script was executed against live credentials; no customer business, data, payment, production database, secret, DNS or deployment was changed. Production remains NO-GO.


### 2026-12-29 continuation — production control-plane write safety

- Integration PR #1164 is now at exact head 00c8cc4a92d39a4dbf0d43e0975461259eae7173. The earlier c9b88c9 note is superseded for current-head tracking; its E2E account-isolation fix remains in the branch.
- Ported the control-plane safeguards from PR #1206 without merging that older-base PR wholesale. Workflow .github/workflows/avenize-control-plane.yml now requires explicit workflow_dispatch booleans (both default false) before production certification or production E2E. Push/scheduled runs cannot opt into production writes. Vercel production secrets are no longer pulled wholesale with Vercel CLI; only a validated public Supabase key is hydrated via Vercel API/deployed-bundle fallback. Project/team identifiers use the existing VERCEL_PROJECT_ID and VERCEL_ORG_ID secrets rather than a hardcoded project ID. Commit 07f2b78297e32967ea6356d4fe7ba570995e351b.
- scripts/avenize_control_plane.py now requires AVENIZE_ENABLE_PRODUCTION_CERTIFICATION=true and AVENIZE_ENABLE_PRODUCTION_E2E=true plus the relevant credentials before those commands can run. Exit code 2 is represented as BLOCKED, not misreported as an application failure. Commit 4393c4fd2230bdfa3022ccc2b78ec262041f5f01.
- Added tests/security/test_control_plane_status.py to assert exit-code classification, default-off production operations, manual opt-in gating and workflow defaults. The test also confirms the workflow no longer performs a Vercel production environment pull. Commit 00c8cc4a92d39a4dbf0d43e0975461259eae7173.
- Together with the prior E2E guard and tests/security/test_production_e2e_safety.py, all CRM/deal/task/calendar writes, checkout initialization and business cleanup in the E2E harness are limited to a newly provisioned disposable user. A configured reusable E2E account is read-only.
- Exact-head Actions now exist for 00c8cc4: Standalone Feature Completeness PASS; Chain Verification and Brand Constitution in progress; CI, Schema Drift, Launch Security, Free Security Certification, ASAL-5, Operationalization, Performance and other checks queued/pending at last poll. No full CI or security certification pass is claimed yet. These are current-head runs, unlike the earlier cancelled runs on f28f698.
- No production E2E, production certification, River Ways admin allowlist change, customer-data mutation, payment, secret rotation, DNS change, paid Vercel upgrade or production release was executed. Production remains NO-GO.


## Continuation update — 2026-12-30: exact-head CI diagnosis and Edge test repair

**Baseline:** `main` remains `ee853666ec98fde08273db0f83dad35f6829b227`. No merge, production release, production migration, payment, customer-data mutation, secret rotation, DNS change or paid hosting upgrade was performed.

### P0 — shared Edge test dependency integrity

- Focused repair is in [PR #1208](https://github.com/River-Ways/fabric/pull/1208), draft, base `main`, current head `41512df51e7f69fa7e98351681563676ef0c6446` (9 commits, 9 files).
- First correction pins the shared security module's Supabase client to the already locked `npm:@supabase/supabase-js@2.112.3`, avoiding the mutable `esm.sh` import path.
- Exact PR validation then exposed a second independent mutable remote import: Deno's `https://deno.land/std@0.224.0/assert/assert_is_error.ts` failed its committed lockfile integrity check. The six affected shared tests now use a small local adapter backed by `node:assert/strict`; no production Edge Function behavior changes.
- Added deep-equality, truthy and string-inclusion wrappers in `supabase/functions/_shared/test-assert.ts`; replaced the remote std assertion imports in six test files.
- The initial PR validation run `52703955037` failed Edge Functions Type Check on the std integrity mismatch; E2E and Build were skipped as downstream jobs. A new exact-head CI run `52704957313` was returned with 14 jobs queued. **The local assertion change is implemented/source-readback only; exact-head CI has not yet passed.**
- PR #1208 remains draft/unmerged. Do not infer a pass from queued jobs or the previous base-commit results.

### CI results: separate passing evidence from separate blockers

Run `52703955037` (the earlier PR validation revision, not the latest head):

- **Passed:** clean migration apply; CI Schema Drift Check; unit tests; lint; type-check; UI/UX Constitution; UX Gate; Design Constitution; UI Contract; Localization Catalog Gate; Agent Harness; Session Lifecycle Contract; Anti-Slop Release Gate. The separate fresh migration-chain run `52703955024` also passed its migration job.
- **Failed:** Edge Functions Type Check (remote std integrity); Launch Security audit; ASAL-5 dependency audit; Operationalization dirty-tree guard; Dependency Review license policy; browser-storage audit; governance generated-artifact check; dead-UI silent-failure check; cross-module business journey matrix; contract-manifest freshness; Gitleaks/TruffleHog/MobSF and Semgrep security scans; Brand Constitution v3 check.
- **Skipped:** E2E and Build because the Edge test prerequisite failed; ZAP and Nuclei dynamic scans were skipped in the adversarial battery. These are not passes.
- The cross-module journey failure reported missing CRM/customer/staff/invoice graph edges and an authorization failure; do not weaken the test or infer production corruption from the CI fixture failure.
- Governance/contract freshness reported generated artifacts out of date. Regenerate from the canonical source generators, inspect the full diff, and preserve protected-object classifications; do not hand-edit generated manifests or give CI write permissions.

### Security/dependency findings requiring source reconciliation

- Production npm audit reported **3 high findings**: DOMPurify `<=3.4.18` and React Router `7.0.0–7.18.4` (two React Router advisories). The installed root lock resolution is older than the safe floors already implemented in existing candidate work. Do not run `npm audit fix --force` or hand-edit lockfile integrity values.
- Existing candidate [PR #1178](https://github.com/River-Ways/fabric/pull/1178) records later reviewed dependency floors (DOMPurify 3.5.2; React Router/DOM 7.18.8), SPDX delimiter correction, SEO and v4 brand updates, Vercel Preview architecture and regenerated-manifest work. It remains draft/unverified; reconcile the exact package/lock changes selectively against current `main` rather than duplicating or merging its 175-file/466-commit branch wholesale.
- Existing [PR #939](https://github.com/River-Ways/fabric/pull/939) also contains targeted dependency and Android hardening, but is a large 405-commit historical candidate. Preserve it as provenance; do not merge wholesale.
- MobSF reported Android task-hijacking, tapjacking, cleartext-URL and unencrypted-storage findings. PR #939 and #1178 contain candidate fixes, but the current main Android manifest still has `allowBackup=true` and the exported `singleTask` activity lacks an empty task affinity. Reconcile the reviewed Android fix and storage adapter, then run a fresh native build/MobSF scan; do not claim mobile security closure from source inspection alone.
- TruffleHog reported 0 verified and 24 unverified matches. Gitleaks/launch audit also flagged generated Tesseract worker assets. Treat these as unverified/potential false positives until each fingerprint/path is inspected; do not blanket-allowlist or rotate a value without confirming whether it is a real credential.
- Semgrep reported 79 blocking findings in the recorded run. Its artifact was uploaded; obtain and classify the individual findings before changing code or adding suppressions.
- Dependency Review rejected the current deny-list syntax (`GPL-2.0;GPL-3.0`). Fix the policy format and review the affected package licenses; do not silently allow GPL dependencies.

### Brand, SEO and integration reconciliation

- The Brand Constitution workflow failed because `scripts/check_brand_constitution.py` still enforces retired v3 wording (“The Avenue for Business”), black/white neutral tokens, Hanken and Cloudflare-only release assumptions. The current `index.html` also lacks the approved public tagline and uses the old navy theme color. This is an obsolete-v3 checker/config mismatch, not a reason to restore retired public copy.
- Brand Constitution v4 and the approved public identity are already implemented in existing source candidate [PR #1178](https://github.com/River-Ways/fabric/pull/1178): “Your business, in clear view.”; forest/parchment/obsidian/slate/emerald/gold palette; Newsreader / Plus Jakarta Sans / JetBrains Mono; aligned SEO metadata and Vercel Preview work. It is still draft, and its latest Vercel Free/Hobby Preview was rate-limited; the latest v4 Preview is not certified.
- Keep v4 as the authority. Reconcile v4 coherently across runtime CSS, public/SPA metadata, logos, fonts, PWA/native assets and tests. Do not make the brand checker green by reintroducing v3. Keep Vercel Free/Hobby only; no paid upgrade or quota bypass.

### Ordered next actions

1. **P0:** Observe exact-head #1208 CI run `52704957313`; if the Edge test job starts, inspect its log and confirm both mutable remote dependency paths are gone. Keep #1208 draft until shared tests and all 36 entrypoint type checks pass.
2. **P0:** Reconcile dependency floors/lockfile updates from #1178/#939 onto one current-base candidate; prove `npm ci`, `npm audit --omit=dev`, lock integrity and regression tests without forced upgrades.
3. **P0:** Regenerate contract/governance artifacts with canonical generators, review every generated change and re-run the cross-module business journey matrix.
4. **P0:** Retrieve and classify Semgrep/Gitleaks/TruffleHog/MobSF findings. Close actual source defects; document exact, evidence-backed false positives only.
5. **P1:** Reconcile Brand v4 and SEO changes from #1178; replace obsolete v3 enforcement with v4 tests and rendered verification. Do not release until exact-head Preview is available within Free/Hobby limits.
6. Keep Production and Ads Gate **NO-GO** until exact-head CI, verified Preview, human browser journey, provider-backed payment evidence and independent review are complete.

**Evidence discipline:** current #1208 source changes are implemented and read back; latest CI is queued, not passed. Historical CI passes apply only to the exact revisions named above. No workstream is certified or released by this update.


## CI follow-through — 2026-12-30 exact-head result for PR #1208

- Exact-head PR validation run `52704957313` has completed. **13/14 prerequisite jobs passed** (Schema Drift, Unit Tests, UI/UX Constitution, Migrations Apply Clean, Lint, Agent Harness, Session Lifecycle Contract, Design Constitution, UX Gate, Type Check, Anti-Slop Release Gate, UI Contract, Localization Catalog Gate = 13/14 listed checks passed; Edge Type Check failed). Build and E2E were skipped as downstream jobs.
- Edge Type Check log confirms all **36/36 function entrypoints type-check clean**. The remaining failure is the subsequent shared test command, not entrypoint typing.
- The failure is still the same transitive mutable CDN artifact: `https://esm.sh/tslib@2.8.1/denonext/tslib.mjs`; observed SHA-256 `ebce3cd5facb654623020337f867b426ba95f71596ba87acc9e6c6f4e55905ca`, committed lock hash `c38da5dd6da6281964435002ce204cd586634fe3bdfb24a0ee116f48cf3292e9`.
- Important correction: switching only `security.ts` to `npm:@supabase/supabase-js@2.112.3` did **not** remove the ESM CDN dependency from the Edge test graph. Other Edge entrypoints still use the unversioned `https://esm.sh/@supabase/supabase-js@2` import, and the Deno lock redirects it to 2.112.3. Do not claim that the npm import alone fixed the integrity failure.
- Local assertion adapter and six test import replacements remain source-implemented, and all unit/lint/typecheck/migration/UX jobs passed on this exact PR merge revision. However the Edge test command remains failed due the lock mismatch; no E2E or Build evidence exists for this revision.
- Correct next repair: reconcile the entire Edge Supabase import strategy and the exact transitive CDN artifact in a controlled change. Do not blindly rewrite the hash or weaken Deno lock enforcement. Inspect the exact upstream transformed module/version and make the lockfile update only if the content is verified; otherwise remove the mutable CDN dependency consistently from the relevant Edge graph. Preserve production behavior and do not change the security/auth semantics.
- Keep PR #1208 draft and unmerged. No extra hosted workflow was manually dispatched. Respect the exhausted/uncertain GitHub Actions allowance; use the existing free self-hosted runner path or defer exact-head rerun until no-cost capacity is confirmed.


## Continuation update — 2026-12-30: atomic provider settlement integration

- Master integration PR [#1164](https://github.com/River-Ways/fabric/pull/1164) is open/draft at exact head `dafb5441fa8870a7ad6045fdf574ed23e9084c30`, base `main` at `ee853666ec98fde08273db0f83dad35f6829b227`. Production remains NO-GO.
- Integrated the atomic settlement path into Paystack webhook, browser verification, scheduled reconciliation, manual reconciliation, and Paddle webhook. These success paths call `settle_provider_payment`; source readback confirms they do not directly insert subscription receipts/accounting payments or directly mark the payment ledger successful.
- Settlement checks bind provider metadata to the payment ledger's business and plan. Paddle settlement additionally requires the exact transaction reference, provider subscription identity and provider customer identity. Paddle lifecycle updates are scoped by both stored provider subscription and customer IDs.
- Paddle checkout now persists its catalog-derived expected amount and provider transaction reference before releasing the checkout URL. Provider gross and canonical expected amounts remain separately recorded; subscription receipts, invoice balances and accounting payments use the expected amount.
- Added/extended the settlement contract and runtime suites (`tests/database/21_atomic_provider_payment_settlement.sql`, `tests/database/22_atomic_provider_payment_settlement_runtime.sql`) and a payment-entrypoint source audit. The runtime Paddle fixture was corrected to include the required Paddle transaction ID. Source-level readback checks passed 23/23 in this review; this is not a substitute for execution.
- Exact-head CI run `52706218683`: Schema Drift Check and Session Lifecycle Contract passed; the remaining 13 jobs were queued at the latest poll, including fresh migration apply, Edge Functions Type Check, unit tests, lint, UX and build prerequisites. Schema Drift run `52706218624`: pricing-constitution passed; schema-drift was in progress and migration-test/contract-manifest jobs were queued. Launch Security, Acquisition Readiness, CodeQL and Operationalization were still in progress. These runs are tied to the exact PR head above.
- No workflow was manually dispatched; no database migration was applied to production; no live charge/refund, customer-data change, secret change, DNS change, production deployment or paid Vercel upgrade occurred.
- **Status:** implementation and source readback complete; exact-head runtime/CI verification pending; independent payment/security review pending; not certified or released. Keep PR #1164 draft and Production/Ads Gate NO-GO until database replay, all required CI, provider sandbox/replay/failure evidence and independent review pass.


## Continuation update — 2026-12-30: production grant inventory and corrective migration

- Integration PR #1164 is open/draft at exact head `03d1e043f6b4901e893c1d706cb62254b0d1b8d8`, base `main` at `ee853666ec98fde08273db0f83dad35f6829b227`.
- Read-only inspection of production Supabase (PostgreSQL 17.6.1) found 498 applied migrations; the latest is `20261225210000 refund_integrity`. The source migration `20261227000100_public_booking_rpc_lockdown.sql` and atomic settlement migration `20261228210000_atomic_provider_payment_settlement.sql` are **not applied**. No production DDL or data was changed.
- Effective privilege inventory across public tables confirmed direct ACLs (grantor `postgres`): `anon` has TRUNCATE, REFERENCES, TRIGGER and PostgreSQL 17 MAINTAIN on `businesses` and `user_xp`; `authenticated` has the same excess structural privileges on `business_branding`, `businesses`, `staff` and `user_xp`. These privileges are separate from RLS; RLS does not constrain TRUNCATE.
- Updated the pending source migration `20261227000100_public_booking_rpc_lockdown.sql` to revoke authenticated TRUNCATE/REFERENCES/TRIGGER on those four tables, and conditionally revoke MAINTAIN on PostgreSQL 17 while remaining parse-compatible with the PostgreSQL 15 CI database. Existing authenticated CRUD and the `user_xp` owner policy are preserved. Existing `REVOKE ALL` for the anonymous booking/XP tables remains in place.
- Ported and expanded test `tests/database/45_public_booking_surface_lockdown.sql` to assert the four-table authenticated structural-privilege boundary, PostgreSQL 17 MAINTAIN, anonymous table lockdown, and the authenticated user_xp CRUD positive control. Wired test 45 into the CI database migration job.
- Focused source readback checks passed 10/10 for the migration quoting, role/privilege targets, PostgreSQL-version guard, test assertions, CI wiring and payment-identity fixture. These are source checks, not database execution.
- Latest exact-head CI run `52707103938`: UI/UX Constitution and Lint were in progress; the other CI jobs, including Migrations Apply Clean, were queued. Schema Drift run `52707104013` was queued. Launch Security, Acquisition Readiness and Operationalization were queued/in progress. No exact-head migration/test pass is claimed.
- **Status:** corrective migration and regression coverage implemented; exact-head migration replay and test execution pending; independent security review pending. Production remains NO-GO. Do not apply the migration to production until the full migration chain, CI and independent review pass and the normal release authorization is satisfied.


## Continuation update — 2026-12-30: Edge dependency graph repair

- PR [#1208](https://github.com/River-Ways/fabric/pull/1208) remains open/draft and unmerged. Its exact head advanced from `41512df51e7f69fa7e98351681563676ef0c6446` to `707a0a4e472b9b76a6e7fdc45ed6729e8fabb3a9`.
- The prior exact-head failure established that changing only `supabase/functions/_shared/security.ts` to the npm specifier did not remove the CDN dependency from the wider Edge Function graph: other entrypoints still imported `https://esm.sh/@supabase/supabase-js@2`, which resolved through a mutable transformed `tslib` artifact.
- Added root `deno.json` import-map entry mapping that exact legacy specifier to `npm:@supabase/supabase-js@^2.111.0`, already pinned by the root Deno lock to `2.112.3`. This restores the previously CI-validated Avenize approach documented in PR #908 while retaining the current lockfile and integrity enforcement. The new file was read back from the exact branch (blob `ce86059ed2a3a02fa27b4f5695c0273aec4adfc3`).
- Updated PR #1208 description to document the full graph correction and exact verification still required. No lock hashes were rewritten, no test gates weakened, and no production auth/security behavior changed.
- **Verification status:** source commit and readback complete; no exact-head CI result is yet claimed for `707a0a4`. The earlier #908 successful CI is precedent only, not proof for this current branch. All 36 entrypoint checks, shared test execution, E2E and Build must be observed on the current head before closure. Respect the $0 GitHub Actions constraint; do not manually dispatch hosted workflows or treat queued checks as passes.
- **Status:** implemented; source-readback verified; runtime/CI verification pending; independent review pending; not certified, merged or released. Production and Ads Gate remain NO-GO.


### Exact-head checks opened after import-map repair

- PR #1208 head `707a0a4e472b9b76a6e7fdc45ed6729e8fabb3a9` produced merge candidate `fd29c71db381703ceb908f45198917e45526a771`.
- Read-only workflow inventory shows automatic PR workflows were opened for this commit: CI run `52707846792`, Schema Drift `52707846799`, Launch Security `52707846641`, ASAL-5 `52707846658`, Free Certification `52707846852`, Chain Verification `52707846651`, Adversarial Battery `52707846650`, Operationalization `52707846741`, Dependency Review `52707846815`, UX `52707846687`, plus CodeQL `52707846814` and Agent Harness `52707846709`. Most were queued/in progress at the last read; queued is not a pass. No manual dispatch or rerun was requested.
- Brand Constitution run `52707846751` failed before the Edge CI result: its log explicitly prints the retired v3 values (“The Avenue for Business”, Hanken, neutral-first, Cloudflare-only) and rejects the current index for not containing the retired phrase. This is the known stale v3 checker, not a reason to reintroduce retired copy. The v4 brand candidate and checker reconciliation remain separate P0 work.
- CI run `52707846792` had UI/UX Constitution in progress and the remaining jobs queued at the time of inspection; Edge Functions Type Check job `163122514387` had not yet started. No result on the import-map effect is available yet.
- **Cost/evidence boundary:** these are automatic PR-triggered workflow runs, not manually dispatched runs. Do not request retries or new runs until the zero-cost runner capacity is confirmed. Inspect the already-open run results only.


## Continuation update — 2026-12-30: exact-head verification and Vercel/Cloudflare delivery state

- Integration PR #1164 current head: `a1515e959dcb54e4d7258c7110ff831b89c7e49a`, base `main` at `ee853666ec98fde08273db0f83dad35f6829b227`. PR remains open/draft; no production deployment or database mutation was performed.
- The prior exact head `1f508d718fe61355616d2d7c7f157d2468865242` passed the complete `Migrations Apply Clean` job: every migration applied; RLS attack suite, cross-module authorization, money-table lockdown, pre-auth lockout, RPC claim guards, public RPC lockdown, payment E2E, atomic settlement contract/runtime, security event isolation, trigger resolution, notifications, export context, multi-user journeys, column-writer runtime, and public-booking/table-privilege boundary all passed. The newer head adds only acquisition workflow orchestration; a fresh CI run is underway.
- Exact-head `a1515e...` CI run `52707712850`: Session Lifecycle, Schema Drift, Python Security/Manifest Tests, Design Constitution, Lint and UI/UX Constitution passed; Unit Tests, UI Contract and UX Gate were in progress; Migrations Apply Clean and other remaining jobs were queued at latest poll. Operationalization run `52707712781` passed typecheck, lint, build and unit tests.
- Fixed a real acquisition-gate race: `ADS_CI_EVIDENCE` was never supplied, so the exact-head CI check always appeared blocked. `.github/workflows/acquisition-readiness.yml` now waits for the exact commit's CI workflow and passes PASS/FAIL/BLOCKED evidence into `scripts/ads-readiness-gate.mjs`. The new exact-head acquisition run `52707713141` is currently waiting for CI; its gate result is not yet known.
- Exact-head launch security still fails honestly: dependency audit found 0 production vulnerabilities and secret scan passed, but the 20-point audit reports seven WARN controls (effective RLS/grants, route-by-route server authorization, tenant/object isolation, mass-assignment allowlists, native auth throttling, mandatory bot protection and strict input validation). ASAL-5 static/typecheck/lint/security contract checks passed; production security probe remains blocked by Cloudflare Managed Challenge HTTP 403 on the public home, security page and app route.
- Vercel team `Apped` is on Hobby. Project `fabric` has `avenize.com` and `app.avenize.com` attached and verified. Its current production deployment is READY from main commit `2fd226ffe05d0c6a578eda8a07c74a8982887d16`; the integration branch has a READY Preview at commit `d23787adc3bb074b67b1177bb283ddaab3a2c126`. Current head's latest commit only changes a GitHub workflow, so no new runtime Preview is expected yet.
- DNS for both public domains currently resolves through Cloudflare proxy IPs and Cloudflare nameservers; TLS is valid through 2027-02-12. The Cloudflare Worker remains the current production serving layer. Vercel domains being verified does not mean production has been cut over: `vercel.json` still disables main Git deployment and `package.json`'s `deploy` script still targets Cloudflare. No DNS/domain change, Worker route change, Vercel production deployment, or paid plan upgrade was made. A Vercel production cutover remains a separate release decision requiring explicit approval.
- Read-only production Supabase inspection confirms `business_entitlements.feature` is already nullable in production; the new `20261229220000_canonical_business_entitlements_schema.sql` migration is an idempotent fresh-migration-chain compatibility fix, not a production repair.
- **Status:** payment/DB changes have strong clean-database evidence on the prior exact head; latest full CI still running; launch security and production HTTP verification remain NO-GO; no certification/release.


## Continuation update — 2026-12-30: exact-head CI corrections from PR #1208

- PR #1208 now points to head `380351682a8a2c44e846d3229ea47539611793e4` (15 commits, 13 files, open/draft/unmerged). Its scope and observed failures are documented in the PR description.
- Previous exact-head run `52707846792` proved the Deno import map removed the previous mutable CDN hash failure: all **36/36 Edge entrypoints type-checked**, and Deno proceeded to all six shared test modules. The job then failed only on two TypeScript overload errors because the local assertion adapter forwarded `string | undefined` to Node assertion APIs. Adapter now supplies stable default strings for omitted messages (commit `b4e3117531940b337475d86317748b73bbc56cae`).
- Previous schema migration test run `52707846799` failed with `NOT_AUTHORIZED` at the reporting journey. Inspection showed the test deliberately cleared JWT claims for the cross-tenant negative control and then called member-authorized `graph_overview` without restoring the fixture user's claims. The test now restores the fixture owner's claims before the read (commit `380351682a8a2c44e846d3229ea47539611793e4`). This changes test setup only; it does not weaken authorization.
- Previous dead-UI run `52707846799` isolated `AttendanceQuickAction.saveTimerSettings`: a localStorage persistence failure was swallowed. The handler now preserves in-view settings and informs the user that browser storage did not persist them (commits `88a110957e89feee4163cc8e01e223685b9ac57d` and `06e438eac5b804d21ba4cbb76295a787230ab46c`). The toast uses the supported `info` type.
- Previous Dependency Review run `52707846815` failed before evaluating any license because `deny-licenses` used semicolon delimiters. Workflow now uses the action's documented comma-separated list while retaining both GPL deny entries (commit `431a44990ed2e6c17d43da18e750bdfeba7fbc70`).
- New automatic PR checks are now associated with the latest head: CI `52732845311`, Schema Drift `52732845353`, Dependency Review `52732845283`, Operationalization `52732845330`, plus Chain Verification `52732845237`, CodeQL `52732845228`, UX `52732845255`, Launch Security `52732845238`, Adversarial Battery `52732845733`, ASAL-5 `52732845562`, Brand Constitution `52732845696`, Mobile Native Build `52732845302`, Performance `52732845250`, Cloudflare PR Preview `52732845357`, Capability Foundation `52732845401`, Agent Harness `52732845280`, Free Security Certification `52732845209`, and Feature Completeness `52732845392`.
- At the latest poll, CI and Schema Drift jobs were queued, Dependency Review was running, and Operationalization was in `npm ci`. These are automatic PR-triggered checks; no manual dispatch or rerun was requested. Do not count queued/in-progress as passed.
- Outstanding exact-head issues still include stale generated contract/governance artifacts, the obsolete Brand v3 checker, and broader security findings. The canonical generators must produce and the team must review the generated diffs; do not hand-edit generated manifests or suppress actual security controls.
- **Status:** targeted source fixes implemented; current exact-head CI/DB replay/dependency-review verification pending; independent review pending. PR #1208 remains draft/unmerged. Production and Ads Gate remain NO-GO.


## Continuation update — 2026-12-30: Launch Security false-positive precision

- Inspected the Launch Security 20-point audit on PR #1208. Its only current-tree secret-pattern paths were `public/tesseract/tesseract-core-lstm.wasm.js` and `public/tesseract/tesseract-core-relaxedsimd-lstm.wasm.js`; the matches were AWS-key-shaped substrings (`AKIA...`) inside the generated WASM payload, not credential assignments in executable loader code.
- Verified both files contain one very large base64 literal (3,807,148 and 3,816,356 characters respectively; both lengths divisible by four), and every reported AWS-key-shaped match falls inside that literal. The scanner now ignores secret-pattern matches only inside those exact literal ranges in those two exact generated assets. It continues scanning the surrounding JavaScript and all other tracked files. The independent historical Git secret purge control remains BLOCKED; this is a false-positive precision correction, not a security certification.
- Commit `5a8edd1aa8b7fd9667afea9dd87e5772a756187f` introduced the narrow exception; commit `a5c241f454c12d0a165d71a7f5205724c67f1525` corrected the Python regex backreference in the base64-literal boundary matcher. The source was read back after both commits. No local Python execution was possible in the current environment; exact-head CI execution is still required.
- Current PR #1208 head is now `a5c241f454c12d0a165d71a7f5205724c67f1525` (17 commits, 14 files). The latest known automatic PR CI run set belongs to earlier head `380351682a8a2c44e846d3229ea47539611793e4`; no workflow runs/statuses were returned for the newer head at the time of this update. Do not attribute prior-head results to the latest commits.
- The prior head's Dependency Review passed (`52732845283`), confirming the comma-separated deny-list syntax is accepted. The prior head's Operationalization still failed because canonical generators and lint codemods produced 11 uncommitted changes; contract-manifest check failed because generated contract artifacts were stale. The generated files were not hand-edited or copied from a different branch.
- Brand Constitution remains failed on the stale v3 requirement for “The Avenue for Business”; the v4 correction still needs a coherent, selective reconciliation from PR #1178. Launch Security's prior run remained failed due the historical secret-purge BLOCKED status and outstanding WARN controls. No history rewrite or secret rotation was attempted.
- **Status:** source changes implemented and read back; current-head runtime/CI validation pending; generated contract/governance artifacts pending canonical regeneration; independent review pending. PR #1208 remains draft/unmerged. Production and Ads Gate remain NO-GO.


## Continuation update — 2026-12-30: exact-head CI evidence on PR #1208

- Current PR #1208 head remains `a5c241f454c12d0a165d71a7f5205724c67f1525` (17 commits, 14 files; open/draft/unmerged). This update records checks attached to that exact head; earlier-head results are not substituted.
- **CI passed** on exact head: run `52733237276`. All 16 jobs passed, including Unit Tests, Session Lifecycle Contract, Migrations Apply Clean, Agent Harness, Schema Drift Check, Anti-Slop Release Gate, Edge Functions Type Check, Localization Catalog Gate, UI/UX Constitution, Type Check, UI Contract, UX Gate, Lint, Design Constitution, Build, and Playwright E2E. This verifies the Edge dependency/import-map and assertion-adapter changes, as well as the earlier CI-driven fixes, on the current head.
- **Dependency Review passed** on exact head: run `52733237434`.
- **Schema Drift run** `52733237316`: schema-drift, pricing-constitution, design-constitution, shadowed-columns, and dead-ui jobs passed. Contract-manifest and governance jobs failed because canonical generated artifacts are stale. The migration-test job failed in `tests/database/16_cross_module_journeys.sql` with `NOT_AUTHORIZED`; this is a test/authorization-path failure still requiring root-cause isolation, not a pass. The previous JWT-claims restoration did not resolve it.
- **Operationalization** run `52733237479` failed its clean-tree check after canonical generators/codemods produced 11 tracked changes: governance enforcement registry; store-readiness script; staffColumns; five constitution manifests; production contract; contract-integrity seed migration; and production crash regression test. No generated files were hand-edited. These diffs must be generated in a controlled zero-cost environment, reviewed for semantic changes, and committed together only after provenance and intended output are confirmed.
- **Launch Security** run `52733237337` remains failed: the historical Git secret purge control is BLOCKED and other controls remain WARN. The exact-head false-positive scanner refinement did not convert this into a security pass.
- **ASAL-5** run `52733237264` failed the dependency audit. The run reported 48 npm vulnerabilities (12 moderate, 33 high, 3 critical); do not use `npm audit fix --force` or blindly alter lockfile integrity. Dependency remediation requires an impact-aware upgrade plan.
- **Chain Verification** run `52733237272`: Fresh database migration chain passed; browser-storage audit failed on consent-preference storage in `CookieConsent.tsx` / `metaPixel.ts` and legacy onboarding/invite state in `Join.tsx` / `Onboarding.tsx`. Separate benign consent-preference false positives from the genuine persistence design issue; do not suppress the whole scanner or move bearer credentials without reviewing the complete auth callback flow.
- **Cloudflare PR Preview** run `52733237252` failed artifact verification because the build did not receive `VITE_SUPABASE_ANON_KEY`. No secret value was exposed in logs. Resolve through the approved non-secret/public build variable configuration for the correct preview environment; do not paste keys into repository files or logs.
- **Brand Constitution** remains failed on the obsolete v3 checker; **Free Security Certification**, **Adversarial Battery**, **Launch Performance**, and **Chain Verification** remain failed. Capability Foundation, Agent Harness, CodeQL, UX, Feature Completeness and main CI passed. Mobile Native Build was cancelled. These are distinct controls and cannot be represented as a single overall pass.
- **Status:** current-head CI and Dependency Review verified; fresh migration chain verified; several governance, authorization, dependency, browser-storage, security and Preview controls remain failed. PR #1208 stays draft/unmerged. Production and Ads Gate remain NO-GO; no production deployment, data/payment action, secret change, DNS change, hosted workflow rerun, or paid upgrade was performed.


### Follow-up diagnosis — cross-module journey authorization negative control

- Retrieved the exact failing job log for Schema Drift run `52733237316`, job `163207798172`. The failure is not the later `graph_overview` read: the stack identifies `assert_business_access(uuid)` raising `NOT_AUTHORIZED`, called by `link_entities(...)`, at the browser non-member negative-control call in the journey fixture (inline DO block line 338; psql reports file line 430).
- The test currently expects the non-member write to be refused by observing zero rows, but does not catch the intentional authorization exception. The safe correction is to catch only the expected `NOT_AUTHORIZED` rejection (re-raise any other error), then independently assert that no cross-tenant edge was written. Do not weaken `assert_business_access`, `link_entities`, grants, or tenant guards to make the fixture pass.
- This is now a precisely located test-fixture defect with source/log evidence. It has **not** yet been changed or verified. Hold the patch until it can be validated through an available zero-cost runner/local path; pushing a new PR head now would trigger hosted Actions after the user's included allowance has been exhausted.


## Continuation update — 2026-12-30: production dependency remediation patch

- Exact-head ASAL-5 run `52733237264`, job `163207795657`, ran `npm audit --omit=dev --audit-level=high` and identified three high-severity production findings across two dependency families: DOMPurify `<=3.4.18` (including GHSA-c6gr-qvv4-5v3f, GHSA-cg2g-xh64-v4q7, GHSA-qm7q-q8h9-jg8q, GHSA-hrxw-jjj6-2g2j and GHSA-mrv2-3pqr-j5jr); React Router `7.0.0–7.18.4` (GHSA-2rq8-3rm6-2w8f and GHSA-qhgm-jj2j-75wj), inherited by react-router-dom.
- Created a two-commit branch `security/patch-prod-dependencies-20261230` based exactly on PR #1208 head `a5c241f454c12d0a165d71a7f5205724c67f1525`. Commit `5b8bb514dfbbaed480e5811c691c810076a037e9` raises the DOMPurify override to `^3.5.2` and React Router DOM to `^7.18.8`; commit `3321faf829c358a9369c4b4ec856901cc8bf5220` updates only the matching lockfile records/root router range. Lockfile remains v3 and uses exact registry integrity hashes from the candidate lock entries.
- Lockfile readback confirms resolved versions: DOMPurify `3.5.2`, React Router `7.18.8`, React Router DOM `7.18.8`. Branch diff against #1208 base is exactly two files, 17 additions, 13 deletions. No other dependency graph entries were changed.
- Opened stacked draft PR #1215 targeting PR #1208's feature branch, not main, to avoid triggering Actions workflows filtered to main while the included hosted Actions allowance remains exhausted. PR #1215 is open/draft/unmerged: https://github.com/River-Ways/fabric/pull/1215.
- Upstream advisories/releases confirm the cited vulnerabilities and the candidate versions (DOMPurify 3.5.2 release; React Router advisories). Source-level remediation is **implemented but not verified**. `npm ci`, `npm audit --omit=dev`, full `npm audit`, tests, typecheck, lint and build have not been run on the security branch. Do not mark fixed/certified until zero-cost validation passes.
- Broad install audit still reports 48 total findings (12 moderate, 33 high, 3 critical); the three production high findings are the immediate remediation scope. Remaining development-dependency findings require a complete machine-readable audit report and risk triage; do not conflate the total with production exposure.
- No production deploy, data/payment action, secret/DNS change, paid upgrade, or hosted workflow dispatch. Production and Ads Gate remain NO-GO.


## Correction — 2026-12-30: exact cross-module authorization failure and dependency branch reconciliation

- Correct the preceding “browser non-member negative control” diagnosis: the exact failing SQL statement is the internal no-JWT caller at the first link_entities(v_other_biz, ...) call in Journey 8. Job 163207798172 records assert_business_access(uuid) → link_entities(...) → inline DO block line 338. The fixture clears request.jwt.claims and expects this internal caller to succeed; the call is not a browser non-member attempt.
- Source readback of supabase/migrations/zzzzzzzzzzzzzzzzzzzzzz_tenant_rpc_authorization_closure.sql shows assert_business_access(uuid) delegates exclusively to is_business_member(p_business_id) and has no explicit trusted server/service-role bypass. This is the current root-cause candidate; inspect the exact is_business_member implementation and call context before changing authorization semantics. Do not weaken the tenant guard or simply catch the internal-call rejection. The later browser non-member negative control must separately catch only SQLSTATE 42501 / NOT_AUTHORIZED and assert zero cross-tenant rows.
- Production dependency patch PR #1215 was independently re-read and confirmed open/draft/unmerged, based on PR #1208 head a5c241f454c12d0a165d71a7f5205724c67f1525. It is the authoritative stacked security patch: branch security/patch-prod-dependencies-20261230; commits 5b8bb514dfbbaed480e5811c691c810076a037e9 and 3321faf829c358a9369c4b4ec856901cc8bf5220; DOMPurify 3.5.2 and React Router/react-router-dom 7.18.8; exactly two files changed. PR: https://github.com/River-Ways/fabric/pull/1215.
- During this continuation, an older pre-existing branch fix/security-patch-dompurify-react-router-20261204 was also updated with equivalent package-floor changes (commits 4c9ff66201a0eb0626c276da561e7793a15cee24 and e7e2ff7a7460555a7afcab00492f2dc7924023da). This is a duplicate provenance branch, not a new PR and not the canonical integration path. Preserve it; do not merge it or duplicate its changes into PR #1208. Continue through PR #1215 only.
- Exact ASAL-5 job log confirms production audit found three high-severity findings across DOMPurify and React Router. It reported five DOMPurify advisories (GHSA-c6gr-qvv4-5v3f, GHSA-cg2g-xh64-v4q7, GHSA-qm7q-q8h9-jg8q, GHSA-hrxw-jjj6-2g2j, GHSA-mrv2-3pqr-j5jr) and two React Router advisories (GHSA-2rq8-3rm6-2w8f, GHSA-qhgm-jj2j-75wj). The package-floor change is implemented on PR #1215 but has not been run through npm ci or npm audit; it is not yet verified or certified.
- The 48 total install-time vulnerabilities (12 moderate, 33 high, 3 critical) are broader than the three production high findings. The current ASAL-5 workflow only gates npm audit --omit=dev --audit-level=high; obtain a full machine-readable audit report before classifying and patching dev/transitive findings. No npm audit fix --force, blanket suppression, or blind lockfile rewrite.
- Status: PR #1215 source patch implemented/read back; verification pending. Journey 8 internal caller remains a real authorization-contract defect requiring guard semantics review; generated manifests remain stale. PR #1208 and PR #1215 remain draft/unmerged. Production and Ads Gate remain NO-GO.


## Continuation update — 2026-12-30: MFA provisioning diagnostics and staff self-escalation regression

- Integration PR #1164 advanced from `8f40b79b3359eb76695fe3d211ed17576d818300` to `753844e4a81f31b1d365c0760c7405d8f85d80c1` (test-only diagnostic improvement to `tests/database/18_service_role_rpc_claim_guards.sql`) and then to `ca13a547768f4834695f545a15a17b60b8ac4c6a` (new adversarial staff self-promotion / tenant-reassignment regression in `tests/database/16_cross_module_journeys.sql`). PR #1164 remains draft/open/unmerged.
- Exact-head migration chain on `8f40b79` passed: run `52741686367`, job `163236206813`. It applied every migration, then passed the RLS attack suite, public-booking anonymous-surface lockdown, money-table write lockdown, payment E2E closeout contract, security-event isolation, trigger field resolution, payment rate-limit trigger and canonical notification-email route. Security invariants also passed in job `163236207273`. This evidence is for `8f40b79` only, not the later commits.
- The following current-head run set on `753844e` was queued, then superseded by the new regression commit; do not transfer its outcomes. The 20-point launch audit correctly remained failed with seven WARN controls (effective RLS/grants, route authorization, tenant object access, mass-assignment allowlists, native auth throttling, bot protection, and strict request validation). Dependency audit found 0 production vulnerabilities and secret-pattern scan passed. Do not relabel WARNs as PASS.
- ASAL-5 static checks, typecheck, lint, security contract tests and dependency audit passed on `8f40b79`; its live production probe remained blocked by Cloudflare Managed Challenge. This is BLOCKED, not a security pass. The free adversarial battery's Semgrep scan found 0 findings across 412 rules / 1,575 tracked targets; the separate deterministic 20-point audit still failed on the seven unresolved WARNs.
- New test in `ca13a547` seeds a non-privileged staff identity and asserts that self-promotion to owner and reassignment of `business_id` are rejected with SQLSTATE `42501`, while the original role and tenant remain unchanged. It reuses the existing migration-chain journey test, rather than creating a parallel test path. This is **implemented, not yet verified**; exact-head CI and fresh migration replay have been triggered for `ca13a547` and were pending at the last poll.
- The production root cause remains documented: live `staff_self_update` RLS policy permits a member to attempt updating their own row, and production had no protective staff identity trigger at the last read-only audit. The integration migration `20261228231735_staff_identity_scope_guard.sql` defines the trigger guard, but it has not been applied to production. No production migration was applied.
- Current 20-point security audit still has seven evidence gaps. ASAL-5 static gates are not a substitute for live origin probing; Cloudflare challenge/WAF settings were not changed. Turnstile setup remains paused pending explicit user approval. Vercel Hobby Preview remains subject to the existing 24-hour deployment rate limit; no paid upgrade or production cutover.
- **Ordered next actions:** (1) obtain exact-head clean migration replay and test 16/18 results for `ca13a547`; (2) fix any regression at source without weakening tests; (3) expand route/edge request validation and tenant authorization evidence; (4) obtain read-only production effective RLS/grant inventory and prepare forward-only migration rollout for separate approval; (5) keep security certification and release NO-GO until every required control is evidenced.
- No production migration, customer-data mutation, live payment, secret disclosure/rotation, DNS/Worker/WAF change, Vercel upgrade, production release or irreversible control-plane change was performed.


## Continuation update — 2026-12-30: Journey 8 fixture isolation patch

- PR #1208 current head is now 3333b142b913fba3f0c54f12a2b06380df213571. Commit 3333b142 updates the five JWT GUC changes in tests/database/16_cross_module_journeys.sql to transaction-local set_config(..., true), sets the internal no-JWT context explicitly to an empty JSON object '{}', and sets the non-member browser/reporting-read contexts to the fixture owner's claims locally.
- Rationale: the previous patch restored owner claims before graph_overview but the exact failure was earlier, at the internal no-JWT link_entities() call. Session-level set_config(..., false) was not a reliable way to override any transaction-local JWT context inherited by the test harness. The new fixture deliberately sets local context at each boundary. This is a test-fixture correction only; no authorization guard or production policy was weakened.
- Source readback confirms the change; exact SQL matrix runtime validation is still outstanding. Do not describe Journey 8 as fixed until the matrix passes and the browser non-member negative control is observed to write zero rows.
- PR #1208 description updated to correct the prior diagnosis and record this follow-up. PR remains draft/unmerged.
- PR #1215 remains the canonical stacked dependency patch: DOMPurify 3.5.2, React Router/react-router-dom 7.18.8. Current upstream release evidence: DOMPurify 3.5.2 release notes (20 Dec 2026) and React Router 7.18.8 release notes (16 Dec 2026). This validates that the selected versions exist, not that Avenize's lockfile/install/audit has passed. Sources: https://github.com/cure53/DOMPurify/releases and https://github.com/remix-run/react-router/releases.
- Web vulnerability cross-check also found a later DOMPurify high-severity issue affecting versions through 3.5.1, with no fix listed by the queried advisory index; the proposed 3.5.2 target is newer than the affected range. Confirm with the exact npm audit and current GitHub advisories during zero-cost validation; do not assume a clean full audit.
- No hosted workflow dispatch, production action, payment, data mutation, secret rotation, DNS change, or paid upgrade.


## Continuation update — 2026-12-30: public SECURITY DEFINER ACL closure and CI failure remediation

**Authoritative integration:** PR #1164, branch `integration/avenize-master-workstream-20261228`, current head at this update: `b288d1205a2c70306b158d39d966d9663da1217e`. PR remains open, draft/unmerged. Do not certify from earlier-head checks.

### Implemented source changes

- `3a4b807a` — added an explicit reviewed ACL policy to the public SECURITY DEFINER hardening migration: only the 16 clean-chain public/pre-auth RPCs plus the optional country-options RPC remain anon-callable; all other public SECURITY DEFINER functions lose inherited PUBLIC/anon execution and retain explicit authenticated/service-role execution. The API-key verifier remains service-role-only.
- `3eb72fed` — follow-up guard to preserve the server-only `verify_api_key(text,inet)` contract inside the global ACL loop; authenticated access is not re-granted to this verifier.
- `b288d120` — corrected the public SECURITY DEFINER inventory regression test so `get_public_country_options()` is optional on clean migration replay but its anon/authenticated contract is checked if installed.
- `17534283`, `4c43b9e1`, `91f88073` — narrowed historical secret-scanner exceptions to exact source/test fixture content and immutable blob IDs/line locations. No general secret-pattern suppression was introduced.
- `88640eb5`, `953f89e3` — aligned generated contract/RPC-manifest migration provenance with the generator's lexicographically latest defining migration.
- `127611b1` — calibrated MobSFscan CI: preserve and upload all warnings as evidence; fail only on scanner errors or ERROR/HIGH/CRITICAL findings. The previously observed client-side role-filtering warnings remain visible as warnings, not suppressed.

### Exact evidence and current status

- Prior exact-head run set on `18cade9b` exposed the following actionable failures: public SECURITY DEFINER inventory found unreviewed anon-executable functions; public RPC contract test found `convert_currency(numeric,text,text)` no longer anon-executable; the historical scanner negative-control fixture did not match its current narrow exception; generated manifests had stale migration provenance; MobSFscan exited non-zero on two WARNING-level client-side authorization heuristics.
- The clean migration chain itself completed through the database suite before the public SECURITY DEFINER inventory test failed. The earlier failure was not evidence that the new ACL closure passed.
- Follow-up changes address the observed failure causes at source. However, exact-head verification is **pending**. Runs triggered for `127611b1` were cancelled when the test-only follow-up `b288d120` advanced the PR head. `fetch_commit_workflow_runs` currently reports no new run set for `b288d120`; do not transfer old-head outcomes.
- Vercel Preview is still rate-limited for approximately 24 hours; the status check reports `Deployment rate limited — retry in 24 hours`. No Preview or production deployment is certified.
- The repository is public; standard GitHub-hosted runners are the $0 route. No paid runner, plan upgrade, manual workflow dispatch, or production mutation was used.

### Ordered next actions

1. Obtain fresh exact-head CI, schema-drift, and clean migration replay on `b288d120`; first inspect the ACL inventory, public RPC contract, approval business-scope tests, and service-role verifier boundary.
2. Confirm the historical scanner unit test and 20-point launch audit no longer fail on the reviewed fixture blobs; keep any genuine secret finding blocking.
3. Confirm MobSFscan report retains warnings and fails on actual ERROR/HIGH/CRITICAL findings; do not reclassify the two role-filtering warnings as clean evidence.
4. Re-run contract/manifest generation and ensure no generated working-tree changes remain.
5. Continue route-by-route authorization, tenant-isolation, strict input/mass-assignment, native-auth throttling and bot-protection evidence work. Existing WARNs remain WARNs until their evidence is independently established.
6. Retry Vercel Preview only after the rate limit expires; then perform human session and provider-backed transaction validation before considering Ads Gate closure.

**Release posture: NO-GO.** Ads Gate remains NO-GO. No production migration, customer-data/payment action, secret disclosure/rotation, DNS/Worker/WAF change, paid upgrade, or production release was performed.


### ACL migration review correction — 2026-12-30

- Follow-up commit `6434479d` tightens the global SECURITY DEFINER ACL loop: it snapshots effective anon/authenticated/service-role execution before revocation, removes PUBLIC/anon only from non-allowlisted functions that were actually anon-executable, and restores only the authenticated/service-role privileges that were already effective. It does not blanket-grant authenticated/service_role to previously private functions.
- The `verify_api_key(text,inet)` server-only exception remains explicit and is not re-granted to authenticated. The 16-function clean-chain public allowlist plus optional `get_public_country_options()` remains the only anon surface.
- Current integration head is now `6434479d3d516fb01ef78f5ea32196158b40dc26`. No exact-head workflow runs/check-runs are presently attached; the previous `127611b1` run set was cancelled after subsequent commits advanced the PR. The only current commit status is the known Vercel rate-limit failure. This migration change is source-reviewed but **not runtime-verified**.


### Exact-head CI findings and corrective implementation — 2026-12-30

**Current integration head:** `0cb403929c6d7deb3655ce7cd4646d35b5583517` on `integration/avenize-master-workstream-20261228`; PR #1164 remains open/draft/unmerged. This head is seven corrective commits after the earlier `6434479d` test run, plus the preceding payment-test and Android baseline changes. Do not transfer the earlier run outcomes to this head.

#### Failures observed on the preceding tested head

- `Schema Drift Check` / migration test and `Avenize Chain Verification`: public booking ACL regression failed because `convert_currency(numeric,text,text)` remained anonymously executable despite the database contract requiring authenticated/service-role only. The same test explicitly requires `get_exchange_rate(text,text)` to be authenticated/service-role only.
- `CI`: two historical scanner fixture assertions failed due stale exact blob/line mappings; the clean migration chain also failed at `tests/database/21_atomic_provider_payment_settlement.sql` because a SQL string literal used double quotes and PostgreSQL treated it as an identifier.
- `Avenize Free Security Certification`: MobSFscan found `android_manifest_insecure_minsdk_error` because Android API 24 is below the scanner's stated API 29 security baseline. Artifact `18266092525` records the rule and evidence; it recommends Android 10 / API 29 or later.
- `Avenize Launch Security` and `Avenize Free Adversarial Security Battery`: deterministic 20-point audit still returns failure while authorization, RLS, tenant-isolation, input-validation, native-auth-throttling and mandatory bot-protection controls remain WARN. Semgrep itself reported 0 findings across 1,583 targets / 412 rules. Do not turn these WARNs into PASS or weaken the release gate.
- Vercel status remained a separate Hobby build-rate-limit failure; it is not an application test result.

#### Corrective source commits on the controlled integration branch

- `53394539` — corrected the payment-settlement SQL contract's nested quote escaping.
- `29b3d1c3`, `966a6112` — removed both `convert_currency` and `get_exchange_rate` from the anonymous SECURITY DEFINER allowlist and removed the explicit anonymous grant for currency conversion. The ACL loop now revokes inherited PUBLIC/anon execution while preserving pre-existing authenticated/service-role grants.
- `b19e35f4`, `b7563492` — aligned the public SECURITY DEFINER inventory's expected anon allowlist with the authenticated-only currency helper contract.
- `01bed98f`, `0cb40392` — updated the public RPC contract to keep currency conversion and exchange-rate helpers outside the anon allowlist and explicitly assert authenticated/service-role access with anon denied.
- `dfdfe26d` — added narrowly scoped historical scanner fixture mappings for the exact historical blob/path/line/text combinations; no broad pattern suppression.
- `e64a268b`, `5ea039ca` — raised Android `minSdkVersion` from API 24 to API 29 in Gradle and the source-only manifest mirror. **Compatibility impact:** Android 7–9 devices are no longer supported; validate the resulting native build and confirm the product's minimum-device policy before release.

#### Exact-head verification

- Fresh exact-head workflow set is now attached to `0cb403929c6d7deb3655ce7cd4646d35b5583517`: run IDs `52819076239` (Schema Drift), `52819076175` (Free Security Certification), `52819076330` (CI), `52819076359` (Chain Verification), and the associated security/mobile/operational gates. At the latest poll, most are queued/pending and Agent Harness is in progress; Standalone Feature Completeness passed. **No exact-head migration/security certification is claimed yet.**
- The only reported commit status outside GitHub Actions is Vercel Hobby build-rate-limit failure. No paid plan upgrade or deployment workaround was used.
- The earlier `6434479d` failures are useful diagnostic evidence only; the new exact-head run must establish whether these fixes pass.

#### Ordered next actions

1. Poll exact-head `0cb4039` workflow jobs and inspect any remaining failed steps/logs; rerun no stale-head checks as certification.
2. Confirm fresh clean migration replay, database tests 45/46/48, atomic provider settlement contract, historical scanner tests, and full launch-security report.
3. Keep unresolved 20-point security WARNs open until effective RLS/grant inventory, route authorization, tenant-isolation adversarial tests, strict input validation, native-auth throttling and mandatory bot-protection are evidenced.
4. Confirm Android API 29 build and native behavior; review compatibility impact before any release.
5. Retry Vercel Preview only after the Hobby rate limit clears, then complete human session and provider-backed transaction proof.

**Release posture remains NO-GO.** No production migration, customer-data change, payment operation, secret disclosure/rotation, DNS/Worker/WAF change, paid upgrade, or production release was performed.


### Security-gate and Android compatibility correction — 2026-12-30

**Integration head at register update:** `fcdc42c90d8d97e2c1433c75b6f52906a598a2e4` on `integration/avenize-master-workstream-20261228`; PR #1164 remains draft/open/unmerged.

- Reviewed the changes accumulated after the prior `226ab317` checkpoint. The batch contains useful hardening and validation work, but two changes needed correction before they could be accepted as release evidence.
- The Free Security Certification workflow had changed MobSFscan handling to `--no-fail` and treated every WARNING as advisory. Restored MobSFscan's native blocking exit status while retaining the JSON report artifact. Warnings remain visible; they are not silently converted into passes.
- Android `minSdkVersion` had been raised from API 24 to API 29 in Gradle and mirrored in the manifest. This would drop Android 7–9 support without an approved product-policy decision. Restored Gradle `minSdkVersion = 24` and removed the manifest's duplicate `uses-sdk` override so Gradle remains the single source of truth. Retained the separate `allowBackup=false` and empty `taskAffinity` hardening.
- The integration branch now also includes public SECURITY DEFINER search-path inventory/RPC contract tests, stricter API-gateway query parsing, historical secret-scan improvements, expanded approval/payment assertions, and a forward-only search-path pin for `emit_business_event` to address trigger-context relation resolution. These are source changes only until current-head workflows pass.
- Exact-head run set for `fcdc42c9`: CI `52823254769`; Schema Drift `52823254702`; Launch Security `52823254725`; Operationalization `52823254685`; Chain Verification `52823254732`; Acquisition Readiness `52823254722`; Free Security Certification `52823254666`; ASAL-5 `52823254781`; Mobile Native Build `52823254979`. At the latest poll, several jobs were queued or in progress. Cloudflare PR Preview passed; no migration/security certification is claimed.
- Vercel Hobby rate limiting remains a separate deployment constraint. No paid upgrade or deployment bypass was attempted.

#### Ordered next actions

1. Complete exact-head CI, clean migration replay, Schema Drift tests 45/46, public SECURITY DEFINER test 48, atomic settlement tests 21/22, approval business-scope test 47, and the new business-event emitter search-path check.
2. Confirm Launch Security and ASAL-5 outcomes; keep route authorization, tenant isolation, mass-assignment, strict validation, native-auth throttling and bot-protection WARNs open until independently evidenced.
3. Confirm Mobile Native Build on the restored API 24 baseline and review the MobSF report with warnings retained and blocking.
4. Reconcile Operationalization generated artifacts and update this register with exact outcomes.
5. Retry Vercel Preview only after the Hobby rate limit clears; production cutover and production database changes remain separately approval-gated.

**Release posture: NO-GO.** No production migration, customer-data change, payment operation, secret disclosure/rotation, DNS/Worker/WAF change, paid upgrade, or production release was performed.


## Exact-head verification and read-only production security inventory — 2026-12-30

**Authoritative integration PR:** #1164, current head `fcdc42c90d8d97e2c1433c75b6f52906a598a2e4`, OPEN / DRAFT / UNMERGED.

### Exact-head verification evidence

- `Avenize Chain Verification` run `52823254732`, job `163514098688`: **PASS** on exact head `fcdc42c`. Fresh database container setup, compatibility shim, full migration application, RLS attack suite, public-booking anonymous surface lockdown, money-table write lockdown (998 blanket-grant regression), payment E2E closeout contract, security-event own-account isolation, trigger field resolution / 998 shadowed-column check, checkout rate-limit trigger check, and notification-email canonical route all completed successfully.
- The paired `Security invariants` job `163514098294`: **PASS**.
- `ASAL-5 Security Gate` run `52823254781`: **PASS**.
- `Avenize Store Readiness` run `52823254747`, `Standalone Feature Completeness Gate` run `52823254765`, `Avenize Brand Constitution` run `52823254750`, and `Capability Foundation Gate` run `52823254650`: **PASS**.
- CI, Schema Drift, mobile build, full Free Security Certification, and the 20-point launch audit are not yet certified on this exact head. Do not transfer earlier-head results.
- Vercel remains a separate commit-status failure due to the Hobby build-rate limit. Cloudflare PR Preview success is not a substitute for the required Vercel Preview certification.

### Production inventory (read-only; project `kgsgqvatyleetyquffya`)

No production DDL, ACL, data, auth-setting, payment, or deployment change was made. Read-only catalog and Supabase Security Advisor inspection established:

- 540 public tables; all 540 have RLS enabled, 104 also force RLS. Eight public views use `security_invoker=true`; none grants anon SELECT. The only public table with RLS enabled and no policies is `security_audit_log`, and anon/authenticated have no direct table privileges on it.
- Anon and authenticated have no CREATE privilege on the public schema. The reviewed public views do not expose anon reads.
- 563 public SECURITY DEFINER functions exist; effective EXECUTE currently includes anon on 14, authenticated on 323, and service_role on 333. The pending source ACL migration removes anonymous execution from the two authenticated-only currency helpers `convert_currency` and `get_exchange_rate`; the clean-chain tests verify the intended allowlist. No blanket authenticated revoke is appropriate.
- 64 authenticated-executable SECURITY DEFINER bodies have no direct `auth.uid()`, `get_current_staff()`, or `auth.jwt()` marker. Initial review found several use `assert_business_access` or `_governance_guard`; all 64 still require per-function classification and caller-path review. This is not a finding that all 64 are exploitable.
- No explicit `pg_default_acl` override exists for postgres-owned functions. New functions therefore retain PostgreSQL's default PUBLIC EXECUTE behavior unless explicitly hardened. **Open source fix:** add a final-order default-privilege revoke and a catalog regression test after the last function-creating migration; not yet implemented.
- Live `public.is_riverways_admin(uuid DEFAULT auth.uid())` differs from the repository's no-argument definition. Two platform RLS policies call it with `auth.uid()`; its current body coalesces the supplied argument, so an authenticated caller can probe another known UUID's admin membership. The backing `platform.riverways_admins` table has RLS enabled, and anon/authenticated have neither platform-schema USAGE nor direct table SELECT. **Open source fix:** add a forward-only, conditional body hardening that ignores caller-supplied `p_user_id` and uses only `auth.uid()`, preserving the live policy signature; test and review before production application.
- Supabase Security Advisor also reports leaked-password protection disabled. No Auth setting was changed; native auth throttling, bot protection and leaked-password protection remain evidence/operations blockers.

### Current ordered work

1. Complete exact-head CI and Schema Drift checks on `fcdc42c`; inspect any new failures before changing source.
2. Add final-order postgres function default-ACL hardening and a regression test proving new functions are not PUBLIC/anon/authenticated executable by default.
3. Add the conditional live `is_riverways_admin(uuid)` membership-oracle correction, with a regression check; preserve platform policy compatibility and do not mutate production.
4. Continue per-function review of the 64 authenticated SECURITY DEFINER functions without a visible direct identity primitive; distinguish token-gated/public helpers from tenant-scoped or platform-admin operations.
5. Keep route authorization, tenant isolation, mass assignment, input validation, native-auth throttling, bot protection, leaked-password protection, and independent review WARNs open until evidence supports closure.
6. Keep Android minSdk at the currently restored API 24 baseline unless the product owner explicitly approves API 29 (Android 10+) and the compatibility loss for Android 7–9. MobSFscan must remain a visible blocker/warning; do not downgrade its severity.
7. Retry Vercel Preview only after the Hobby rate limit clears, then complete human session validation and provider-backed transaction proof.

**Release posture remains NO-GO.** The exact-head clean migration and security-invariant checks are strong source-level evidence, not production certification. No production migration, customer-data change, payment operation, secret disclosure/rotation, DNS/Worker/WAF change, paid upgrade, or production release was performed.


### MobSF exact-head findings and manifest correction — 2026-12-30

**Current integration head:** `b128ffca49d916e48b8c885a7e5cae651b85b30d`; PR #1164 remains open/draft/unmerged.

- Exact-head `fcdc42c9` Chain Verification passed both Security invariants and Fresh database migration chain. ASAL-5 passed. Python Security and Manifest Tests passed. These results are limited to that exact SHA and do not certify the newer head.
- MobSFscan was correctly restored to blocking and exposed two ERROR findings on `android/app/src/main/AndroidManifest.xml`: its static analysis treated the absent manifest `targetSdkVersion` as an old default, despite Gradle declaring target SDK 36 and min SDK 24. The findings were the StrandHogg singleTask / exported activity rules. It also retained WARNING findings for client-side role guards in `AdminAnalytics`, `Announcements`, `AuditLog`, `ExpenseClaims`, and `LeaveManagement`; these remain advisory evidence requiring server-side authorization proof, not clean findings.
- Follow-up `b128ffca` declares `targetSdkVersion="36"` in the source manifest while leaving `minSdkVersion = 24` in Gradle. This aligns the static manifest view with the actual target SDK without dropping Android 7–9 support or changing launch mode. This is a source correction awaiting fresh Mobile Native Build and MobSF validation.
- Exact-head run set for `b128ffca` is pending/queued: CI `52823627628`; Schema Drift `52823627667`; Launch Security `52823627670`; Operationalization `52823627680`; Chain Verification `52823627618`; Acquisition Readiness `52823627615`; Free Security Certification `52823627734`; ASAL-5 `52823627737`; Mobile Native Build `52823627860`. Do not transfer the `fcdc42c9` passes to this new head.

#### Next actions

1. Verify the `b128ffca` Android build and MobSF results. If the static scanner still flags StrandHogg, inspect the merged manifest and choose a compatibility-safe remediation; do not suppress the ERROR or raise min SDK without a product decision.
2. Review all five MobSF client-side role warnings against server-side route/RPC enforcement and adversarial tenant tests; do not assume the UI checks are security boundaries.
3. Complete current-head migration, CI, Schema Drift, Launch Security, Operationalization, Chain Verification and acquisition checks.
4. Keep production release NO-GO until all security warnings and deployment/session evidence are resolved.

**Release posture remains NO-GO.** No production migration, customer-data change, payment operation, secret disclosure/rotation, DNS/Worker/WAF change, paid upgrade, or production release was performed.


### Portal token guard and generated-contract reconciliation — 2026-12-30

**Integration head:** `8b8545f77f0bc0f9758c06be28dc7742008dca72`; PR #1164 remains draft/open/unmerged.

- The `b128ffca` exact-head migration test exposed two real missing guards: `accept_portal_invitation` and `verify_portal_session` did not reject null/short tokens. The next integration commit `dfc94307` added both guards to the final-order SECURITY DEFINER hardening migration, schema-qualified portal relations, pinned empty search paths, and kept the existing EXECUTE ACLs. It also made portal invitation acceptance reject expired invitations.
- `dfc94307` clean-chain migration and security-invariant checks were in progress when inspected; its Schema Drift workflow exposed generated provenance drift for those two RPCs. The exact generated diff changed their `defined_in` provenance from `016_customer_portal.sql` to the final-order hardening migration.
- Applied the two provenance changes to `supabase/constitution/rpc-manifest.json` and `supabase/contract/production_contract.json` in commits `0b253e7a` and `8b8545f7`. This is an exact generated diff reconciliation, not a test suppression.
- Exact-head run set for `8b8545f7`: CI `52824497496`; Schema Drift `52824497343`; Launch Security `52824497679`; Operationalization `52824497331`; Chain Verification `52824497353`; Acquisition Readiness `52824497787`; Free Security Certification `52824497294`; ASAL-5 `52824497611`; Mobile Native Build `52824497467`. At the latest poll, most checks were queued or in progress; no exact-head certification is claimed.
- Prior `fcdc42c9` results: Chain Verification passed, ASAL-5 passed, and Operationalization passed. However, the public SECURITY DEFINER inventory failed on the two missing token guards, and MobSFscan correctly failed on two Android manifest ERROR findings plus role-guard warnings. The token guards are now implemented; Android target SDK declaration was corrected in `b128ffca` while retaining API 24 minimum, and needs fresh scanner/build proof.
- The API gateway still uses caller-supplied `X-Forwarded-For` as the IP value for API-key IP allowlists. That header is spoofable unless requests are proven to pass through a trusted proxy that overwrites it. Do not replace it with another untrusted header or claim IP allowlisting is secure without establishing the ingress trust boundary; this remains an open security item.

#### Next actions

1. Verify exact-head `8b8545f7` clean migration replay, tests 45–48, contract-manifest generation and Operationalization.
2. Inspect the fresh MobSF report after the manifest target SDK correction; keep client-side role warnings open pending server-side proof.
3. Resolve API-gateway IP allowlist trust using an authenticated ingress design or disable IP allowlist claims until it can be enforced securely.
4. Continue route-by-route authorization, tenant isolation, mass-assignment and strict request validation coverage.
5. Keep release NO-GO until the remaining 20-point WARNs, Ads Gate human/provider evidence and deployment prerequisites are closed.

**Release posture remains NO-GO.** No production migration, customer-data change, payment operation, secret disclosure/rotation, DNS/Worker/WAF change, paid upgrade, or production release was performed.


### Latest exact-head delta — `e6cc46074dab0b583f5eb2fe1ac477da3855134f`

PR #1164 remains OPEN / DRAFT / UNMERGED. The portal token-guard source fix and generator-provenance correction are now on this head.

- `Avenize Chain Verification` run `52824853492`, job `163519501767`: **PASS**. All migrations applied successfully on a fresh database; the RLS attack suite, public-booking anonymous lockdown, money-table write lockdown, payment E2E closeout contract, security-event own-account isolation, trigger field resolution / 998 shadowed-column check, checkout rate-limit trigger, and notification-email route checks all passed.
- Paired `Security invariants` job `163519502365`: **PASS**.
- `Python Security and Manifest Tests` job `163519662242`: **PASS**.
- `Schema Drift Check` run `52824853250`: `contract-manifest` job `163519542560`, `dead-ui` job `163519541893`, and `shadowed-columns` job `163519542263`: **PASS**. `schema-drift` and `migration-test` were still queued at this poll; no result claimed.
- Type Check, UI Contract, Unit Tests, Migrations Apply Clean, full security certification, Android/iOS native builds, and the 20-point launch audit remain pending/in progress on this head.
- The manifest generator provenance correction is exact: `production_contract.json` and `rpc-manifest.json` now use the migration basename (not a `supabase/migrations/`-prefixed path) for `accept_portal_invitation` and `verify_portal_session`.
- Android minSdk remains the restored API 24 baseline; target SDK 36 is declared in the manifest. No API 29 compatibility break was reintroduced. MobSFscan is still pending on this head.
- Vercel commit status remains failed due to the Hobby build-rate limit; no paid upgrade or production deployment was attempted.

The fresh-chain result is source-level evidence only. Production ACL/default-privilege drift, the `is_riverways_admin(uuid)` caller-supplied-ID oracle, the 64-function authorization review, auth protection settings, route/input controls, Vercel Preview, human session, provider transaction proof, and independent review remain open. Release posture remains **NO-GO**.
