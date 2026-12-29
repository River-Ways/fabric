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


### PR #1166 exact-head regression fix and CI certification boundary — 2026-12-29

- Initial CI run `52416081795` on prior head `875b5c3617d92903c63e7f29651656c0a4435562` failed one unit regression (1,415/1,416). Inspection showed the SQL fixture used bare `$` delimiters for the function body, while the classifier's dollar-quote parser expects PostgreSQL's valid `$$` or tagged `$tag$` delimiters. The fixture was malformed; the classifier behavior was not relaxed.
- Commit `a17ea6aeab24a25c0cfeba0282096a2b65087040` changes the fixture to the valid tagged delimiter `$body$` and preserves the after-body `SECURITY DEFINER` regression assertion.
- Exact-head push CI run `52417222257` completed **16/16 jobs successfully**: Design Constitution, Type Check, UX Gate, Agent Harness, Unit Tests, Lint, Session Lifecycle Contract, Schema Drift Check, Anti-Slop Release Gate, UI/UX Constitution, Localization Catalog Gate, Migrations Apply Clean, UI Contract, Edge Functions Type Check, Build, and Playwright E2E.
- Migration Apply Clean succeeded on the disposable CI database; unit tests succeeded. This establishes CI replay/test success only, not production migration execution, live RLS/ACL verification, independent penetration testing, or certification.
- Branch comparison against `integration/avenize-master-workstream-20261228` is **diverged**: candidate is 161 commits ahead and 103 behind; merge base `d103e25b37fcc748fb073582718ef1e8d5c7a2e8`. GitHub continues to report PR #1166 non-mergeable. Do not retarget, merge, or attempt an automated conflict resolution over this divergence. First produce a reviewed integration/reconciliation plan that preserves unrelated work and re-runs exact-head CI after any reconciliation.
- PR #1166 remains open and draft. Security candidate status: **implemented; CI verified; integration not reconciled; independent validation and certification pending; not released**.
- No production database, customer data, payment state, secrets, DNS, hosting traffic, or deployment configuration was changed.


### PR #1166 reconciliation impact inventory — 2026-12-29

- Compared both sides from merge base `d103e25b37fcc748fb073582718ef1e8d5c7a2e8`: integration branch has 103 unique commits / 44 changed paths; security candidate has 161 unique commits / 36 changed paths.
- **23 paths overlap** and require deliberate three-way review before reconciliation. Overlap includes CI/workflow policy, schema/contract generation, manifests, staff-scope guard migrations, RPC role-authorization closure, RLS attack suite, shared test shim, payment/Meta sources, and shared UI styles. A simple cherry-pick or conflict-marker-only resolution is not an acceptable security integration method.
- Integration-only work includes Ads/GA4 consent bridge, current production verification/certification scripts, CookieConsent and related tests, and the active master register. Candidate-only work includes tenant/invite guard migrations, bootstrap proof closure, invite-seat tests, contract classifier tests, and the consolidated security fixes.
- Next safe action: build a path-by-path reconciliation matrix from both sides and preserve integration-only Ads Gate/certification work while transplanting the candidate's security changes. Re-run all exact-head CI, especially migration replay, RLS attack suite, schema drift and UX gates. Keep PR #1166 open/draft until the reconciled candidate has a clean, reviewed ancestry and passes CI.


### Staff-scope migration rename and trust-boundary reconciliation finding — 2026-12-29

- The integration branch no longer contains candidate path `20261228154153_staff_identity_scope_guard.sql`; it contains `20261228231735_staff_identity_scope_guard.sql` instead. This is a migration-history/path divergence, not a simple same-file conflict.
- The integration version retains a trigger bypass based on `current_setting('app.avenize_staff_invite_verified', true) = 'true'` (alongside privileged database-role paths). The candidate's later proof-closure migration was specifically written to remove reliance on caller-settable invite GUC authorization and to prove founder bootstrap / invite redemption from transaction state.
- Do not overwrite the integration migration with the candidate's earlier file or delete/rename applied migration history. Reconciliation must preserve the integration migration as historical state and add/review a forward-only closure migration that safely replaces the final guard/accept-invite functions after all integration migrations.
- This confirms why direct merge/cherry-pick is unsafe. Before implementation on a clean integration-derived branch, inspect the complete candidate closure migration against the integration branch's latest function definitions and migration ordering, then port only reviewed changes. Exact-head CI must prove clean replay and the founder/invite positive and spoof-negative cases.


### Integration-derived staff invite proof candidate — PR #1190 — 2026-12-29

