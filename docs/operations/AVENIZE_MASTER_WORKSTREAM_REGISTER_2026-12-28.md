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



### Download–install–integrate workfile — 2026-12-29

- Created the consolidated execution workfile at `docs/engineering/AVENIZE_DOWNLOAD_INSTALL_INTEGRATION_WORKFILE_2026-12-29.md` on branch `integration/avenize-download-install-workflow-20261229`.
- Workfile commit: `6c7cddd571180f5bbeeece52f22c2eec1c98d568`; fetched-back blob SHA: `b4a4f52126b7f2d0a59c8778ca2a0a932153b7ea`. Fetch-back confirmed the file exists and is 16,888 characters.
- The workfile maps existing Avenize anchors: ACES-001 work-item standard, business event bus (058), context graph (060/087), businessOS client helpers, generated production contract, existing workflow/approval foundations and the existing operational/product gap audits.
- It records OpenWorkspace as a selective benchmark only: common execution pipeline, resource/action authorization, durable workflows, event traceability and permission-aware knowledge. No external code or package has been installed; license/security/compatibility review remains required for any later source reuse.
- Current open master integration queue already contains higher-priority work: #1166 staff tenant-identity guard; #1171 public-table ACL closure; #1172 schema-drift workflow hardening; #1164 master integration/generated contract reconciliation; #1156/#1173 brand v4 integration; #1169 atomic payment settlement. These must be reconciled rather than duplicated by a new benchmark implementation.
- Immediate execution order: (1) reconcile current master branch/register and exact PR heads; (2) close/verify P0 staff identity and public-table authorization changes; (3) reconcile generated contract manifests and CI hardening; (4) continue brand v4 and Ads Gate integration; (5) only then implement confirmed workflow/event/knowledge gaps from the workfile.
- No product runtime code, migrations, production resources, customer data, payments, secrets, DNS, hosting traffic or deployment settings were changed in this workfile commit.



### Staff tenant-identity guard — onboarding and invite preservation correction (2026-12-29)