- Created clean candidate branch `security/staff-invite-transaction-proof-20261229` from the integration workstream; PR [#1190](https://github.com/River-Ways/fabric/pull/1190) targets `integration/avenize-master-workstream-20261228` and remains draft.
- Initial review of PR #1166's bootstrap/invite closure found a remaining trust-boundary gap: the trigger accepted the existence of a matching pending invite, but did not bind the privileged staff INSERT to the exact invite locked and consumed by `accept_invite`. A different SECURITY DEFINER function could potentially exploit that broad proof and bypass the canonical invite RPC's seat serialization / one-time consumption sequence.
- New forward-only final-order migration `supabase/migrations/zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_staff_identity_transaction_proof_closure.sql` was added. It preserves the founder bootstrap proof and replaces the invite-exists shortcut with a private transaction-scoped proof row keyed to the exact invite, actor, business, role and member kind. The staff trigger consumes the proof during INSERT; `accept_invite` asserts it was consumed before marking the invite used. API roles have no table privileges; only `postgres` and `supabase_admin` receive required access.
- Migration commit: `9820d8e8824778c2054b3ff247d0051ec113b2c6`; follow-up proof-consumption assertion commit: `a9fbe0871b4c863450b49d34d9bb8f863d68f329`.
- Added RLS attack regression in `tests/database/04_rls_attack_suite.sql`: a deliberately unrelated SECURITY DEFINER helper attempts a staff insert while a matching pending invitation exists; the trigger must reject it. The test then redeems through canonical `accept_invite` and verifies replay rejection. Test commit: `cf0d61a50c48feb72ec296cd5f2b3c592d0295b1`.
- PR #1190 currently changes only the final-order migration and RLS attack suite (2 files; 474 additions). GitHub metadata reports the PR open/draft and mergeable; branch comparison is currently diverged by 3 candidate commits / 2 newer base commits because the integration branch advanced after branch creation. Do not merge solely on this metadata; reconcile the newer base commits and re-run exact-head checks.
- Exact-head GitHub Actions lookup returned no workflow runs. Combined status currently reports Vercel `fabric` and `fabric-live` failures pointing to the Vercel build-rate-limit page. These are not application test results and no CI pass is claimed. No paid plan upgrade is authorized.
- Candidate status: **implemented on draft PR; not CI-verified; independent security review pending; not certified; not released**. No production migration, live ACL change, customer data, payments, secrets, DNS, hosting traffic, or production configuration was changed.
- Next actions: inspect current base advancement; run or restore a zero-cost exact-head CI path; validate migration replay, RLS attack suite, first-owner bootstrap, successful invite, unproven SECURITY DEFINER insert rejection, invite replay rejection, schema drift and full UX gates. Preserve PR #1166 and all diagnostic branches as provenance; do not merge them separately.


### PR #1190 validation queue — 2026-12-29

- Exact head remains `a9fbe0871b4c863450b49d34d9bb8f863d68f329`.
- GitHub Actions has now accepted three runs for this exact PR head; all were **queued** at the latest check (not yet passed):
  - CI run `52489463415` (run number 15263)
  - Schema Drift Check run `52489463320` (run number 12272)
  - Avenize Brand Constitution run `52489463453` (run number 15294)
- Vercel – fabric and Vercel – fabric-live still report build-rate-limit failures. Keep this separate from GitHub Actions test outcomes; no Vercel Free/Hobby quota bypass or paid upgrade.
- PR #1190 remains draft/open and GitHub reports mergeable=true. The base branch has advanced since the candidate branch point; comparison showed 3 commits ahead / 2 behind. Before merge or certification, reconcile the newer base commits and re-run checks on the final exact head.
- No CI result is claimed until all queued jobs complete and their logs/results are reviewed.


### PR #1190 exact-head test expansion — 2026-12-29

- Latest PR head: `441c8703bc6691077e0f3f2f22d33116ea7c77ce`. The RLS attack suite now additionally asserts that the transaction proof row is consumed (no current-transaction residue) and that authenticated clients have no SELECT/INSERT/UPDATE/DELETE privileges on the proof table.
- Exact-head GitHub Actions runs have been queued:
  - CI: `52489650625` — 15 jobs queued, including **Migrations Apply Clean**, **Unit Tests**, **Python Security and Manifest Tests**, Type Check, Lint, UX Gate and Agent Harness.
  - Schema Drift Check: `52489650697` — 7 jobs queued, including migration-test and contract-manifest.
  - Avenize Brand Constitution: `52489650674` — 1 job queued.
- GitHub now reports PR #1190 mergeable=true; the earlier mergeability=false response was stale. Branch history still needs the two newer base commits reconciled before final integration/merge. No merge performed.
- Vercel status continues to show a Free/Hobby build-rate-limit failure; this is separate from the queued GitHub Actions jobs. No paid upgrade.
- Status remains **implemented; CI queued (not passed); independent security validation pending; not certified; not released**.


### Final-base reconciliation and single-use invite proof hardening — PR #1198 — 2026-12-29

- Active security candidate: [PR #1198](https://github.com/River-Ways/fabric/pull/1198), branch `security/staff-invite-transaction-proof-final-integration-head-20261229`.
- Integration advanced repeatedly during reconciliation. A controlled two-parent merge commit preserved both histories and used the integration tree as base, overlaying only the reviewed forward-only migration and RLS test:
  - Integration parent at merge: `c882878deb69e89540966091e6799d3ea9ae8871`.
  - Prior candidate parent: `6d2cfa0735d3a0fba7bbc062211af235dd419b02`.
  - Reconciliation merge commit: `aa8a15e2c1480454d1239f27d16ffc6471dea735`.
  - Follow-up test commit: `10211d95457362a54121b07bee3b479400b21c41`.
- Additional review found the initial proof-table design allowed multiple proof rows in one transaction and deleted all rows matching actor/business/role/member kind. Hardened it:
  - Proof table primary key is now **transaction_id only**, enforcing one invite redemption proof per transaction.
  - Trigger selects the exact invite ID and deletes only that proof row.
  - Added a regression asserting the proof table primary key is exactly `transaction_id`.
- Final migration path: `supabase/migrations/zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_staff_identity_transaction_proof_closure.sql`. Existing integration migration history remains unchanged.
- Exact-head Actions for `10211d95457362a54121b07bee3b479400b21c41` were accepted:
  - CI run `52490931487` — 15 jobs queued, including Migrations Apply Clean, Unit Tests, RLS/security/manifest, Type Check, Lint and UX gates.
  - Schema Drift Check run `52490931490` — 7 jobs queued.
  - Avenize Brand Constitution run `52490931428` — pending/queued.
- Earlier PR #1190 run family `52489650625` remained queued at last check; Schema Drift run `52489650697` had schema-drift, dead-ui, design-constitution and shadowed-columns pass, while other jobs were cancelled. Earlier #1190 run family `524894...` was cancelled. None is a complete certification.
- The candidate branch has a two-parent merge preserving integration ancestry. Latest comparison showed candidate ahead 5 / behind 0 and PR #1198 metadata reported mergeable=true. The integration head was `c882878deb69e89540966091e6799d3ea9ae8871` at the latest fetch; recheck before merge because this branch has been moving.
- Vercel Free/Hobby still reports build-rate-limit failure; no paid upgrade, quota bypass, production cutover or production action.
- Earlier candidate PRs #1190, #1194, #1195, #1196 and #1197 are explicitly marked superseded/provenance. They remain open and unmerged; do not merge independently.
- Candidate status: **implemented; integration ancestry reconciled; exact-head CI queued, not passed; independent validation pending; not certified; not released**.
- Next: inspect exact-head CI results/logs, fix migration replay/RLS/unit failures on the active branch, rerun exact-head CI, then obtain independent security review. No production migration or live ACL change has occurred.


### Latest integration merge and proof-issuer restriction — PR #1198 — 2026-12-29

- The integration branch advanced after the previous reconciliation. Added another explicit two-parent merge preserving the current integration tree and the candidate history:
  - Latest integration parent at this merge: `3d07ca066959274b86c887c2a3e6063c11ba54f2`.
  - Prior candidate parent: `352b31434babd1bf6230a52f1e81c8d98e6dc032`.
  - Reconciliation merge commit: `c6499435e35b0933033048c63384f0b08b79e232`.
  - Follow-up exact-head test commit: `e02934ce632598fa09493d1922a7650bcd817a45`.
- Further tightened the trust boundary: migration-time verification now rejects any other SECURITY DEFINER function referencing `staff_invite_insert_proofs`; only canonical `accept_invite` may issue a proof. The RLS suite now asserts this and confirms neither the guard nor `accept_invite` uses the caller-settable invite GUC or `set_config` for authorization.
- Exact head `e02934ce632598fa09493d1922a7650bcd817a45` has fresh Actions runs:
  - CI `52491342202` — 15 jobs queued.
  - Schema Drift Check `52491342163` — 7 jobs queued.
  - Brand Constitution `52491342137` — 1 job queued.
- Latest comparison showed candidate ahead 9 / behind 0 relative to the integration branch at `3d07ca066959274b86c887c2a3e6063c11ba54f2`. PR metadata may briefly lag branch ref updates; verify the actual branch ref and current integration head before any merge. The PR remains draft.
- Status: **implemented; two-parent integration ancestry reconciled; exact-head CI queued, not passed; independent validation pending; not certified; not released**.


### Exact-head CI diagnosis and corrective commits — PR #1198 — 2026-12-29

- Exact-head CI for `e02934ce632598fa09493d1922a7650bcd817a45` completed with failures; it is not a pass:
  - CI `52491342202`: Unit Tests, Type Check, Lint, UX Gate, Design Constitution, UI/UX Constitution, UI Contract, Session Lifecycle, Agent Harness and Schema Drift job passed. Python Security/Manifest Tests and Migrations Apply Clean failed. Build and Playwright E2E were skipped due upstream failures.
  - Schema Drift Check `52491342163`: schema-drift, dead-ui, design-constitution, shadowed-columns and pricing-constitution passed; contract-manifest and migration-test failed.
  - Brand Constitution `52491342137`: passed.
- Failure evidence:
  - Migration replay failed because the proof-table migration unconditionally granted to `supabase_admin`, absent from the clean PostgreSQL CI fixture.
  - An earlier migration verifier searched `pg_get_functiondef` text for the default `VOLATILE` keyword; PostgreSQL's reconstructed definition did not contain that token, causing a false-negative guard assertion.
  - Contract classifier regressions: 12 assertions failed for security-sensitive payment/subscription/notification/webhook/automation/time-off operations.
  - Contract manifest generation changed checked-in artifacts; generated outputs were not yet committed.
- Corrective commits on active PR #1198 branch:
  - `4e70276b574fd56cbe3ee4029f5144b5d83fa3e3`: remove the brittle textual VOLATILE assertion from the verifier, restoring the intended role/tenant/search_path checks.
  - `789130242ad0a281899a8ba2ec45fd4862157863`: grant proof-table access to postgres and conditionally grant to supabase_admin only when that role exists.
  - `3f7caafa86440d8242d7c0d266581fabb74ae452`: restore conservative sensitive RPC name classification for payment, subscription, notification, webhook, automation, time-off and manual time-entry functions.
- These corrective commits are implementation only. The generated contract/manifest artifacts still require regeneration and review/commit, and the fixes require fresh exact-head CI evidence. No passing rerun has been observed yet.
- PR #1198 remains draft and unmerged. No production migration, ACL change, release, DNS or hosting cutover occurred.
- Status: **implemented fixes; exact-head revalidation pending; manifest artifacts pending; independent security validation pending; not certified; not released**.
- Next critical action: ensure CI is triggered for the new head, inspect generated manifest diffs, commit reviewed generated outputs, then rerun the complete CI + schema drift workflows. Do not merge until all required jobs pass and independent security review is recorded.

- Follow-up branch/base reconciliation check after corrective commits: integration ref advanced to `923b2b65be29b787bae20ababea8903b0091b49e`; PR #1198 candidate `3f7caafa86440d8242d7c0d266581fabb74ae452` compares ahead 12 / behind 34, status diverged, merge base `3d07ca066959274b86c887c2a3e6063c11ba54f2`. Preserve both histories and plan a reviewed two-parent reconciliation only after the candidate's manifest artifacts and exact-head validation are complete. Do not merge the current draft.


### Corrected migration diagnosis and final classifier edge case — PR #1198 — 2026-12-29

- Reviewed the actual migration-test log from run `52491342163`. It showed two independent replay failures:
  1. `refresh_business_metrics(uuid)` verification rejected the function because PostgreSQL's reconstructed `pg_get_functiondef` text did not reliably contain the default `VOLATILE` keyword. The verifier's substantive checks remain: request JWT role, original session role, tenant membership via `get_current_staff()`, secure `pg_temp` search path, and rejection of the invalid caller-owner check. The brittle VOLATILE-text assertion was removed; no authorization predicate was removed.
  2. The proof migration granted to `supabase_admin` unconditionally although the plain PostgreSQL CI fixture does not define that Supabase role. The grant is now conditional on role existence; the postgres grant remains explicit.
- Re-read the contract-classification regression tests. The prior broad pattern correction covered the named payment/subscription/notification/webhook/automation/time-off operations, but the existing `get_account_balance` test required an explicit `account_balance|balance` token. Added it in commit `06d7097eb82415fd933837afe2b65f063e06c23e`.
- Latest candidate head: `06d7097eb82415fd933837afe2b65f063e06c23e`. GitHub Actions lookup for both `pull_request` and `push` events returned no runs for this head; therefore no rerun pass is claimed.
- Generated contract outputs are still stale relative to the classifier changes. The prior failed Schema Drift run `52491342163` did upload artifact `18133104259` (generated from old head `e02934ce632598fa09493d1922a7650bcd817a45`); it is diagnostic evidence only, not safe to commit as current output. Regenerate from the exact latest tree and review all classification deltas before committing.
- Integration branch now points to `7306e164d5995256d034fbc25ba629991aa98fa1`. Comparison: candidate ahead 13 / behind 37, diverged; merge base remains `3d07ca066959274b86c887c2a3e6063c11ba54f2`. Preserve both histories; defer another reconciliation until candidate tests and generated outputs are clean.
- PR #1198 remains draft and unmerged. No production database, ACL, customer data, deployment, DNS or hosting change occurred.
- Status: **corrective code committed; CI rerun unavailable/not triggered; manifest regeneration pending; integration reconciliation pending; independent security validation pending; not certified; not released**.


### Classifier precision hardening — PR #1198 — 2026-12-29

- Follow-up review found the new broad payment token would also classify the test-only helper `payment_is_e2e_test` by name. Narrowed that single known sentinel exception while retaining the stronger database-definition checks: if the function is actually SECURITY DEFINER or has explicit privilege hardening, it remains security-sensitive.
- Added `payment_is_e2e_test` to the pure-helper negative regression set.
- Commits: `c4312b4f8e51d78a3d022cd3b48071a77b460a21` (classifier exception), `4ebb7b5bb8ee5e30a7e9b53411622324f62b7218` (regression test).
- A local regex-equivalence check confirmed all 12 named security-sensitive RPC examples are still matched; the test sentinel is excluded by the narrow code exception. This is a focused static check, not a substitute for the Python test suite or CI.
- Current candidate head: `4ebb7b5bb8ee5e30a7e9b53411622324f62b7218`. Actions still has no run associated with the previous corrected head; check again after this commit. Contract outputs remain pending regeneration from the exact tree.
- Status remains **implemented; full tests/CI pending; manifests pending; integration reconciliation pending; independent security review pending; not certified; not released**.

- Final status refresh after the two classifier commits: current candidate head `4ebb7b5bb8ee5e30a7e9b53411622324f62b7218`; integration base `7306e164d5995256d034fbc25ba629991aa98fa1`; compare is now ahead 15 / behind 37, diverged, merge base `3d07ca066959274b86c887c2a3e6063c11ba54f2`. No GitHub Actions run is associated with the latest head for pull_request, push or workflow_dispatch event queries. No current-head CI pass exists.


### Exact-head and integration drift refresh — PR #1198 — 2026-12-29

- Re-read the live PR and branch comparison after the latest classifier commits. PR #1198 remains open/draft, unmerged, and GitHub reports mergeable=false.
- Candidate head remains `4ebb7b5bb8ee5e30a7e9b53411622324f62b7218`. Current integration base resolves to `9ffe6e6b5a851a0d7cedd1d4b9e4c2b23107f2ba`. Compare is **diverged: candidate ahead 15 / behind 41**, merge base `3d07ca066959274b86c887c2a3e6063c11ba54f2`. Integration advanced by four commits since the previous recorded comparison; do not reconcile by cherry-picking blindly or merge the draft.
- Exact-head workflow lookups for `pull_request`, `push`, and `workflow_dispatch` return no runs. Combined commit status contains only Vercel `fabric` failure linking to the build-rate-limit/upgrade page; this is not test evidence and no paid plan upgrade is authorized.
- Inspected workflow definitions on the candidate: `.github/workflows/ci.yml` supports PRs targeting `integration/**` and manual dispatch; `.github/workflows/schema-drift.yml` also supports PRs targeting `integration/**` and manual dispatch; Brand Constitution supports PRs and manual dispatch. The connected GitHub tool surface exposes read and rerun-existing-run operations but no workflow-dispatch/create-run operation. No synthetic commit was added merely to force a run; the candidate branch's push filter would not match its current name anyway.
- Compare lists the candidate's current changed paths as the contract classifier, one migration verifier line, the final staff invite proof migration, the RLS attack suite and its classifier regression test. The generator source is available at the exact candidate ref, but outputs cannot be safely regenerated without executing it against the complete exact-head checkout. The old artifact from run `18133104259` remains stale and must not be committed.
- Current exact-head status: **implementation committed; no current-head CI run; generated manifests pending; 41-commit integration divergence unresolved; independent security validation pending; not certified; not released**. No production changes.
- Next: obtain a supported exact-head CI execution path (or a local full checkout/test environment), regenerate and diff all seven contract/constitution outputs from the exact candidate tree, then plan one reviewed two-parent reconciliation against the then-current integration head. Preserve Ads Gate and all integration-only work. Do not merge until all required checks and independent review pass.


### RLS attack-suite privilege-context correction — PR #1198 — 2026-12-29

- Reviewed the new invite-proof regression against the suite's explicit role-switching model and found a test defect: after canonical `accept_invite` and replay rejection, the test queried `public.staff_invite_insert_proofs` while still running as `authenticated`. That role is correctly denied SELECT, so the test would fail for the intended security boundary rather than prove cleanup.
- Corrected the test by resetting to the migration/connection owner immediately before the private-table cleanup assertion. Kept the subsequent `has_table_privilege('authenticated', ...)` assertions, which explicitly prove the application role still has no SELECT/INSERT/UPDATE/DELETE rights. The canonical redemption and replay attempts still execute as authenticated.
- Commit: `4ae4647a10918b6210d7c55aca13e22db83308d2` (parent `4ebb7b5bb8ee5e30a7e9b53411622324f62b7218`); branch ref update used an expected-SHA lease and succeeded. The exact modified file was re-fetched and verified at blob `8dd8ad7905b4816b2b8bd7f1ac97ab5ca47b7d0b`.
- Current candidate vs integration: diverged, candidate ahead 16 / behind 44; integration head `8688b2ef43354caea9ca824161043c844445db52`; merge base remains `3d07ca066959274b86c887c2a3e6063c11ba54f2`. Preserve both histories; no reconciliation or merge yet.
- Exact-head Actions queries for pull_request and push still return no runs. Combined status only reports Vercel fabric build-rate-limit failure; no test result. The corrected SQL test has not been executed in PostgreSQL yet.
- Status: **test defect corrected in code; execution unverified; generated manifests pending; 44-commit divergence unresolved; independent security validation pending; not certified; not released**. No production changes.


### Exact-head proof-flow static review and execution gate — PR #1198 — 2026-12-29

- Rechecked candidate head `4ae4647a10918b6210d7c55aca13e22db83308d2`, integration head `8688b2ef43354caea9ca824161043c844445db52`, and register branch head before updating this entry.
- Re-reviewed the exact candidate migration and RLS regression at that SHA:
  - `guard_staff_identity_scope()` is `SECURITY INVOKER`; its invite branch requires the exact transaction ID, invite ID, authenticated user, business, role and member kind, then deletes the matching proof before allowing the staff insert.
  - `accept_invite(text,text)` is `SECURITY DEFINER`, locks the pending invite, validates the authenticated user's email, role/member kind, inviter authority and seat, creates the proof, inserts the staff row, asserts proof consumption, and only then marks the invite used.
  - The proof table has RLS enabled, no API-role grants, and a transaction-ID-only primary key. The migration-time check rejects other SECURITY DEFINER functions that reference the proof table.
  - The RLS test now switches back to the migration/connection owner only for the private proof cleanup read; its explicit authenticated privilege assertions remain after that switch and still inspect the authenticated role's grants.
- This is source-level review only. No PostgreSQL instance or exact-head GitHub Actions run was available in this work session; no SQL execution, migration replay, or CI pass is claimed. Static inspection does not replace those checks.
- Fresh exact-head GitHub Actions lookups remain empty for `pull_request` and `push`; review and inline review-thread lists are also empty. Combined commit status still contains only the Vercel `fabric` build-rate-limit failure, not test evidence.
- Candidate/integration comparison remains diverged: candidate ahead 16 / behind 44; merge base `3d07ca066959274b86c887c2a3e6063c11ba54f2`. PR #1198 remains draft/unmerged. Do not merge or deploy.
- Ordered next actions: (1) obtain an exact-head PostgreSQL migration + RLS test execution path; (2) regenerate and review all seven contract/constitution manifests from the complete exact-head tree; (3) resolve failures and obtain fresh complete CI; (4) independently validate security; (5) only then reconcile the current integration history in one reviewed two-parent merge preserving Ads Gate and integration-only work.
- Status: **implementation present; static proof-flow review completed; database execution unverified; manifests pending; CI unavailable/no run; 44-commit divergence unresolved; independent security validation pending; not certified; not released**.


### PR-base reference correction — PR #1198 — 2026-12-29

- Re-fetched the live PR metadata and actual target branch ref. PR #1198 targets `integration/avenize-master-workstream-20261228`; its current live branch head is `fcb8dc44f55ef2a7b86e39791d0867133db8dfc7`.
- The correct candidate comparison against that actual PR target is **diverged, 16 ahead / 47 behind**, merge base `3d07ca066959274b86c887c2a3e6063c11ba54f2`. Earlier 16/44 figures compared against a different integration ref and must not be used for merge planning.
- Updated PR #1198's body to identify the correct target branch/head and comparison, and to state both Cloudflare preview builds are skipped/not deployed. PR remains open, draft, unmerged and non-mergeable.
- Static review also confirmed the preceding migration creates `staff_identity_scope_guard` as a BEFORE INSERT/UPDATE/DELETE trigger and verifies `accept_invite` is SECURITY DEFINER owned by `postgres` or `supabase_admin`. The new migration uses CREATE OR REPLACE, which preserves the existing function owner; this remains source-level evidence, not runtime validation.
- Status: **reference correction committed to PR metadata and register; candidate still 16/47 diverged; no exact-head Actions runs; PostgreSQL execution and manifests pending; not certified/released**.


### Caller-controlled service-role JWT claim bypass closed in candidate source — PR #1198 — 2026-12-29

- Further review found the trusted-maintenance branch still accepted `auth.jwt()->>'role' = 'service_role'`. Supabase's `auth.jwt()` reads the request JWT claims setting; it is not proof of the actual PostgreSQL role. A caller-controlled `request.jwt.claims` value must not independently grant the staff-trigger bypass.
- Corrected the forward-only candidate migration:
  - Removed the `auth.jwt()` service-role bypass. The service-role exception now requires the actual `current_user = 'service_role'`; the existing maintenance exception remains restricted to no-auth/no-claims `postgres` or `supabase_admin`.
  - Extended the migration-time verifier to fail if `auth.jwt()` appears in the staff identity guard.
  - Added a negative RLS attack regression: while authenticated, set the request claims role to `service_role`, invoke the unrelated SECURITY DEFINER staff-insert helper, and require an insufficient-privilege denial. Claims are then restored to authenticated for the canonical invite-positive path.
  - Known SECURITY DEFINER staff lifecycle routines inspected in the current candidate validate a real staff actor before their staff update; direct server-role maintenance still has the actual database-role path. Runtime compatibility remains unproven until the full suite executes.
- New candidate commit: `e9afd4a12bc3c6c20df929130686eff1525f903e`.
- Verified updated file blobs: migration `0402678cb771a5804cf600eaa32bbe48e429f31f`; RLS suite `0ae86252665aefe822ebbc5e961d9fce188f22b5`.
- Correct live PR-base comparison: candidate ahead 17 / behind 47; merge base remains `3d07ca066959274b86c887c2a3e6063c11ba54f2`. Exact-head GitHub Actions still has no `pull_request` or `push` run; combined status remains Vercel Free deployment-rate-limit failure, not test evidence.
- Status: **source fix committed; regression authored but not executed; no database/migration proof; manifests pending; 17/47 divergence unresolved; independent security validation pending; not certified/released**.


### Staging environment suitability check — PR #1198 — 2026-12-29

- Read-only inspection of Supabase project `avenize-staging` (`dirvyyngmsmphtgvkjoh`) found exactly **3** recorded migrations; latest recorded version is `20261127134517`.
- `public.staff` exists, but `public.staff_invite_insert_proofs` does not. The staging schema therefore does not contain the candidate's prerequisite schema and is materially behind the candidate migration chain.
- No DDL or data mutation was run against staging. The candidate migration and RLS attack suite were not applied there. The other connected Supabase project was not queried or modified.
- This staging project cannot certify the candidate by applying only the final migration: the missing intermediate migration chain would make an out-of-order replay invalid and unsafe.
- Status: **staging identified but unsuitable for exact-head replay; no database test executed; need a disposable database built from the complete candidate migration chain or an exact-head CI workflow**.


### Trusted maintenance boundary bound to actual session identity — PR #1198 — 2026-12-29

- A second spoof path was found after removing `auth.jwt()->>'role' = 'service_role'`: the maintenance exception still accepted empty `request.jwt.claims` while checking `current_user IN ('postgres','supabase_admin')`. Inside a SECURITY DEFINER function, `current_user` becomes the definer owner; a caller can clear a custom claims GUC. That combination was not a sufficient trust boundary.
- Forward-only candidate migration now limits the maintenance exception to `session_user IN ('postgres','supabase_admin')` (the actual connection identity) or the actual `current_user = 'service_role'` database role. No caller-editable JWT claim or custom GUC authorizes this branch.
- Migration verifier requires the `session_user` guard and rejects `auth.jwt()` in the identity trigger.
- Added a negative regression that resets role, uses `SET SESSION AUTHORIZATION authenticated` to model the API session identity, clears `request.jwt.claims`, calls the unrelated SECURITY DEFINER staff-insert helper and requires denial; then `RESET SESSION AUTHORIZATION` restores the original test session before canonical invite acceptance.
- PostgreSQL documents that SECURITY DEFINER changes `current_user` while `session_user` remains the session identity, and that RESET SESSION AUTHORIZATION restores the original authenticated session. This is the reason for the distinction. <https://www.postgresql.org/docs/16/sql-set-session-authorization.html>
- New candidate commit: `3856bcc319edc8f1d1a42d1e2ff813a24a209a4e`. Migration blob `a7f88989f38a4eef7225c2af02a1588069572bda`; RLS test blob `79273d3df15b99d6fb23e849674aebd79470aa5d`.
- Current comparison against actual PR target branch head `fcb8dc44f55ef2a7b86e39791d0867133db8dfc7`: diverged, candidate ahead 18 / behind 47; merge base `3d07ca066959274b86c887c2a3e6063c11ba54f2`. No exact-head Actions runs; Vercel Free deployment-rate-limit status remains a failure, not test evidence.
- Avenize staging is not suitable for replay: it has only 3 migration records through `20261127134517`, `public.staff` exists and the candidate proof table does not. No staging DDL was run.
- Status: **source corrections and regressions committed; SQL execution unverified; staging baseline unsuitable; manifests pending; 18/47 divergence unresolved; independent validation pending; not certified/released**.


### Live integration target advanced; merge-distance recalculated — PR #1198 — 2026-12-29

- Re-fetched both the GitHub PR object and the actual target branch ref. The PR object still reports its earlier `base.sha` snapshot `ba924401838224a9206ba42fa2c74db8dcc2f462`, while the live target branch `integration/avenize-master-workstream-20261228` now points to `0e06ffa81ecac77c2972acccbcd7c6538adc7fc6`.
- For safe merge planning, compared the candidate against the live branch ref, not the stale PR metadata snapshot: **diverged, 18 ahead / 49 behind**, merge base `3d07ca066959274b86c887c2a3e6063c11ba54f2`.
- Updated PR #1198 body to state both the live branch head and stale PR base snapshot, and to use the current 18/49 divergence. Previous 16/44 and 18/47 counts referred to earlier refs and are superseded.
- PR remains open, draft, unmerged and non-mergeable. Do not reconcile or merge until the current target branch history and Ads Gate/integration-only changes have been reviewed together.


### Authenticated-session regression setup corrected and maintenance path clarified — PR #1198 — 2026-12-29

- Re-review found the first unproven-invite regression still used `SET LOCAL ROLE authenticated` while the connection's `session_user` remained the privileged test user. Since the trigger's trusted maintenance exception correctly keys off the real session identity, that test could accidentally bypass the guard.
- Corrected the RLS attack suite so the original unproven-invite attempt, service-role JWT-claim spoof attempt, and empty-claims spoof attempt all execute after `SET SESSION AUTHORIZATION authenticated`. The suite uses `RESET SESSION AUTHORIZATION` before checking the private proof table, restoring the original database test session. Explicit authenticated privilege assertions remain.
- Clarified the migration's maintenance comment: trusted SQL maintenance and direct `service_role` statements are allowed; SECURITY DEFINER RPCs do not inherit the direct service-role bypass and must pass verified staff actor checks or canonical invite proof.
- Test file blob: `902a37bd3df51dd49b58db36798dd119b4998072`. Latest migration blob: `1a6325fa2af95a010c8f261fc8c1288ffe958639`.
- Latest candidate commit: `59910df99bedd4662cdab3dffdedec9e63a7a82a`.
- Live target branch advanced to `666ad9bbba6c1fe3f17b78e4c80caa97fac40fed`; candidate now diverged **21 ahead / 50 behind**, merge base unchanged at `3d07ca066959274b86c887c2a3e6063c11ba54f2`. PR metadata's `base.sha` remains stale at `ba924401838224a9206ba42fa2c74db8dcc2f462`.
- Exact-head Actions still return no `pull_request` or `push` runs. The only combined status is the Vercel `fabric` build-rate-limit failure; it is not test evidence. Staging remains unsuitable (3 migration records through `20261127134517`, no candidate proof table); no DB writes were made.
- Status: **source/test corrections committed; execution unverified; manifests pending; 21/50 divergence unresolved; independent validation pending; not certified/released**.


### Legacy onboarding RPC consolidated onto canonical owner transaction — PR #1198 — 2026-12-29

- Repository audit found `public.bootstrap_business(text,text,uuid)` still had an independent SECURITY DEFINER implementation that directly inserted a privileged owner staff row. The active Avenize client and onboarding domain documentation use `create_business_and_owner` as the only canonical onboarding path; the RPC attack matrix still lists the legacy wrapper twice as P1.
- Candidate migration now replaces the legacy RPC body with a compatibility wrapper that:
  - requires non-null `auth.uid()` and exact `p_user_id IS NOT DISTINCT FROM auth.uid()` equivalence;
  - delegates to `public.create_business_and_owner(p_business_name, NULL, p_staff_full_name, 'Owner')`;
  - preserves the existing return shape `(business_id, user_id, staff_id)`;
  - revokes execution from `PUBLIC` and `anon`, granting it only to `authenticated`;
  - is checked by the migration-time verifier for canonical delegation and absence of direct `INSERT INTO public.staff`.
- Added positive RLS-suite controls for canonical first-owner onboarding and legacy-wrapper onboarding. Both create an authenticated test founder and assert the owner staff row is linked to an active `group_owner` organization membership.
- This is source/test evidence only. The generated `supabase/security/RPC_ATTACK_MATRIX.md` has not been regenerated; its legacy `bootstrap_business` P1 rows are now stale relative to the candidate and must be refreshed from the approved generator before certification. Do not hand-edit generated matrix output.
- Latest candidate commit: `5891a552d499dd93a2cc93e53663d113c15cf6d5`. Migration blob `bd5fd477c9e59c9b1ef24e0e40f3b28c770e12f9`; RLS test blob `786d30c61831e19a44c932849964fc99aa7d73ca`.
- Live PR target `integration/avenize-master-workstream-20261228` advanced to `ad19be3456034180eab0208f0ee3e52c8cc225e5`; candidate comparison now **23 ahead / 52 behind**, merge base `3d07ca066959274b86c887c2a3e6063c11ba54f2`. PR metadata still reports an older base snapshot. Exact-head Actions remain empty; only Vercel Free build-rate-limit failure is reported.
- Status: **legacy and canonical owner paths unified in source; positive controls authored but not executed; generated RPC matrix stale; migration replay and full tests pending; 23/52 divergence unresolved; not certified/released**.


### Legacy onboarding wrapper caller binding and grants asserted — PR #1198 — 2026-12-29

- Strengthened the legacy `bootstrap_business` compatibility work:
  - migration-time verifier now checks that `anon` lacks EXECUTE and `authenticated` has EXECUTE on the wrapper;
  - RLS attack suite attempts to call the wrapper with a different user's UUID and requires `insufficient_privilege`;
  - positive compatibility test then calls it with the authenticated user's own UUID and verifies the resulting owner staff row plus active `group_owner` membership.
- Confirmed the canonical onboarding function's underlying `organizations.created_at` and `organization_memberships.created_at` columns default to `now()`, which is PostgreSQL's transaction timestamp; this is consistent with the first-owner trigger's same-transaction timestamp check. Source review only; no SQL replay.
- Latest candidate commit: `6986fbd202a5f7755219e62bfaf31d81a9bf276d`. Migration blob `ef1049eff6463b3e6862ea6881dc07d78594567e`; test blob `2ba89e492f62e43809c6a6acb35c89c555733753`.
- Live target remains `ad19be3456034180eab0208f0ee3e52c8cc225e5`; comparison now **24 ahead / 52 behind**, merge base `3d07ca066959274b86c887c2a3e6063c11ba54f2`. Exact-head Actions still show no runs; Vercel build-rate-limit is the only status.
- Status: **wrapper source, verifier and positive/negative tests committed; test execution remains unverified; generated RPC matrix still requires regeneration; 24/52 divergence unresolved; not certified/released**.


### SECURITY DEFINER staff-mutation surface reviewed — PR #1198 — 2026-12-29

- Extended static inventory review across the candidate's active staff-mutating SECURITY DEFINER paths:
  - `set_member_kind` resolves an active `auth.uid()` staff actor, restricts actor roles to owner/admin, scopes the target to the same business, and enforces owner-role restrictions.
  - `deactivate_staff` / `reactivate_staff` resolve an active actor, restrict roles, lock and scope the target to the actor's business, and enforce owner/admin/manager hierarchy.
  - `offboard_staff` resolves target business first, requires an active membership in that same business, resolves actor within the target business, checks owner/admin/manager authority, then locks and re-checks the target.
  - First-owner creation is routed through `create_business_and_owner`; legacy `bootstrap_business` now delegates to that same transaction. Invite acceptance is the only SECURITY DEFINER proof issuer.
- This is source-level inventory review only. The database test suite has not executed, so trigger/RPC runtime compatibility remains unverified.
- PR target live ref: `ad19be3456034180eab0208f0ee3e52c8cc225e5`; candidate comparison: **24 ahead / 52 behind**, merge base `3d07ca066959274b86c887c2a3e6063c11ba54f2`.
- Status: **static staff-mutator review complete for the inspected routines; test/migration execution pending; generated RPC matrix stale pending regeneration; no certification/release**.


### Live integration movement and canonical onboarding contract rechecked — PR #1198 — 2026-12-29

- Re-read the candidate migration at exact head `6986fbd202a5f7755219e62bfaf31d81a9bf276d` (migration blob `ef1049eff6463b3e6862ea6881dc07d78594567e`) and RLS suite blob `2ba89e492f62e43809c6a6acb35c89c555733753`.
- Cross-checked the canonical `create_business_and_owner(text,text,text,text)` definition in `20260825200000_onboarding_chain_repair.sql` (blob `b5a99a74cfbdea4e7955bd4079d3725437d1dd7f`): its return columns are `p_business_id` and `p_staff_id`; the legacy wrapper's `RETURN QUERY` maps these into the preserved `(business_id,user_id,staff_id)` result shape. The canonical function creates organization, business, active `group_owner` membership, owner staff row and general-channel membership in one transaction.
- Fresh ref reads show the live integration target moved again to `285baa304874f74de90a18d2432247dea0716846`. Candidate comparison is now **24 ahead / 54 behind**, still diverged from merge base `3d07ca066959274b86c887c2a3e6063c11ba54f2`. The previous 24/52 count and `ad19be...` target are superseded. Do not reconcile until the newer 54-commit target history is reviewed.
- PR #1198 remains open and draft, with `mergeable=false`. Exact-head Actions lookups for both `pull_request` and `push` still return no runs. Combined status still reports only Vercel `fabric` build-rate-limit failure; it is not test evidence. No paid Vercel upgrade.
- Source-level review found the wrapper's canonical return-column mapping consistent. It does not resolve runtime concerns: migration replay, PostgreSQL RLS attack suite, migration-time verifier, generated RPC matrix regeneration, and independent validation are still pending. No database or production changes were made.
- Status: **candidate source review extended; no tests executed; 24/54 divergence unresolved; generated RPC matrix stale; not certified/released**.


### PostgreSQL CI execution contract checked for authenticated-session regressions — 2026-12-29

- Inspected candidate workflow `.github/workflows/ci.yml` at blob `da5ee543a6e06eec82b3c5ada9db7cc94bd6e720`. The `database-tests` job provisions disposable PostgreSQL 15 with `POSTGRES_USER=postgres`, applies the compatibility shim and migrations with `psql -U postgres`, then runs `tests/database/04_rls_attack_suite.sql` with `psql -U postgres`. This confirms the candidate's `SET SESSION AUTHORIZATION authenticated` regression technique is supported by the intended CI privilege context; it does not constitute an execution result.
- Re-read the exact RLS suite (blob `2ba89e492f62e43809c6a6acb35c89c555733753`): first-owner bootstrap and legacy-wrapper positive controls switch to authenticated session identity; mismatched user binding is rejected; invite proof replay, JWT service-role spoof, empty-claims spoof, transaction cleanup and private-table ACL assertions remain present. The suite restores the original session authorization before privileged proof cleanup.
- Confirmed CI workflow `.github/workflows/ci.yml` is active. GitHub connector remains GET-only for workflow resources and no exact-head run exists; no workflow-dispatch action is exposed. Do not manufacture commits or claim execution merely to trigger a run.
- Reviewed the generator entry points: `scripts/security_inventory.py` owns `supabase/security/RPC_ATTACK_MATRIX.md`; `scripts/generate_contract_manifest.py` owns the contract/constitution artifacts. Both require the exact candidate tree for trustworthy regeneration. Candidate RPC attack matrix remains stale pending an executable checkout.
- Status: **test harness compatibility reviewed; no database tests executed; generated artifacts pending; not certified/released**.


### Staff identity closure — final wrapper and test review checkpoint — 2026-12-29

- Re-read the exact candidate migration blob `ef1049eff6463b3e6862ea6881dc07d78594567e` and the canonical onboarding definition blob `b5a99a74cfbdea4e7955bd4079d3725437d1dd7f`. The canonical `create_business_and_owner(text,text,text,text)` returns `(p_business_id uuid, p_staff_id uuid)`; the legacy wrapper selects those named columns and preserves its three-column `(business_id,user_id,staff_id)` result shape. It checks `auth.uid()` and exact equality with `p_user_id` before delegation.
- Re-read the exact RLS suite blob `2ba89e492f62e43809c6a6acb35c89c555733753`. Both first-owner positive controls run under `SET SESSION AUTHORIZATION authenticated`, set the CI/Supabase JWT claims, then reset session authorization before privileged read-back. The wrong-user wrapper call is expected to raise `insufficient_privilege`; anonymous/authenticated EXECUTE grants are asserted after reset. This is source review only; no PostgreSQL execution occurred.
- Re-read CI workflow blob `da5ee543a6e06eec82b3c5ada9db7cc94bd6e720`: the disposable PostgreSQL 15 job applies the full migration chain as `postgres` and then runs the RLS attack suite. The intended harness supports the superuser-to-authenticated `SET SESSION AUTHORIZATION` transition. No exact-head workflow run exists and the connector has no workflow-dispatch operation.
- The candidate's checked-in `supabase/security/RPC_ATTACK_MATRIX.md` remains stale: it still classifies two `bootstrap_business` entries as P1/no-caller-guard even though the candidate wrapper is now authenticated-user-bound and delegates to canonical onboarding. Do not hand-edit generated output. Regeneration must be run from the complete exact-head checkout and the full generator's results reviewed; generated artifacts cannot be reconstructed from partial file fetches.
- Fresh branch comparison: candidate `6986fbd202a5f7755219e62bfaf31d81a9bf276d` is 24 ahead / 54 behind live integration head `285baa304874f74de90a18d2432247dea0716846`, diverged from merge base `3d07ca066959274b86c887c2a3e6063c11ba54f2`. Keep PR #1198 draft and do not reconcile until both sides' changed files and integration-only Ads Gate work are reviewed.
- Exact-head Actions remains empty; combined status remains only the Vercel build-rate-limit failure. No CI/test pass is claimed. No database, production, customer, payment, secret, DNS, hosting, or paid-plan action occurred.
- Status: **source review extended; wrapper signature and mapping confirmed; generated RPC matrix stale; execution, artifact regeneration, independent validation, certification and release pending**.


### Invite redemption authority race closed at source level — 2026-12-29

- Further adversarial review found a time-of-check/time-of-use race: `accept_invite` validated the inviter's role without locking the inviter row, while the trigger rechecked it later. A concurrent demotion/deactivation could overlap redemption and leave the authorization decision dependent on statement timing.
- Candidate migration now reads the active inviter row with `SELECT ... FOR SHARE` for every invitation, retaining the row lock through transaction commit. It rejects missing/inactive/non-owner-admin-manager inviters; privileged admin/manager invitations still require owner/admin. The trigger independently rechecks the inviter, and the held lock prevents a concurrent role/activation update from slipping between check and insert.
- Migration-time verifier now requires the canonical `accept_invite` definition to contain the row-lock clause, so a later edit cannot silently remove this protection.
- Commit: `e1c4a8394085611319d013cb126fb1c91e86d42e`; migration blob: `6888abfaddc64424db0623f1e2d1a792ed8da209`.
- Existing RLS regression already covers an invite remaining unusable after the inviter is demoted before redemption. A true two-session race test is not in the current harness; the row-lock behavior is therefore source-level hardening, not concurrency-test evidence.
- Exact-head Actions remains empty; combined status remains only the Vercel build-rate-limit failure. Candidate comparison is now 25 ahead / 54 behind live integration head `285baa304874f74de90a18d2432247dea0716846`, merge base `3d07ca066959274b86c887c2a3e6063c11ba54f2`.
- Status: **race mitigation implemented and statically reviewed; no SQL execution or concurrency test; generated RPC matrix stale; not certified/released**.


### Integration overlap reconciliation and fresh CI evidence — 2026-12-29

- Reviewed the 14 integration-only changed paths from merge base `3d07ca066959274b86c887c2a3e6063c11ba54f2`; only three paths overlap the security candidate: `scripts/generate_contract_manifest.py`, `supabase/migrations/*_service_role_rpc_claim_guards.sql`, and `tests/security/test_contract_manifest_classification.py`.
- Ported the integration branch's expanded high-impact finance/legal/tenant table classifier and tests into the candidate while retaining the candidate's financial/subscription/notification/webhook/automation/time-off/manual-time-entry RPC classification and `payment_is_e2e_test` pure-helper regression. Candidate generator/test blobs now reflect both workstreams.
- Preserved integration's `refresh_business_metrics(uuid)` catalog volatility assertion using `pg_proc.provolatile = 'v'` rather than a brittle `pg_get_functiondef` text check. Candidate service-role migration blob now matches integration's reviewed version.
- The remaining 11 integration-only paths (workflows, webhook egress audit, security-launch audit, three edge functions, entity/access-boundary and legacy-RLS helper migrations, cross-module journey and historical-secret tests) remain untouched on the integration parent and will be preserved by the planned two-parent reconciliation. No blind cherry-pick or merge was performed.
- Candidate head: `4a4dbb8cfde503da6a9e2daed475f577b13d7fdf`; live integration head: `285baa304874f74de90a18d2432247dea0716846`; comparison: 29 ahead / 54 behind, still diverged. PR #1198 remains draft and unmerged.
- Fresh exact-head Actions now exist: CI run `52520283698`, Schema Drift run `52520283672`, Brand Constitution run `52520283690`. Brand Constitution completed **success**. Schema Drift's `dead-ui` job completed **success**; remaining jobs are queued. CI jobs have started/are queued; no overall CI or schema-drift conclusion yet.
- Combined commit status still includes Vercel build-rate-limit failure; do not upgrade the plan. This does not invalidate or replace the GitHub Actions results.
- Status: **integration overlap reconciled at source; Brand Constitution passed; dead-UI passed; CI and Schema Drift still running; migration/RLS runtime outcome pending; not certified/released**.


### RLS attack-suite failure traced to privileged test session identity — 2026-12-29

- First exact-head PostgreSQL 15 run `52520283698` proved the full migration chain applies cleanly and the schema is queryable. The RLS suite then failed at the staff self-promotion regression: the fixture user changed their own `role/member_kind` to owner.
- Root cause: the suite switched only `current_user` using `SET LOCAL ROLE authenticated`; `session_user` remained `postgres`. The new staff trigger intentionally permits trusted maintenance when `session_user IN ('postgres','supabase_admin')`, so later suite sections accidentally ran through the maintenance bypass. The earlier correction covered invite spoof tests only, not the entire RLS suite.
- Corrected the full test session model: all authenticated client sections now use `SET SESSION AUTHORIZATION authenticated`; transitions back to privileged fixture/maintenance setup use `RESET SESSION AUTHORIZATION`. The explicit `SET LOCAL ROLE service_role` positive control remains, and resets back to the original postgres session before client impersonation resumes. Updated header comments explain why `SET ROLE` alone is insufficient.
- Test file commit: `c8a85eb30fbab99750d67b5a20b86ef54135ae69`; blob `e5a688a3c3dc31036a76fb44fc548b0dd768760d`. This is a test-harness correction; it does not weaken the production trigger's trusted-maintenance boundary.
- A fresh exact-head run set has been created for commit `c8a85eb30fbab99750d67b5a20b86ef54135ae69`: Brand Constitution `52520898375`, Schema Drift `52520898439`, CI `52520898384`. Await the rerun before claiming the regression is fixed.
- Previous run evidence: migration apply succeeded; RLS suite failed at self-promotion; subsequent DB tests were skipped. No CI/DB gate is certified yet. Candidate now 30 ahead / 54 behind integration; PR #1198 remains draft/unmerged.
- Status: **root cause identified; RLS test harness corrected; rerun pending; not certified/released**.


### Anonymous-session assertion aligned with the trusted maintenance boundary — 2026-12-29

- Review of the first RLS rerun exposed one more obsolete assertion in the suite: the anonymous-role spoof case deliberately ran with `session_user=postgres` while expecting the trigger to deny the mutation. That expectation contradicts the explicit trusted SQL maintenance contract; postgres sessions are intentionally trusted regardless of caller JWT claims.
- Reworked the case to use `SET SESSION AUTHORIZATION anon` for the attempted mutation, then `RESET SESSION AUTHORIZATION` before clearing claims and returning to authenticated-session tests. It now tests the actual anonymous database role rather than expecting a trusted postgres session to behave like an API client.
- The suite now has no `SET LOCAL ROLE authenticated` sections. Authenticated client requests use `SET SESSION AUTHORIZATION authenticated`; privileged fixture work restores the original postgres session; the direct service-role positive control remains explicit.
- Commit: `85485a9aeb61ea4c62be87660f8b18def1b7512b`; RLS suite blob: `0b54b767f34fec8dafb4ddbd17fbe0c0960dc9b6`. Fresh exact-head Actions lookup has not yet surfaced a run; recheck before further changes.
- Status: **test harness model corrected for both authenticated and anonymous contexts; runtime rerun pending; no database certification**.


### Exact-head rerun registered after authenticated/anonymous session fixes — 2026-12-29

- Latest candidate head: `85485a9aeb61ea4c62be87660f8b18def1b7512b`; candidate remains 31 ahead / 54 behind integration head `285baa304874f74de90a18d2432247dea0716846`.
- Exact-head runs: CI `52521150270`, Schema Drift `52521150150`, Brand Constitution `52521150166`. Brand Constitution completed **success**. CI and Schema Drift are queued with no job conclusions yet.
- Prior head `4a4dbb8cfde503da6a9e2daed475f577b13d7fdf` provided partial evidence only: Design Constitution, Schema Drift Check, Lint, Anti-Slop, Session Lifecycle, UI/UX Constitution, Agent Harness, Unit Tests, Brand Constitution, dead-ui, design-constitution and shadowed-columns passed. The migration job applied every migration and passed schema queryability, but the RLS suite failed at staff self-promotion; downstream database checks and several CI jobs were cancelled. Do not transfer that failed RLS result to the latest head.
- The first RLS failure's test-session root cause was fixed, and a stale anonymous-claim assertion was changed to use an actual `anon` session instead of the trusted postgres maintenance session. Latest rerun is the required runtime evidence.
- Status: **partial gates passed on prior head; Brand Constitution passed on latest head; latest CI/Schema Drift queued; PostgreSQL RLS and downstream database tests still unverified**.


### Latest PostgreSQL security gate passed; generated-contract review opened — 2026-12-29

- Exact candidate head: `85485a9aeb61ea4c62be87660f8b18def1b7512b`; CI run `52521150270`, Schema Drift run `52521150150`, Brand Constitution run `52521150166`.
- **PostgreSQL 15 Migrations Apply Clean completed successfully** on the exact candidate head. The job applied every migration, asserted the schema was queryable, and passed the RLS attack suite, money-table write lockdown, pre-auth account lockout RPC, legacy public RPC lockdown, quote portal minimization/signature contract, passkey trusted-IP rate limit, platform error ingest scope/rate limit, payment E2E closeout, security-event isolation, trigger field resolution/shadowed columns, notification email route, export runtime context, multi-user organisation journeys, and executable column-writing functions.
- This is the first successful exact-head runtime result for the corrected authenticated/anonymous session model. It supersedes the earlier RLS failure on head `4a4dbb8`; it does not establish a true two-session invite race test or production certification.
- Latest Brand Constitution run completed **success**. CI run `52521150270` remains in progress: Agent Harness, UI Contract, Type Check, Migrations Apply Clean, UI/UX Constitution and Design Constitution passed at last poll; UX Gate and Unit Tests were in progress; Python Security/Manifest, Session Lifecycle, Schema Drift, Lint, Edge Functions Type Check, Anti-Slop and Localization jobs were queued. No overall CI pass is claimed.
- Schema Drift run `52521150150`: `dead-ui` passed; `contract-manifest` failed because the checked-in generated artifacts are stale. The exact-head workflow generated and uploaded artifact `generated-contract-artifacts` (artifact ID `18144701882`, SHA-256 `28c372cc2ec144c817fb0c8a9c41d6b0bc33c205af04af9f5b93dbfc7947bb97`). The generator reported 1,208 contract objects (545 tables, 6 views, 647 functions, 10 buckets, 36 edge functions); every frontend reference resolved.
- Artifact/log review identified regenerated changes in the production contract, RPC manifest, schema manifest and trigger manifest; policy, index and edge-function manifests were unchanged. The RPC manifest diff contains a large set of security_sensitive/repairable reclassifications as well as canonical defining-migration updates for `accept_invite`, `bootstrap_business` and `guard_staff_identity_scope`. These classifications affect integrity repair policy and must be reviewed as security-policy changes. Do **not** blindly commit the generated artifact or hand-edit generated outputs. Confirm every demotion is justified by the exact function definition, later grants/revokes and security-name patterns; then regenerate/review the complete seven-file artifact from this exact checkout and commit only the reviewed result.
- Candidate remains **31 ahead / 54 behind** live integration head `285baa304874f74de90a18d2432247dea0716846`, merge base `3d07ca066959274b86c887c2a3e6063c11ba54f2`. PR #1198 remains draft/unmerged. Combined status still reports Vercel `fabric` build-rate-limit failure; no paid upgrade.
- Status: **migration replay and RLS/runtime security suite verified on exact candidate head; Brand Constitution verified; overall CI and Schema Drift incomplete; generated security classification review is the active blocker; no independent certification, integration merge or release**.

### Exact-head CI failures triaged; classifier false-positive correction committed — 2026-12-29

- CI run `52521150270` on candidate `85485a9aeb61ea4c62be87660f8b18def1b7512b` now confirms **Migrations Apply Clean PASS**, including the full PostgreSQL 15 migration chain and RLS attack suite; **Unit Tests PASS**; Agent Harness, UI Contract, Type Check, UI/UX Constitution and Design Constitution also passed at last poll.
- Python Security and Manifest Tests failed on two cases:
  1. `payment_is_e2e_test` was overclassified as security-sensitive because the broad `payment` name pattern matched a pure E2E predicate. The classifier now skips only this exact name for name-based classification, while still inspecting its own SECURITY DEFINER definition and exact privilege grants/revokes. Fix commit: `994688bdc46b29490f5de8ee567c221a73501c54`. This commit triggered fresh CI `52522223634`, Schema Drift `52522223646`, and Brand Constitution `52522223781`; Brand Constitution passed, other runs queued at registration.
  2. `test_remaining_historical_negative_controls_are_scoped` failed in the historical secret scanner suite (reported at `tests/security/test_historical_secret_scan.py:325`). Root cause is not yet established; do not weaken scanner detection or broaden fixture exceptions. Trace the exact fixture/path/context before changing code or test expectations.
- Schema Drift run `52521150150`: `dead-ui` and `schema-drift` passed; `contract-manifest` failed because the generated contract/constitution artifacts were stale. The exact-head generated artifact is `18144701882`; its security-classification diff remains under review. No generated artifact was committed.
- At last poll, UX Gate and Lint were still running; Session Lifecycle, Edge Functions Type Check, Anti-Slop, Localization, and several Schema Drift jobs remained queued. Overall CI and Schema Drift are not passed.
- Candidate comparison remains 31 ahead / 54 behind live integration head `285baa304874f74de90a18d2432247dea0716846`, merge base `3d07ca066959274b86c887c2a3e6063c11ba54f2`. PR #1198 remains draft/unmerged. Vercel build-rate-limit is still the only combined commit status; no paid upgrade.
- Status: **PostgreSQL migrations/RLS and unit tests verified on head `85485a9a`; one classifier false positive fixed on head `994688b`; historical-secret regression and generated-manifest review remain open; new exact-head reruns pending; no certification, integration merge or release**.

### Historical scanner integration regression corrected; latest exact-head execution still pending — 2026-12-29

- Previous merge-ref security suite failure was traced precisely to `test_remaining_historical_negative_controls_are_scoped` at line 325 of the integration-side test file. The failing fixture passes a line from `scripts/security_launch_audit.py` whose runtime text is a double-quoted wrapper around a single-quoted synthetic Tesseract token. The scanner's path-scoped allowlist handled the bare and other quoted forms but omitted this exact representation.
- Candidate commit `e616ecf51e37fc8b0be12eace336848daaf062d6` carries forward the current integration-side scanner implementation and adds only that exact representation to `double_quoted_tesseract_literals`. The allowlist remains restricted to `scripts/security_launch_audit.py`; arbitrary paths and lines are not suppressed. The candidate's scanner file blob is `cc8e0abf40aed9d34d667e532d5f63203ecfadba`.
- The earlier security-suite run `52521150270` / job `162490641950` executed against synthetic PR merge commit `e07d7da2d373d4332e55eac9b10412fdc8febc56`, not the standalone branch head. It ran 33 security tests and failed exactly two: the payment helper name classifier (fixed by the candidate's exact `payment_is_e2e_test` exemption) and this scanner fixture mismatch (fixed in `e616ecf`). No subsequent exact-head Actions run has yet been returned for `e616ecf`; the corrections remain unverified until the suite is rerun.
- Candidate comparison remains 33 ahead / 54 behind integration head `285baa304874f74de90a18d2432247dea0716846`, merge base `3d07ca066959274b86c887c2a3e6063c11ba54f2`. PR #1198 remains open/draft/unmerged. Vercel build-rate-limit remains the only combined commit status.
- Status: **root causes traced and code corrections committed; scanner test and full CI rerun pending; generated manifest security review outstanding; no certification, merge or release**.


### Authoritative checkpoint — candidate head, workflow visibility and register reconciliation — 2026-12-29 14:11 WAT

- Re-read PR #1198 from GitHub. The live PR is open, draft, unmerged; actual head branch `security/staff-invite-transaction-proof-final-integration-head-20261229`, exact head `e616ecf51e37fc8b0be12eace336848daaf062d6`, target `integration/avenize-master-workstream-20261228`. The PR description contains a conflicting reference to `6986fbd202a5f7755219e62bfaf31d81a9bf276d`; that SHA is not the live PR head and must not be used as candidate evidence. Earlier description snapshots also contain stale divergence counts and stale status summaries.
- Live compare against integration ref resolves to base head `285baa304874f74de90a18d2432247dea0716846`; candidate is **33 ahead / 54 behind**, merge base `3d07ca066959274b86c887c2a3e6063c11ba54f2`. Keep this live compare as the current reconciliation baseline.
- Exact-head workflow lookups for `e616ecf51e37fc8b0be12eace336848daaf062d6` returned no Actions runs for either `pull_request` or `push`. Combined status contains only Vercel `fabric` failure at the build-rate-limit upgrade URL. This is an external preview status, not a test result; do not purchase an upgrade.
- The exact candidate commit is confirmed to modify only `scripts/security_launch_audit.py`; its commit title is `fix(security): scope historical scanner fixture exception exactly`. The exact historical fixture correction is committed, but no subsequent security-suite, PostgreSQL replay/RLS, Schema Drift or full CI run has been observed for this head. Previous PostgreSQL/RLS pass on `85485a9` does not certify later candidate heads.
- Register branch remains at `0e95ca72c18b43ee5d1bb49d6034125447ab0a9d` before this entry. This append records the authoritative live state; no candidate code, migration, production resource, customer/payment data, secret, DNS or hosting configuration was changed in this checkpoint.
- **Current ordered blockers:** (1) obtain exact-head automated execution for security/manifest tests and PostgreSQL migration/RLS suite; (2) resolve exact-head Schema Drift and regenerate/review all seven generated contract artifacts from a complete exact checkout; (3) resolve stale PR description references; (4) reconcile the 54-commit integration divergence with a deliberate two-parent merge preserving integration-only/Ads Gate work; (5) independent security review. PR #1198 remains draft/unmerged; not independently validated, certified or released.


### Workflow trigger diagnosis — 2026-12-29 14:12 WAT

- Inspected the exact candidate's `.github/workflows/ci.yml`, `.github/workflows/schema-drift.yml` and `.github/workflows/brand-constitution.yml`. CI has a `pull_request` trigger targeting `main` and `integration/**` with no path filter; Schema Drift has a `pull_request` trigger targeting the same branches and includes `scripts/**`; Brand Constitution has an unrestricted `pull_request` trigger. PR #1198's base branch therefore matches all three workflow trigger declarations, and its changed scanner path matches Schema Drift's path filter.
- The candidate branch is not included in CI's push branch patterns, but that does not explain the absent PR event. The workflow files declare `workflow_dispatch`, however the connected GitHub actions available in this session expose run/job/artifact reads and reruns, not workflow dispatch. No synthetic code commit was created to force a run. Root cause of absent PR Actions runs is still unknown; do not claim Actions disabled, quota exhausted or workflow misconfigured without direct evidence.
- PR #1198 description's first candidate-head line was corrected from the stale `6986fbd...` reference to the actual live head `e616ecf51e37fc8b0be12eace336848daaf062d6`; the appended metadata correction remains for audit history. PR remains draft/unmerged.
- Register append commit: this entry only documents trigger eligibility and the PR description correction. No workflow execution, source-code change, database migration, production action or deployment occurred.


### GitHub Actions service cross-check — 2026-12-29 14:13 WAT

- Direct GitHub Actions API reads confirm workflows CI (ID `327395642`) and Schema Drift Check (ID `335004950`) are `active`; this disproves any assumption that these workflow definitions are globally disabled.
- Repository-wide recent run listing shows Actions continues to schedule other PRs against the same integration base. Example: PR #1203 has Schema Drift run `52527746596` and Brand Constitution run `52527746578`, both queued from a pull_request event at 13:10 UTC. The same base ref is `integration/avenize-master-workstream-20261228` at `285baa304874f74de90a18d2432247dea0716846`.
- Exact candidate SHA `e616ecf51e37fc8b0be12eace336848daaf062d6` still has zero workflow runs in the Actions API query by `head_sha`. This narrows the problem to candidate-specific event/run creation or visibility; the exact cause remains unproven. Do not attribute it to exhausted quota, disabled Actions, branch filter or billing without evidence.
- The available GitHub connector has no workflow-dispatch action. Its generic GitHub fetch supports GET only; no dispatch POST was attempted. Do not create an empty/synthetic commit merely to generate checks. The next safe route is to obtain a legitimate source/test change only if a real defect is found, or have an authorized maintainer manually dispatch the active CI and Schema Drift workflows for the exact candidate SHA.
- Register append commit follows `823547906de0c860905987be1ecb8f96f95b5aee`. No source code, workflow configuration, production resource or customer data changed in this cross-check.


### Role-only JWT graph-writer bypass found and fixed in candidate — 2026-12-29

- Re-read CI 52522223634 and Schema Drift migration job 162494275991. PostgreSQL 15 migration replay and RLS suite passed on synthetic merge checkout b72777202b171dd27ab30b7ddc855a1e785f4648, but the cross-module journey failed at: JOURNEY 8: non-member browser caller wrote to another tenant's graph.
- Root cause: link_entities considered a JWT present only when request.jwt.claims->>'sub' was non-null. Supabase anonymous JWTs contain role=anon without sub, so the function treated them as trusted no-JWT internal sessions and inserted a cross-tenant edge. This is a real authorization defect, not a fixture-only failure.
- Added forward-only migration supabase/migrations/zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_link_entities_claims_authorization.sql.
  - Any non-empty claims object is now treated as a browser context unless role is explicitly service_role; browser contexts must be members of the target business.
  - Empty-claims internal sessions and explicit service-role JWTs retain the intended internal path.
  - Direct function execution is revoked from PUBLIC, anon, and authenticated; service_role retains it. Reviewed repository caller path is the SECURITY DEFINER event handler; no direct authenticated-client caller was found.
  - Migration-time verifier asserts the ACL and role-aware claims guard.
- Commit: d0dcea307769abf9bad2698e429d3bd3b97ea2f5; migration blob 7a7ffa33e1c790e4477f42ce038d0e5446f8a7b6.
- Existing tests/database/16_cross_module_journeys.sql already contains role-only anon and non-member JWT regression assertions; the failing CI execution confirms the anon assertion catches the defect. The new migration has not yet been replayed. Exact-head runtime verification remains mandatory.
- Evidence correction: CI run 52522223634 and Schema Drift run 52522223646 were associated with candidate head 994688bdc46b29490f5de8ee567c221a73501c54 via synthetic merge checkout b727772...; they do not test later scanner fix e616ecf... or new migration d0dcea3.... The scanner failure on that run predates its exact fixture correction in e616ecf. Do not report the old scanner failure as a regression on current head.
- On the 994688b merge checkout: Python security suite failed only the historical scanner fixture assertion; migration job passed migration replay and RLS suite, then failed the cross-module journey on the anon role-only JWT. Schema Drift contract-manifest failed because generated outputs were stale; artifact 18145077114 contains seven generated files and requires full security-classification diff review before any commit.
- Current PR #1198 head is d0dcea307769abf9bad2698e429d3bd3b97ea2f5, open/draft/unmerged. Current migration and scanner corrections are not yet validated on the latest merge ref. Candidate is not certified, integrated or released.
- Ordered blockers now: (1) exact latest-head PostgreSQL migration/RLS/cross-module journey and Python security tests; (2) full seven-file generated contract artifact review and regeneration; (3) resolve integration divergence (previous baseline 33 ahead /54 behind; recompare after this commit); (4) independent security review; (5) only then deliberate two-parent reconciliation and release-readiness decision. No production migration, customer/payment change, secret, DNS/hosting cutover or paid Vercel upgrade.


### Graph-writer guard hardened; regression matrix expanded; generated-manifest review progressed — 2026-12-29

- Current candidate PR #1198 head: e212bc7984d364420d0d638baec037a19ea7f854 (open/draft/unmerged).
- The first graph-writer correction (d0dcea307769abf9bad2698e429d3bd3b97ea2f5) fixed role-only anon JWT classification and removed direct authenticated/anon function execution. Adversarial source review then found two fail-open edge cases before runtime: JSON scalar null claims could make a PL/pgSQL IF expression evaluate NULL, and an absent role claim could make NOT v_is_service_role evaluate NULL. Both are corrected:
  - 44b67b9d6803e04508f7c0ea31b72640415f6c86 rejects non-object JWT claims with SQLSTATE 42501.
  - ddb79a67ed67482cdc0e46b63382a26e16e55387 coalesces a missing role comparison to false.
- Regression expansion commit e212bc7984d364420d0d638baec037a19ea7f854 adds explicit positive service_role JWT graph-write coverage and negative malformed-claims coverage to tests/database/16_cross_module_journeys.sql. Existing assertions cover empty-claims internal writes, role-only anon denial and non-member user JWT denial. This is a source-level test addition; no runtime pass is claimed.
- Rechecked generated contract artifact 18145077114 (seven files, produced by the older candidate head 994688bdc46b29490f5de8ee567c221a73501c54). The RPC-manifest false reclassifications include pure immutable authority-rung helper; trigger-only invoice/staff automation functions; business-created config/default seeding triggers; timestamp/location sync trigger helpers; and invoker-only user activity/streak helpers. The user activity/streak tables have RLS enabled and no authenticated UPDATE policy; their functions are not SECURITY DEFINER and no exact function privilege grant/revoke/search_path hardening was found. These specific demotions are source-justified, not yet committed. The artifact is stale relative to latest head and cannot be used as the final generated output.
- The same artifact's schema manifest adds staff_invite_insert_proofs (expected private transaction proof table); trigger manifest rises from 255 to 296 and enumerates integration-side event, audit, tenant-link, sync and lifecycle triggers. The production contract table classifier has additional security-sensitive promotions; full per-object diff review is still required before accepting the artifact. Policy, index and edge-function manifest changes must also be checked, even if unchanged in the older run.
- Current live integration target head is 7084aaa5b8297f549c6fae87afef2e10d0903a7a. Candidate comparison is 37 ahead / 60 behind; merge base remains 3d07ca066959274b86c887c2a3e6063c11ba54f2. Target advanced during this work; this is the new reconciliation baseline.
- Actions API has no run for latest head e212bc7984d364420d0d638baec037a19ea7f854. Prior run 52522223634 tested candidate head 994688b via synthetic merge checkout b727772; it passed migrations/RLS but failed the cross-module journey on role-only anon JWT, and its Python scanner failure predates e616ecf. Neither result certifies the latest branch.
- Ordered blockers: (1) latest-head full PostgreSQL migration/RLS/cross-module journey and Python security suite; (2) latest-head Schema Drift and full seven-artifact regeneration/review; (3) reconcile 37/60 divergence with target now at 7084aaa5; (4) independent security review; (5) deliberate two-parent integration merge only after gates pass. PR remains draft/unmerged. No production database/customer/payment mutation, secret/DNS/hosting change, release or paid Vercel upgrade.


### Automation trigger security defect and invoice-created workflow fixed in candidate — 2026-12-29

- Generated RPC-manifest review identified a call-chain gap: check_deal_automations, check_invoice_automations and check_staff_automations call execute_automation_action, a SECURITY DEFINER function revoked from PUBLIC/anon/authenticated and granted to service_role. Their prior SECURITY INVOKER execution context could not call the private executor for ordinary authenticated writes. check_task_automations shared the same call pattern.
- Added final ordered migration supabase/migrations/[180-z-prefix]_automation_trigger_execution_security.sql; commit 09e7d1240fb830f195004b630eee0b85d846a97f; blob 7dd444e445e06e87baf82e2c4b54640c4b11dcb1.
  - Adds automation_trigger_context_allowed(uuid), SECURITY DEFINER with pinned search_path. Empty-claims internal sessions and service_role JWTs are trusted; other JWT contexts require membership in the target business; malformed/non-object claims raise 42501.
  - Converts deal, invoice, task and staff trigger handlers to SECURITY DEFINER with pinned search_path; each checks the context helper before reading/dispatching automations.
  - Revokes direct API execution from PUBLIC, anon and authenticated on helper/handlers; grants service_role. The private execute_automation_action remains service_role-only; no direct authenticated execution grant was added.
  - Migration verifier checks executor ACL, helper/handler SECURITY DEFINER and search_path, guard and executor call presence, trigger attachment, and invoice trigger INSERT+UPDATE event bits.
- The same migration fixes invoice-created automation: prior code compared NEW.id with OLD.id inside an UPDATE-only trigger, so invoice_created never fired. Trigger now covers INSERT OR UPDATE; INSERT dispatches invoice_created, UPDATE dispatches invoice_paid only on the paid transition.
- Expanded tests/database/16_cross_module_journeys.sql with Journey 9:
  - Authenticated member automation execution positive control.
  - Non-member and role-only anon denial controls.
  - service_role JWT and empty-claims internal positive controls.
  - Invoice-created on INSERT and staff-joined automation execution.
  - Malformed/non-object claims rejection.
  - Test fixtures are isolated from prior journeys and use valid deal stage values.
  - Test commit 645b9afa13e9dd190b6932494bc7ea2dfb30a660; blob b488cb46d440696b2f11c09daae87895ba2bb408.
- These are implementation and authored regression tests only; no PostgreSQL execution or CI pass yet. The migration's catalog verifier is not a substitute for executing the migration and test suite.
- Current PR #1198 head 09e7d1240fb830f195004b630eee0b85d846a97f; title now reflects staff, graph and automation authorization boundaries; open/draft/unmerged. Live target branch head 0f8cbb86b6ec428cf4f7890885d4507163daddc4. Candidate is 50 ahead /66 behind from merge base 3d07ca066959274b86c887c2a3e6063c11ba54f2. This supersedes 37/60.
- The older generated RPC manifest's false demotions for check_deal_automations, check_invoice_automations and check_staff_automations are addressed structurally by making them guarded SECURITY DEFINER trigger handlers; the final generated artifact must be regenerated on the latest head to confirm these are now classified sensitive. The old artifact remains stale.
- No Actions run references current head. Run 52522223634 only tested older head 994688b via synthetic merge checkout. Latest PostgreSQL migration/RLS/journey tests, Python security tests and seven-artifact Schema Drift run remain outstanding.
- Ordered blockers: (1) exact latest-head CI + PostgreSQL 15 migration/RLS/Journey 9; (2) regenerate and review all seven generated contract artifacts on latest head; (3) reconcile 50/66 divergence with target at 0f8cbb8; (4) independent security review; (5) deliberate two-parent integration reconciliation only after gates pass. No production migration, customer/payment mutation, DNS/hosting change, release or paid Vercel upgrade.


### Journey 9 automation regression tests hardened — 2026-12-29

- Reviewed the automation executor in supabase/migrations/007_automations.sql. It deliberately catches action exceptions, records an automation_runs row with status='failed', and returns the run ID. The prior regression test's COUNT(*)-only positive checks could therefore pass even if every automation action failed.
- Corrected Journey 9 to require status='success' and exactly one total run for deal-stage, invoice-created, staff-joined and task-completed positive controls. The service_role JWT and empty-claims internal controls each require successful execution; non-member and role-only anon contexts must create no additional run.
- Added the fourth handler (task_completed) to Journey 9. The task fixture follows the actual schema: status todo -> done, with valid business, assignee and creator IDs. It is removed during fixture cleanup. All four handler types are now exercised by the journey test.
- Corrected Journey 9 failure-message escapes from literal backslash-n to actual SQL newline escape sequences.
- Latest test commit f9637648e850cd7903f33eda6ecc618de4ad069c; blob 8df30ea6dbb05325eff9a18bb3adb72f7e8c09de. Earlier fixture cleanup/expansion commit 071f6e44211c74ebb5f002553d26d15d14a3e31c; earlier task coverage commit 6fbf98a712f0a8e3bb039ce6d6153437e97f9178; newline correction commit 26aa5e9c49042a4ec926e9f6f43acbb964533cbd.
- Schema Drift workflow is active and its workflow file explicitly executes tests/database/16_cross_module_journeys.sql. However, latest candidate SHA f9637648e850cd7903f33eda6ecc618de4ad069c has zero pull_request and push workflow runs. No runtime test or CI pass is claimed.
- PR #1198 remains open/draft/unmerged. Latest target head 3718d611cb3fb5d41951fd2d4915e54c9aee9568; candidate 54 ahead /81 behind; merge base 3d07ca066959274b86c887c2a3e6063c11ba54f2. Target branch advanced again; previous 50/66 and 50/81 counts are superseded.
- Next gates remain: latest-head PostgreSQL 15 migration replay, RLS suite, Journey 9, Python security/manifest suite, seven generated-artifact regeneration/review, then independent review and one deliberate two-parent reconciliation. No production actions or release.