- **Confirmed integration gap:** `guard_staff_identity_scope()` required an existing `get_current_staff()` actor for all INSERTs. The canonical `create_business_and_owner` function creates the first owner staff row before such an actor exists, so first-time signup would be rejected by the new guard.
- **Confirmed trust-boundary weakness:** the prior invite exception relied on `app.avenize_staff_invite_verified`, a caller-settable custom GUC. It must not be treated as authorization proof.
- Added regression in `tests/database/04_rls_attack_suite.sql`: an authenticated user with no staff membership must successfully complete the canonical `create_business_and_owner` flow and receive exactly one owner/owner staff identity. Test is added; execution is pending.
- Added forward-only final migration `supabase/migrations/zzzz…_staff_identity_bootstrap_proof_closure.sql` (exact 121-z filename on PR #1166 branch), commit `3454e5edea9410e8dcf1994714c469f7ef931932`. It validates first-owner bootstrap against a group-owner organization membership created in the same transaction, and invitation insertion against a matching unexpired invite, authenticated email, exact role/member-kind, active authorized inviter and available seat. It removes custom-GUC reliance from the guard and canonical `accept_invite`.
- Migration filename ordering was checked against the current migration directory: the 121-z closure sorts after the existing 120-z `staff_invite_role_guard` migration.
- PR #1166 updated with scope and verification boundaries. **Status: implemented, not verified.** Keep draft until migration replay, RLS attack suite, invitation acceptance tests, generated contract/manifests and exact-head CI pass. No production migration or ACL was applied.



### 2026-12-29 integration verification findings and repairs

- **PR #1166 staff identity guard:** identified that the initial guard would reject first-time founder onboarding because `create_business_and_owner` inserts the first owner before a staff actor exists. Also removed reliance on a caller-settable invite GUC. Added final-order forward-only migration and a canonical onboarding positive-path regression test; PR description updated. Commit: `3454e5edea9410e8dcf1994714c469f7ef931932`. CI push run `52415035689` is queued. Migration replay and RLS suite are not yet verified. PR remains draft.
- **PR #1176 Deno helper:** exact CI showed two remaining TypeScript overload errors for optional `deepStrictEqual` message. Fixed by branching on undefined before calling the overload. Commit: `e306e234b502da421e1a521cd8f32e768f46998d`. Exact-head CI `52415258506`, Schema Drift `52415258652` and Brand Constitution `52415258583` are queued. Do not claim verified yet.
- **PR #1177 contract classifier:** corrected regex escaping and fixed a confirmed `urllib.request` import-order defect in `verify_production_contract.py` after exact CI logs showed the import failure. Latest commit: `5429caf8eff8bcc5d43dc9ce272d4b0d224c880f`. Exact-head CI `52415282975`, Schema Drift `52415282971` and Brand Constitution `52415282983` are queued.
- The earlier #1177 contract-manifest failure on run `52414658631` was caused by generated contract/constitution artifacts being stale after the function-classifier behavior changed. The artifact diff included many function repairability/security flags; it must be reviewed as a security policy change, not blindly committed. The later exact-head run is pending.
- #1176's earlier unit run exposed the verifier import-order defect and ran against a base without #1177's per-function classifier fix. These are now separately fixed on #1177; #1176 must be rerun after the base integration includes the classifier/verifier repairs. Do not conflate the two PR heads.
- No production migration, live ACL, customer data, payments, secrets, DNS, hosting traffic or deployment was changed by these fixes.



### Contract-classifier review correction — 2026-12-29

- CI artifact diff on the first function-level classifier exposed an important false-negative: PostgreSQL permits `SECURITY DEFINER` after the dollar-quoted function body, not only before `AS`. The first classifier version would have downgraded many protected functions to repairable. It is not acceptable to merge that version.
- Corrected `function_has_security_controls()` to inspect both the function's own pre-body attributes and its post-body options, bounded to that function's own quoted body. Explicit targeted `REVOKE EXECUTE`, `REVOKE ALL` and `REVOKE ALL PRIVILEGES` are recognized.
- Added regression coverage for safe function, SECURITY DEFINER before body, SECURITY DEFINER after body, targeted EXECUTE revoke and targeted ALL PRIVILEGES revoke.
- Latest classifier/test commit: `e2318ec0034a512ca504cbaa28c959a31237c32e` on PR #1177. Exact-head CI is pending. The previous generated-artifact diff is stale relative to this latest implementation and must not be accepted as the final artifact change.
- Keep generated contract/constitution artifacts untouched until latest exact-head CI and canonical regeneration are reviewed together. Security classification changes are treated as a protected policy change, not a cosmetic manifest refresh.



### Exact CI outcomes — 2026-12-29 00:17 UTC

- PR #1166 push CI run `52415035689`: Agent Harness PASS; Edge Functions Type Check PASS; Unit Tests FAIL with exactly one test failure (`contractSignatureDrift.test.ts` expects per-function security classification; PR #1166's base still contains the old migration-wide classifier). 1,415/1,416 unit tests passed. This failure is addressed on PR #1177 but must be rerun after that classifier is integrated into the shared base. Migration Apply Clean and other checks remain queued.
- PR #1176 exact-head run `52415258506`: CI jobs still running/queued at last poll. Schema Drift run `52415258652` contract-manifest job failed on stale generated artifacts from the current branch baseline; this is not a pass. #1176 remains unverified.
- PR #1177 latest head `e2318ec0034a512ca504cbaa28c959a31237c32e`: CI run `52415483915` and Schema Drift run `52415483790` are queued. The previous contract-manifest artifact diff exposed post-body SECURITY DEFINER syntax and is superseded by the new parser + regression cases; latest run is required.
- The new #1166 onboarding test has not yet reached a completed migration-test result. Do not close or merge the staff guard until the exact migration replay and RLS attack suite pass.



### Deno helper follow-up correction — 2026-12-29

- Exact #1176 CI run `52415258506` caught an invalid escaped template literal in `assertStringIncludes` after the optional-message overload fix. The lint log pinpointed `supabase/functions/_shared/test-assert.ts:27:45`.
- Replaced the escaped template literal with plain string concatenation in commit `faea3ba8329eb898e1fc53ca771d8b786560f5f2`. PR #1176 description updated. Exact-head rerun required; the helper is still **not verified**.



### Staff invite acceptance regression coverage — 2026-12-29

- Extended PR #1166's `tests/database/04_rls_attack_suite.sql` with both sides of the invite guard: (a) an authenticated user setting the legacy custom GUC still cannot directly insert a staff identity without a valid invitation; (b) a matching authenticated user can redeem an unexpired owner-issued staff invite into a business with an available seat.
- Test commit: `3c12e4d90cb6723c03d7d23b835fd99682088fac`. PR #1166 description updated. Exact-head CI/migration replay is required; no pass is claimed.



### Consolidation decision — one P0 integration candidate (2026-12-29)

- Reconciled the Deno helper and production-contract classifier work into PR #1166's staff/security integration branch rather than maintaining parallel merge candidates.
- PR #1166's existing typed assertion aliases (`assert: typeof ok`, `assertEquals: typeof deepStrictEqual`) passed its Edge Functions Type Check; the separate wrapper experiment in #1176 introduced overload/syntax churn and is not the chosen implementation.
- Ported the function-level classifier into #1166 while preserving its newer security-name patterns. It now detects SECURITY DEFINER before and after quoted function bodies and targeted EXECUTE/ALL/ALL PRIVILEGES revocations. Extended regression tests cover both clause positions and targeted revokes.
- Consolidated #1166 latest head: `875b5c3617d92903c63e7f29651656c0a4435562`. Exact-head CI must rerun; generated artifacts still require canonical regeneration/review.
- PRs #1176 and #1177 were updated to state they are diagnostic/provenance branches superseded by the consolidated #1166 candidate. Preserve their branches; do not merge them independently or duplicate changes.



### Integration readiness boundary — 2026-12-29

- Consolidated P0 candidate PR #1166 is open/draft at head `875b5c3617d92903c63e7f29651656c0a4435562`; exact CI run `52416081795` is pending with all jobs queued at last poll.
- GitHub currently reports PR #1166 as `mergeable=false` against `integration/avenize-master-workstream-20261228`. Do not merge. After exact-head CI, reconcile the branch against the latest integration head and resolve any conflicts deliberately.
- Documentation PR #1175 and diagnostic branches #1176/#1177 also report `mergeable=false`; they remain draft/provenance only. Do not merge them independently. Preserve all branches while reconciling the single master path.
- Production remains unchanged. No migration has been applied to the live Supabase project.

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