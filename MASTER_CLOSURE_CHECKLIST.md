## Master workstream register update — 2026-12-29 16:20 WAT

### Ordered active queue
1. **Vercel Preview deployment — API-ONLY PATH IMPLEMENTED, EXACT-HEAD CI QUEUED.** Preview workflow uses `POST /v13/deployments` with the existing project-scoped token, exact PR head SHA, linked GitHub source and no `target` field. A new preflight queries `GET /v7/deployments` and requires an existing Production deployment baseline before creating anything, because Vercel treats a project's first deployment as Production even if Preview is requested. The known baseline is `dpl_4xGWs2KoFsSDCkPWydZWrRsnAMSi` (target Production). After create, the script requires `target === null`, exact project ID, exact commit SHA and READY state; it fails closed otherwise. Commits: `17dbb158e0dfa1ed39355bad3aebbb0a788be142` (API deploy script), `2fa1eb73679e83d7707beff10395d0762755b453` (workflow), `1eccc55a64c2b63ced4614c0c60bc8ac6ce1ad23` (target/project/SHA checks), `adf6ef8c5d7dadf532929ad56e249cc72926caca` (first-deployment Production guard).
2. **Launch Performance — PROJECT-SCOPED PREVIEW ENV RETRIEVAL IMPLEMENTED, EXACT-HEAD CI QUEUED.** `pull-preview-env.mjs` lists Preview-only metadata, selects only `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY`, fetches their values by ID, writes a 0600 ephemeral dotenv file, never logs values, and removes the file after the build. Workflow no longer invokes Vercel CLI; strict `REQUIRE_DEPLOY_ENV=1` precedes build, marketing smoke and Lighthouse. Commits: `7773c63ddacf9ddbe51fbb30e33630e988aceded`, `37cc28947476ecfc096b36c37bf8d40e281a8817`.
3. **Preview environment isolation — HARDENED, CI PENDING.** Both metadata verification and env retrieval reject variables shared with Production; metadata listing is scoped to `target=preview` and capped at 100 entries. Commits: `9b3ef8ccac806c6035934472950071752c8cfdc0`, `fa0637413c216b9568b067decedf1534d9ccdc93`, `83de3ebfa08b38ed2cc206351939c77d72f6d42f`. Regression test also checks the Production-sharing exclusion (`e72aa3d2a8bd213c1e61fb6e650c0b2575e34feb`, `0bfa798e3424f56090c1d37232025a6357c155d9), `cf254984799538930c33f4dac022a52c0b3eeb22)).
4. **Vercel Hobby deployment quota — BLOCKED FOR 24 HOURS.** A direct Preview deployment attempt returned HTTP 402 `api-deployments-free-per-day`, retry-after 86400 seconds. No paid upgrade, plan change, Production target, or workaround was attempted. Wait for quota reset. This quota response is not evidence that GitHub's token is valid or invalid.
5. **Exact-head CI — QUEUED / NOT YET VERIFIED.** Latest code head `adf6ef8c5d7dadf532929ad56e249cc72926caca`; PR #1191 remains Draft. Exact-head Preview run `52543791620`, Performance `52543792270`, CI `52543791676`, Launch Security `52543792231`, Chain Verification `52543791652` and remaining gates are queued/pending. Earlier runs were cancelled during rapid branch updates; cancellation is not a test result. No PASS is inferred.
6. **Separate `fabric-live` project — HISTORICAL FAILURE ROOT CAUSE FOUND; NO LIVE ACTION REQUIRED.** Failed deployment `dpl_5sToncNqK6dDyj4rnKDAWpTBJtbF` came from stale branch commit `4a78158e5242c34f4a18b34e7c05b5e94bea3ba8`. Logs show the configured ignore step called missing `scripts/vercel-ignore-command.mjs`; that old commit's `vercel.json` also contained a headers block rejected by the Avenize security gate. Current `main` contains the ignore script, `ignoreCommand`, disabled Vercel Git deployment and no headers block. `fabric-live` reports `live:false`, SSO protection, and no Avenize custom domains. This is a stale branch/configuration artifact, not a current production outage. Preserve the branch; no deployment or project setting changed.
7. **Production hosting source-of-truth — RECONCILIATION REQUIRED BEFORE ANY RELEASE.** Vercel project `fabric` has production deployment `dpl_4xGWs2KoFsSDCkPWydZWrRsnAMSi` (target `production`, commit `2fd226ffe05d0c6a578eda8a07c74a8982887d16`) with aliases `avenize.com` and `app.avenize.com`. Current repository `main` `vercel.json` disables Git deployments and documents Cloudflare as the production host. This mismatch must be explicitly reconciled with the owner's intended serving path before a release; do not alter aliases, DNS, production deployments or project settings here.
8. **Fresh DB chain + public booking lockdown — FIXED IN SOURCE, VERIFICATION PENDING.** The `46_public_booking_surface_lockdown.sql` CI step previously omitted `PGPASSWORD`; the missing step-scoped password was added in `cb438710d9cfa1bd2ee035ab9feafefd16de7b65`. Rerun must prove suite 46 itself passes; no weakening of anonymous privilege assertions.
9. **Webhook SSRF gate — AUDIT ALIGNMENT FIXED IN SOURCE, VERIFICATION PENDING.** The dispatch function delegates HTTPS/special-address/DNS checks to `supabase/functions/_shared/outbound-webhook-url.ts`; the static audit now inspects the helper and caller together (commit `3576b07e921225da993330d571cf6e2f47611b1a`). All 12 source predicates passed; CI/live DNS certification remains outstanding.
10. **Dependency, security and governance gates — PARTIAL / OPEN.** Do not suppress Semgrep/adversarial findings, historical secret scans, generated governance drift, cross-module `NOT_AUTHORIZED`, or the Cloudflare Managed Challenge 403 production probe. Preserve BLOCKED where evidence is unavailable.
11. **Production/live proof — BLOCKED / NOT AUTHORIZED.** Payment lifecycle, production-serving headers, DNS, customer-data and live migration proof remain unverified. No production data, payments, secrets, DNS or production release changed.

### Evidence boundary
- PR #1191 current code head is `adf6ef8c5d7dadf532929ad56e249cc72926caca`; this register update is documentation-only. PR remains **Draft / NO-GO**.
- Vercel CLI user-level identity lookup is removed from both Preview and Performance workflows. Keep the narrowest project-scoped token with access to `fabric`; do not require Full Account scope unless a future API permission error proves it necessary. Vercel documents that project-scoped tokens are restricted to project resources and that Preview is separate from Production.
- Vercel documents that the first deployment of a project is Production even if Preview is requested; the new preflight requires the known existing Production baseline before any API deployment is attempted. The actual deployment remains blocked by the Hobby daily API quota until it resets.
- The current `fabric-live` failure is traced to a stale feature branch; current main already contains the fail-closed legacy Vercel configuration. The separate `fabric` project's existing production aliases and the repository's Cloudflare production declaration remain an owner-level source-of-truth issue.
- No production database, customer data, payment, secret value, DNS, hosting traffic or production deployment was changed.

---



### Ordered active queue
1. **Vercel Preview deployment — API-ONLY PATH IMPLEMENTED, EXECUTION PENDING.** Preview workflow now uses `POST /v13/deployments` with the existing project-scoped token and exact checked-out PR head SHA; it omits the target field (Vercel default Preview), then polls metadata and requires `target === null`, exact project ID, exact commit SHA and READY state. It fails closed for any other target, mismatch, ERROR, CANCELED or BLOCKED. Relevant commits: `17dbb158e0dfa1ed39355bad3aebbb0a788be142` (script), `6b0c6f80313eb19fedef5f80677f50c5729ff8c4` (explicit PR SHA), `2fa1eb73679e83d7707beff10395d0762755b453` (workflow wiring), `1eccc55a64c2b63ced4614c0c60bc8ac6ce1ad23` (strict target/project/SHA checks), `c738ad031bd56ffe5e5cd868610e9520c3529865` (tests), `3cf51525d4ca17d081bf3401cd1feb256e0dbde1` (remove obsolete CLI identity preflight).
2. **Launch Performance — PROJECT-SCOPED PREVIEW ENV RETRIEVAL IMPLEMENTED, EXECUTION PENDING.** `pull-preview-env.mjs` lists Preview-only metadata, selects only `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY`, fetches their values by ID, writes a 0600 ephemeral dotenv file, never logs values, and removes the file after the build. The workflow now uses this API path rather than Vercel CLI; strict `REQUIRE_DEPLOY_ENV=1` precedes build, marketing smoke and Lighthouse. Commits: `7773c63ddacf9ddbe51fbb30e33630e988aceded`, `37cc28947476ecfc096b36c37bf8d40e281a8817`.
3. **Preview environment isolation — HARDENED.** Both metadata verification and env retrieval now reject any variable shared with Production; API listing is scoped to `target=preview` and capped at 100 entries. Commits `9b3ef8ccac806c6035934472950071752c8cfdc0`, `fa0637413c216b9568b067decedf1534d9ccdc93`, `83de3ebfa08b38ed2cc206351939c77d72f6d42f`; tests include a production-sharing regression check (`e72aa3d2a8bd213c1e61fb6e650c0b2575e34feb`, `0bfa798e3424f56090c1d37232025a6357c155d9)).
4. **Vercel Hobby deployment quota — BLOCKED FOR 24 HOURS.** A direct Preview deployment attempt returned HTTP 402 `api-deployments-free-per-day`, retry-after 86400 seconds. No paid upgrade, plan change, Production target, or workaround was attempted. Wait for quota reset. This quota response is not evidence that GitHub's token is valid or invalid.
5. **Exact-head CI — QUEUED / NOT YET VERIFIED.** Latest PR head `83de3ebfa08b38ed2cc206351939c77d72f6d42f` is still Draft. Exact-head Preview, Performance, CI, Launch Security, Chain Verification and other gates have been created but are queued/pending. Earlier runs were cancelled during rapid branch updates; cancellation is not a test result. Do not report PASS until the latest exact-head runs finish.
6. **Separate `fabric-live` project — HISTORICAL FAILURE ROOT CAUSE FOUND; NO LIVE ACTION REQUIRED.** Failed deployment `dpl_5sToncNqK6dDyj4rnKDAWpTBJtbF` was from stale branch commit `4a78158e5242c34f4a18b34e7c05b5e94bea3ba8`. Logs show the configured ignore step tried to execute missing `scripts/vercel-ignore-command.mjs`; the same old commit's `vercel.json` contained a headers block rejected by Avenize's security gate. Current `main` contains the ignore script, `ignoreCommand`, disabled Vercel Git deployment and no headers block. `fabric-live` reports `live:false`, SSO protection, and no Avenize custom domains. This is a stale branch/configuration artifact, not a current production outage. Preserve the branch; no deployment or project setting changed.
7. **Production hosting source-of-truth — RECONCILIATION REQUIRED BEFORE ANY RELEASE.** Vercel project `fabric` still has production deployment `dpl_4xGWs2KoFsSDCkPWydZWrRsnAMSi` (target `production`, commit `2fd226ffe05d0c6a578eda8a07c74a8982887d16`) with aliases `avenize.com` and `app.avenize.com`. Current repository `main` `vercel.json` instead disables Git deployments and documents Cloudflare as the production host. This mismatch must be explicitly reconciled with the owner's intended serving path before a release; do not alter aliases, DNS, production deployments or project settings here.
8. **Fresh DB chain + public booking lockdown — FIXED IN SOURCE, VERIFICATION PENDING.** The `46_public_booking_surface_lockdown.sql` CI step previously omitted `PGPASSWORD`; the missing step-scoped password was added in `cb438710d9cfa1bd2ee035ab9feafefd16de7b65`. Rerun must prove suite 46 itself passes; no weakening of anonymous privilege assertions.
9. **Webhook SSRF gate — AUDIT ALIGNMENT FIXED IN SOURCE, VERIFICATION PENDING.** The dispatch function delegates HTTPS/special-address/DNS checks to `supabase/functions/_shared/outbound-webhook-url.ts`; the static audit now inspects the helper and caller together (commit `3576b07e921225da993330d571cf6e2f47611b1a`). All 12 source predicates passed; CI/live DNS certification remains outstanding.
10. **Dependency, security and governance gates — PARTIAL / OPEN.** Do not suppress Semgrep/adversarial findings, historical secret scans, generated governance drift, cross-module `NOT_AUTHORIZED`, or the Cloudflare Managed Challenge 403 production probe. Preserve BLOCKED where evidence is unavailable.
11. **Production/live proof — BLOCKED / NOT AUTHORIZED.** Payment lifecycle, production-serving headers, DNS, customer-data and live migration proof remain unverified. No production data, payments, secrets, DNS or production release changed.

### Evidence boundary
- The current source head is `83de3ebfa08b38ed2cc206351939c77d72f6d42f`; the register update is documentation-only. PR #1191 remains **Draft / NO-GO**.
- Vercel CLI's user-level identity lookup is no longer used by either Preview or Performance workflow. Keep the narrowest project-scoped token that has access to `fabric`; do not require a Full Account token unless a future API permission error demonstrates that it is necessary.
- No Preview deployment has been certified: the provider quota blocked creation. The new direct API path must still be exercised after quota reset and exact-head CI must pass.
- The current `fabric-live` failure is traced to a stale feature branch; current main already contains the fail-closed legacy Vercel configuration. The separate `fabric` project's existing production aliases and the repository's Cloudflare production declaration remain an owner-level source-of-truth issue.
- No production database, customer data, payment, secret value, DNS, hosting traffic or production deployment was changed.

---



### Ordered active queue
1. **Vercel Preview deployment path — CLI IDENTITY DEPENDENCY REMOVED, API EXECUTION PENDING.** The Vercel CLI's `User not found (404)` occurred after project metadata access succeeded. Rather than requiring a broader Full Account token, Preview deployment now uses `POST /v13/deployments` with the existing project-scoped token, exact PR head SHA, linked GitHub source, and no `target` field (Vercel defaults to Preview). The script polls deployment metadata and fails closed on Production/Staging targets, SHA mismatch, ERROR, CANCELED or BLOCKED. Workflow wiring is commit `2fa1eb73679e83d7707beff10395d0762755b453`; deploy script `17dbb158e0dfa1ed39355bad3aebbb0a788be142`, SHA pin correction `6b0c6f80313eb19fedef5f80677f50c5729ff8c4`, deployment-contract tests `c738ad031bd56ffe5e5cd868610e9520c3529865`. Obsolete CLI identity preflight was removed in `3cf51525d4ca17d081bf3401cd1feb256e0dbde1`. **Still unverified:** GitHub's configured `VERCEL_TOKEN` has not yet executed this API create path.
2. **Launch Performance — PROJECT-SCOPED PREVIEW ENV RETRIEVAL IMPLEMENTED, VERIFICATION PENDING.** `pull-preview-env.mjs` (`7773c63ddacf9ddbe51fbb30e33630e988aceded)) lists only Preview variable metadata, retrieves only the two required values by ID, writes a 0600 ephemeral dotenv file, never logs values, and uses the exact project/team IDs. Performance workflow `37cc28947476ecfc096b36c37bf8d40e281a8817` no longer invokes the Vercel CLI; it validates both variables with `REQUIRE_DEPLOY_ENV=1`, builds locally, and removes the file. Tests updated in `c80078d6cad2609f147cc3251b04d5bcd5b4b754`. This path still requires a project token allowed to read/decrypt those Preview values.
3. **Vercel Hobby deployment quota — BLOCKED FOR 24 HOURS.** Direct Preview deployment attempt returned HTTP 402 `api-deployments-free-per-day` with retry-after 86400 seconds. No paid upgrade, plan change, Production target, or workaround was attempted. Wait for quota reset before the next actual deployment attempt. The 402 is a provider quota response, not proof that GitHub's token is valid or invalid.
4. **Exact-head CI — PENDING.** Several successive branch updates caused runs to be cancelled. Re-run the full affected workflow set against the latest PR head after the latest push settles; cancellation is not a test result. Do not claim PASS based on queued/cancelled jobs.
5. **Fresh DB chain + public booking lockdown — FIXED IN SOURCE, VERIFICATION PENDING.** The `46_public_booking_surface_lockdown.sql` CI step previously omitted `PGPASSWORD`; the missing step-scoped password was added in `cb438710d9cfa1bd2ee035ab9feafefd16de7b65`. Rerun must prove suite 46 itself passes; no weakening of anonymous privilege assertions.
6. **Webhook SSRF gate — AUDIT ALIGNMENT FIXED IN SOURCE, VERIFICATION PENDING.** The dispatch function delegates HTTPS/special-address/DNS checks to `supabase/functions/_shared/outbound-webhook-url.ts`; the static audit now inspects the helper and caller together (commit `3576b07e921225da993330d571cf6e2f47611b1a`). All 12 source predicates passed; CI/live DNS certification remains outstanding.
7. **Dependency, security and governance gates — PARTIAL / OPEN.** Do not suppress Semgrep/adversarial findings, historical secret scans, generated governance drift, cross-module `NOT_AUTHORIZED`, or the Cloudflare Managed Challenge 403 production probe. Preserve BLOCKED where evidence is unavailable.
8. **Production/live proof — BLOCKED / NOT AUTHORIZED.** Payment lifecycle, production-serving headers, DNS, customer-data and live migration proof remain unverified. No production data, payments, secrets, DNS or production release changed.

### Evidence boundary
- PR #1191 remains **Draft / NO-GO**.
- The Vercel CLI identity dependency is now removed from both Preview deployment and Launch Performance workflows. **Do not instruct the user to create a Full Account token** unless a new API-level permission error proves project scope insufficient; least-privilege project scope is preferred.
- Preview deployment is not certified until a Vercel deployment record for the exact PR head is READY and its target/SHA are verified. The last direct deployment attempt was rejected by the Hobby free API deployment quota before deployment creation.
- Performance build is not certified until the API-only Preview environment retrieval, strict environment preflight, build, marketing smoke and Lighthouse jobs pass on the same exact PR head.
- The PR test contract now asserts API-only Preview deployment and project-scoped Preview env retrieval; CI must execute it.
- No production database, customer data, payment, secret value, DNS, hosting traffic or production deployment was changed.

---



### Ordered active queue
1. **Vercel token scope diagnosis — IMPLEMENTED, USER TOKEN ROTATION + CI PENDING.** Vercel's official token documentation confirms project-scoped tokens cannot access user-level resources. The previous workflow proved the token could read `/v9/projects/{id}` and Preview environment metadata, while Vercel CLI failed to resolve the user (404). Added `scripts/vercel/verify-token-identity.mjs` and a fail-fast `GET /v2/user` check before CLI deployment (commit `1a8e870f7733441c223130cb90fee2cf80038dc7`; workflow wiring `ffe6aafe22804345e3e8a0a9b643cfa4369dce85`). It never logs user identity or token data. The GitHub `VERCEL_TOKEN` must be a personal access token with **Full Account** or **Apped team** scope, not project scope. User must replace the secret; no token value is accessible to or changed by this workflow.
2. **Launch Performance — SOURCE ALIGNED TO EXISTING PREVIEW CONFIG, VERIFICATION PENDING.** Commit `c1a831fea310443eb19eb24c5aa630f41c2d9b7e` removes the unverified extra GitHub secrets and restores use of the existing Vercel `preview` environment. The performance job runs the same `/v2/user` identity preflight, pulls only Vercel Preview values into an ephemeral runner file, validates and builds locally, then removes the file on exit. No production environment is pulled.
3. **Vercel Preview deployment — OPEN.** Preview remains blocked until the correctly scoped token is rotated and exact-head CI runs. Manual `workflow_dispatch` support was added (`15f695b`) for a Preview-only retry. Verify the resulting deployment metadata/URL for the exact PR SHA. An earlier deployment attempt returned HTTP 402 after the Hobby free API deployment quota was exhausted for 24 hours; this is separate from the current user-identity 404. If 402 recurs, do not upgrade or use a paid fallback; wait for quota reset.
4. **Fresh DB chain + public booking lockdown — FIXED IN SOURCE, VERIFICATION PENDING.** The `46_public_booking_surface_lockdown.sql` CI step previously omitted `PGPASSWORD`; the missing step-scoped password was added in `cb438710d9cfa1bd2ee035ab9feafefd16de7b65`. Rerun must prove suite 46 itself passes; no weakening of anonymous privilege assertions.
5. **Webhook SSRF gate — AUDIT ALIGNMENT FIXED IN SOURCE, VERIFICATION PENDING.** The dispatch function delegates HTTPS/special-address/DNS checks to `supabase/functions/_shared/outbound-webhook-url.ts`; the static audit now inspects the helper and caller together (commit `3576b07e921225da993330d571cf6e2f47611b1a`). All 12 source predicates passed; CI/live DNS certification remains outstanding.
6. **Dependency, security and governance gates — PARTIAL / OPEN.** Verify current exact-head results. Do not suppress Semgrep/adversarial findings, historical secret scans, generated governance drift, cross-module `NOT_AUTHORIZED`, or the Cloudflare Managed Challenge 403 production probe. Preserve BLOCKED where evidence is unavailable.
7. **Production/live proof — BLOCKED / NOT AUTHORIZED.** Payment lifecycle, production-serving headers, DNS, customer-data and live migration proof remain unverified. No production data, payments, secrets, DNS or production release changed.

### Evidence boundary
- PR #1191 remains **draft / NO-GO**. Implemented source changes are not considered verified, integrated, certified or released until exact-head CI, independent validation and Preview proof complete.
- The last completed Preview/Performance runs showed Vercel CLI user identity 404 after project API and Preview environment metadata checks passed. The new `/v2/user` preflight distinguishes a project-scoped token from a usable account/team-scoped personal token before the CLI step.
- Launch Performance uses the existing Vercel Preview environment via ephemeral `vercel env pull`; no new GitHub staging secrets are required. The runner deletes the env file on exit and does not upload it as an artifact.
- The manual Preview dispatch path is implemented; no deployment is claimed until an exact-SHA deployment record and URL are independently confirmed.
- Selected cancelled jobs from the `c1a831f` run were re-queued after the last branch push: Preview, Launch Performance, CI Type Check, Launch Security and Operationalization were queued at the latest poll. Other cancelled jobs remain to be retried after these active runs settle; cancellation was due to successive branch updates, not a test result. No PASS is inferred.
- No production database, customer data, payment, secret value, DNS, hosting traffic or production deployment was changed.

---



### Ordered active queue
1. **Vercel GitHub Actions identity — BLOCKED ON USER SECRET ROTATION.** PR #1191 head before this register update: `a73090b9090137ef60d8d95da9a18befd3984da3`. Preview workflow run `52539313101` and Launch Performance run `52539313092` both passed project-settings API access and isolated Preview environment metadata checks, then failed at Vercel CLI identity resolution with `User not found (404)`. The connected Vercel MCP account is separate from GitHub Actions `VERCEL_TOKEN`. Replace that GitHub Actions secret with a newly issued personal token from an active Vercel user who is a member of Apped and can access project `fabric`. Do not paste the token into chat. No token was read or changed here.
2. **Launch Performance independence — IMPLEMENTED, VERIFICATION PENDING.** Commit `37d726d80251002bb6bb7d475880a5cf09d7c33d` removes the unnecessary Vercel CLI/API dependency from the non-deployed performance build. It now uses only `PREVIEW_SUPABASE_URL` and `PREVIEW_SUPABASE_ANON_KEY` from the protected GitHub `preview` environment, maps them to the Vite variables, and runs the build, marketing smoke and Lighthouse locally. Confirm both secrets exist in that GitHub environment; values must remain private. Exact-head rerun evidence is pending.
3. **Vercel Preview deployment — OPEN.** The Preview workflow still requires a valid CLI user token. Once rotated, rerun Preview and verify the deployment metadata/URL for the exact PR SHA. An earlier attempt returned HTTP 402 after the Hobby free API deployment quota was exhausted for 24 hours; this was a separate earlier response, not the cause of the latest 404. If 402 recurs, do not upgrade or use paid fallback; wait for quota reset and retry.
4. **Fresh DB chain + public booking lockdown — FIXED IN SOURCE, VERIFICATION PENDING.** The `46_public_booking_surface_lockdown.sql` CI step previously omitted `PGPASSWORD`; the missing step-scoped password was added in `cb438710d9cfa1bd2ee035ab9feafefd16de7b65`. Rerun must prove suite 46 itself passes; no weakening of anonymous privilege assertions.
5. **Webhook SSRF gate — AUDIT ALIGNMENT FIXED IN SOURCE, VERIFICATION PENDING.** The dispatch function delegates HTTPS/special-address/DNS checks to `supabase/functions/_shared/outbound-webhook-url.ts`; the static audit now inspects the helper and caller together (commit `3576b07e921225da993330d571cf6e2f47611b1a`). All 12 source predicates passed; CI/live DNS certification remains outstanding.
6. **Dependency, security and governance gates — PARTIAL / OPEN.** Verify current exact-head results. Do not suppress Semgrep/adversarial findings, historical secret scans, generated governance drift, cross-module `NOT_AUTHORIZED`, or the Cloudflare Managed Challenge 403 production probe. Preserve BLOCKED where evidence is unavailable.
7. **Production/live proof — BLOCKED / NOT AUTHORIZED.** Payment lifecycle, production-serving headers, DNS, customer-data and live migration proof remain unverified. No production data, payments, secrets, DNS or production release changed.

### Evidence boundary
- PR #1191 remains **draft / NO-GO**. Implemented source changes are not considered verified, integrated, certified or released until exact-head CI, independent validation and Preview proof complete.
- The latest Preview/Performance run logs identify a Vercel CLI user identity 404 after API project/environment metadata checks passed. The earlier HTTP 402 quota response is retained as a separate prior constraint.
- Commit `37d726d` was fetched back and inspected after write. It changes only the non-deployed Launch Performance workflow; it does not deploy, alter Vercel settings, or touch production.
- No production database, customer data, payment, secret value, DNS, hosting traffic or production deployment was changed.

---



### Ordered active queue
1. **Exact-head CI reconciliation — IN PROGRESS.** Current branch `feat/avenize-ai-operations-dashboard`, head `3576b07e921225da993330d571cf6e2f47611b1a`, PR #1191 draft / NO-GO. Brand Constitution and Dependency Review passed on the immediately preceding head `ae8f480892b7da988a84a56bdcfecee433f28c00`; UX mobile passed; schema-drift core check and Agent Harness passed. New exact-head workflow set is queued/pending and must be rechecked before certification.
2. **Fresh DB chain + public booking lockdown — FIXED IN SOURCE, VERIFICATION PENDING.** The `46_public_booking_surface_lockdown.sql` CI step omitted `PGPASSWORD`, so psql could not authenticate even though the preceding suite 45 passed. Added the missing step-scoped `PGPASSWORD: postgres` in `.github/workflows/avenize-chain-verification.yml` (commit `cb438710d9cfa1bd2ee035ab9feafefd16de7b65`). Rerun must prove suite 46 itself passes; no weakening of its anonymous privilege assertions.
3. **Webhook SSRF gate — AUDIT ALIGNMENT FIXED IN SOURCE, VERIFICATION PENDING.** The dispatch function correctly delegates HTTPS/special-address/DNS checks to `supabase/functions/_shared/outbound-webhook-url.ts`, but the static audit only searched the caller file and falsely failed. Updated `scripts/security/audit-webhook-egress.mjs` to inspect the shared guard and caller together (commit `3576b07e921225da993330d571cf6e2f47611b1a`). All 12 audit predicates were exercised against the fetched exact source contents and returned true; the GitHub CI rerun is still pending. This is a test-alignment correction, not a claim of live DNS/egress certification.
4. **Vercel Preview — OPEN.** Previous-head preview run failed during Vercel project linking; the newer `ae8f...` run was cancelled by a newer push during unit tests before credentials/linking. Latest-head preview workflow is pending. Keep Preview-only; do not switch to paid Vercel or production deploy. Earlier Vercel free API quota HTTP 402 remains an external constraint unless a later run proves otherwise.
5. **Dependency and security gates — PARTIAL / OPEN.** Current lockfile contains DOMPurify `3.5.2` and React Router `7.18.8`; exact-head ASAL-5 on `ae8f...` cleared dependency-audit stage and failed only at production security probe because Cloudflare Managed Challenge returned HTTP 403 on all three public URLs. This is BLOCKED external evidence, not PASS. Launch Security still reports unresolved controls; Semgrep and adversarial battery findings require individual review, not suppression.
6. **Cross-module authorization journey — OPEN.** Previous-head `16_cross_module_journeys.sql` fails at internal no-JWT `link_entities` with `NOT_AUTHORIZED`. Preserve the two-sided invariant: internal no-JWT service path allowed, non-member browser path denied. Inspect canonical function and trusted internal caller design; do not broadly bypass tenant authorization.
7. **Governance/contract artifacts — OPEN.** Prior-head governance registry generation and production contract generated artifacts were stale; regenerate only from canonical source and commit derived artifacts after reviewing diff. Do not hand-edit generated output.
8. **Production/live proof — BLOCKED / NOT AUTHORIZED.** Payment lifecycle, production-serving headers, DNS, customer-data and live migration proof remain unverified. No production data, payments, secrets, DNS or production release changed.

### Evidence boundary
- PR #1191 remains draft / NO-GO. Implemented source changes are not considered verified, integrated, certified or released until exact-head CI, independent validation and Preview proof complete.
- `tests/database/45_ai_agent_control_plane.sql` passed in the fresh migration workflow on `ae8f...`; pause/resume owner authorization, audit events, staff denial, cross-tenant read protection and Sarah claim pause/resume were observed. The new suite 46 then failed before execution because its workflow step lacked the database password; fixed as above.
- `scripts/security/audit-webhook-egress.mjs` now checks the helper that actually implements SSRF protection; exact source predicates were evaluated and all passed locally in the connector execution context, but CI rerun is pending.
- Do not interpret Cloudflare 403 Managed Challenge as a production security pass; retain external blocker until an authorized inspection route or verified Preview is available.

---

# Avenize Master Build / Closure Checklist

## Active workstream update — 2026-12-29

### AI Operations dashboard — IN PROGRESS (source implementation; runtime guard wired; certification outstanding)

- Feature branch: `feat/avenize-ai-operations-dashboard`.
- New authenticated route: `/app/ai-operations`, gated by the existing intelligence module.
- Existing Avenize sources reused: `ai_agents`, `automation_runs` → `automations`, `sarah_action_runs`, `sarah_action_approvals`, `approval_requests`, and `ai_agent_logs`.
- AI approval decisions use the existing `approve_sarah_action` and `reject_sarah_action` server RPCs; the dashboard does not bypass the established requester/approver, risk-role or expiry controls.
- Telemetry query failures are kept distinct from zero; no fabricated time-saved or connected-app metrics are displayed.
- **Open P0:** exact-head typecheck/build, tenant-scope and role/risk/expiry tests, keyboard/mobile QA, independent review and Preview verification.
- **Pause/resume source implementation:** `set_ai_agents_active` is owner/admin-only and tenant-scoped; `ai_agent_control_state` persists the business pause state; `ai_agent_control_events` records business-level and per-agent transitions; `claim_sarah_action` rejects new execution claims while paused. In-flight Sarah actions may finish; non-AI workflow automations are intentionally unaffected. The dashboard reads the authoritative pause state and audit history.
- **Open P0 verification:** execute `tests/database/45_ai_agent_control_plane.sql` through `scripts/verify-local-ci.sh --with-db`, then run exact-head typecheck, lint, unit tests, production build, UX/accessibility QA, independent review and Preview validation.
- **CI evidence:** GitHub CI and schema-drift workflows were created for the code commit but remained queued; several parallel checks were cancelled before producing test steps. No passing CI evidence is claimed. Cloudflare PR preview jobs were skipped and no preview was deployed.
- **Latest CI findings:** previous-head Chain Verification successfully applied the full migration chain and passed RLS attack tests, but the separate cross-module journey suite failed at `16_cross_module_journeys.sql:424` with `NOT_AUTHORIZED`. AI control-plane suite 45 is wired in `scripts/verify-local-ci.sh --with-db` but still needs execution.
- **Corrections committed:** CodeQL unused variable removed (`2be5c5a`); missing Vite Preview script added (`99c3366`); suite 45 invocation comment corrected (`211c1fd`). Latest-head GitHub Actions reruns are pending.
- **Repository-wide blockers are not feature passes:** stale Brand Constitution still expects retired brand wording/Cloudflare-only hosting; Operationalization generated 11 unrelated artifacts and stopped safely; dependency/license/static-security gates remain open. Production dependency audit identified high-severity DOMPurify and React Router advisories. Do not suppress checks or force-upgrade blindly.
- **Not verified / not certified / not released.** No production database, customer data, payment, secret, DNS or production deployment changes made.
- Implementation map and acceptance gates: `docs/AI_OPERATIONS_DASHBOARD_IMPLEMENTATION.md`.

## Current closure state — 2026-10-13 (supersedes the historical 2026-10-03 snapshot)

- Repository PR queue: **13 open PRs** (#458, #459, #460, #461, #466, #467, #468, #469, #470, #471, #472, #473, #474). These are not merged verification; new implementation PRs remain unverified pending execution evidence (#468 is open but not marked draft).
- Production web release path: **Cloudflare Workers**; Vercel is not authoritative.
- Live Supabase migration inventory: latest applied version `20261009215750`. The newer October 11–13 security/finance migrations proposed by open PRs are not yet applied in production.
- Current CI evidence: **BLOCKED_EXTERNAL**. Sampled GitHub Actions jobs failed before any steps ran (`steps=[]`, `logs_url=null`); do not interpret those as source-test results.
- Local verification: **NOT RUN** for the new PRs. This environment could not clone the repository because DNS resolution for `github.com` failed, so typecheck/unit/build/database/browser execution is not claimed.
- Newly confirmed source defects are isolated in PRs #469 (checkout return across login/OAuth/MFA/onboarding), #470 (attendance query/error-state behavior), #471 (SSO provider lookup's missing aggregate return), #472 (unknown plan URL/invalid price reaching checkout), and #474 (stale Vercel assumptions in discovery + infrastructure CI).
- Live production functions still need the pending migration fixes: anonymous `get_signature_request_by_token` and `record_signature` execute grants, signature expiry/state guards, currency no-rate fail-closed behavior, and SSO provider lookup return.
- No production migrations, secrets, or customer data were written in this closeout pass. Payment testing remains deliberately last; iOS/Android remain deferred.
- **Ads readiness: NO-GO** until current main is verified, required migrations are applied through the authorized release path, Cloudflare deployment and authenticated browser journeys pass, and controlled payment/attribution proof is completed.

**Evidence detail:** see [Pre-Ads Closeout Execution Board](docs/intelligence/PRE_ADS_CLOSEOUT_EXECUTION.md) and [closeout issue #462](https://github.com/akinsify00511-cpu/fabric/issues/462).

The single source of truth for what is actually done, partial, or blocked — for every major capability, across three outcome levels.

**Outcome levels:**
- **End-user** — what a person using Avenize experiences (does the feature work for them, is it honest, is the UI right)
- **Business-owner** — what the business owner/admin controls + sees (gating, analytics, configuration, permissions)
- **Builder** — what the platform operator needs (deployment, cross-business intelligence, infra, the production bar)

**Historical closure state — 2026-10-03 (superseded by the current 2026-10-13 snapshot above; retained as history)**

- Repository PR queue: **0 open**; obsolete localization closeout branches/PRs have been closed rather than left in the queue.
- Repository issue queue: **0 open**.
- Production web release path: **Cloudflare Workers**; Vercel is not the authoritative production serving dependency.
- Live Supabase: **ACTIVE_HEALTHY**; **latest live-recorded migration is `20260929075350_full_data_export_closeout`**; pg_cron and pg_net are installed and active.
- Live Edge Functions: **active**; payment, email, meeting, webhook, Paystack and Paddle functions are present. A new `dispatch-webhook-deliveries` function is active and version 2 is deployed.
- Webhook delivery closeout: **IMPLEMENTED + LIVE-VERIFIED**. `trigger_webhook()` queues delivery records; `avenize-webhook-delivery-dispatch` runs every minute; the dispatcher uses a Vault-backed secret, retries pending deliveries, records delivery/log status, and a controlled production probe verified **queued delivery → worker claim → HTTP 200 → success delivery state → delivery log**; the probe rows were removed after verification.
- Payment closeout functions exist in live Postgres, but `payment_closeout_report(90)` is admin-gated and remains **UNVERIFIED** from the current non-admin verification context; no customer payment/revenue certification is inferred from that limitation.
- Localization runtime: **10 exposed locales** are represented in the supported locale type; all 10 contain the same translation-key set in `LocaleContext`. Repository UI formatting has been routed through the centralized locale formatter across the identified surfaces.
- Production web certification: **NOT VERIFIED**. Cloudflare live HTTP/authenticated E2E/payment verification remains external evidence; the repository now has a manual `production-evidence.yml` workflow to execute these gates without weakening the fail-closed policy.
- GitHub Actions: **NOT CERTIFIABLE** from the repository. The latest queried closure commit returned **0 workflow runs**, so no CI execution is being inferred from source changes. Manual production-evidence and signed-release workflows are present for execution when runners are available.
- Native release: signed Android/iOS workflow is implemented and merged, but **real signed artifacts and real-device verification are UNVERIFIED** because no successful release workflow execution has been evidenced.
- Ads readiness therefore remains **PARTIAL** until live Cloudflare access, authenticated E2E, controlled payment/revenue attribution, and native release/device evidence are closed.
- Production evidence execution is now **IMPLEMENTED**: `production-evidence.yml` provides manual Cloudflare/auth/payment gates; Paystack proof is explicitly two-phase (checkout initialization → operator completes payment → reference-based settlement/entitlement verification). This is an execution mechanism, not production evidence by itself.
- Payment-return standardization is now **IMPLEMENTED at source level**: Paystack and Paddle hosted returns converge on `/app/subscription` with an opaque provider reference; Subscription & Billing performs server-side verification; native returns preserve the same contract; the marketing homepage is only a non-authoritative compatibility bridge; the payment-entrypoint audit now fails on return-path drift. **Runtime/CI execution evidence remains required.**

- Free security certification battery is now **IMPLEMENTED at source level**: CodeQL, Gitleaks, TruffleHog, Dependency Review, OpenSSF Scorecard, MobSFscan source scanning, Playwright production certification, Maestro Android smoke, and k6 performance certification are wired. Signed Android APK and iOS IPA builds now also receive MobSFscan artifact analysis. **Execution evidence remains required**; no workflow run is inferred from source changes alone.

- A fail-closed repository gate is now available as `npm run avenize:ads-readiness`; it verifies the source-side release contracts and explicitly reports the remaining external evidence blockers instead of allowing a false-green launch decision.
- Multi-entity consolidation is now **IMPLEMENTED** at source level: live `get_organization_consolidated_metrics(uuid, integer)` is owner/admin-authorized, currency-scoped, and consumed by the Global Structure UI; live customer-data verification remains an external production-evidence item.
- Localization is now **IMPLEMENTED** at source level: 10 live locales share the complete translation-key catalog and centralized formatting gates; broad UI translation coverage beyond the catalog is intentionally a rollout task, not a missing runtime foundation.
- Privacy/retention controls are now **IMPLEMENTED at the business-owner surface**: owner/admin users can configure organization retention/grace/export windows, enable processing, place/release legal holds, and create auditable processing-run plans. Destructive execution remains server-controlled and is not falsely represented as complete.

- Privacy retention scheduling is now **LIVE-VERIFIED**: `avenize-privacy-retention-planner` runs hourly and evaluates eligible account-deletion requests against grace periods, processing enablement, and legal holds. It only schedules/blocks requests and records an audit run; destructive deletion remains separately controlled.
- Supabase security advisor was re-run on 2026-10-03: the native **leaked password protection** warning remains because the current plan does not provide the Supabase-managed HIBP control. Avenize now has a free application-layer HIBP k-anonymity compensating control covering web signup and password-setting/reset flows, with fail-closed tests. The native Advisor warning is intentionally not marked cleared. The `paystack_plan_mappings` RLS/no-policy finding is INFO and remains intentionally unchanged because the table is configuration-only and public pricing access is mediated by dedicated functions.
> The detailed historical sections below are retained as implementation history. For current status, use this header and the dedicated production/ads runbooks rather than older session-era status rows.

**Status legend:**
- ✅ Done — implemented + verified (tsc/build/tests/CI green)
- 🟡 Partial — implemented but incomplete, unverified in production, or a known gap remains
- 🔴 Blocked — needs work that is out of scope, needs the live DB, or needs sourced external data
- ⬜ Not started — in the PRD but no implementation

> **Historical note:** the original deploy caveat below describes an earlier pre-production state. The current live project has a synchronized migration history; use the current closure state above and the production runbooks for any new changes. The frontend degrades gracefully (best-effort, non-blocking §24) until then. Items marked ✅ are verified in the codebase + CI, NOT necessarily on the live DB.

---

## Phase 1 — Stabilize production (P0)

### 1. Supabase production synchronization
| Level | Status | Outcome |
|---|---|---|
| End-user | 🔴 | New users cannot onboard until `create_business_and_owner` is deployed; app degrades to a graceful "not yet configured" message. |
| Business-owner | 🔴 | Module gate treats unknowns as not-ready (safe-closed default) until `can_access_module` is deployed — most modules hidden. |
| Builder | 🔴 | **HIGHEST-PRIORITY ACTION:** apply migrations `080`–`20260101000012` to live Supabase. Verify RPCs callable, RLS policies, `platform_admins` seeded with the operator email. |

### 2. Analytics 401 (record_analytics_event)
| Level | Status | Outcome |
|---|---|---|
| End-user | ✅ | Analytics events no longer 401 (fixed in earlier session — routed through supabase client w/ correct auth). |
| Business-owner | ✅ | Owner intelligence reads the resulting telemetry. |
| Builder | ✅ | `usage_events` table + `logUsageEvent` helper capture telemetry; CI green. |

### 3. Authentication / session persistence
| Level | Status | Outcome |
|---|---|---|
| End-user | ✅ | Refresh keeps you on your page; logout/login restores business/staff; onboarding flash fixed (Session 12). |
| Business-owner | ✅ | Already-onboarded users are never sent back through onboarding. |
| Builder | 🟡 | Browser-side sign-in persistence branch verified via typecheck/build/tests; live-session end-to-end (expired-session loops, SW cache) needs production testing. |

### 4. Onboarding completion state
| Level | Status | Outcome |
|---|---|---|
| End-user | ✅ | Onboarding completes + persists; self-intro role captured; emits `onboarding_complete` telemetry. |
| Business-owner | ✅ | Owner sees onboarding completion in Owner Intelligence. |
| Builder | ✅ | `completeSetup` session guard + `/onboarding` `RequireSession` defense verified. Onboarding conversion in Builder Dashboard. |

### 5. Service-worker / cache
| Level | Status | Outcome |
|---|---|---|
| End-user | 🟡 | `sw.js` cache-pruning fix merged (PR #10); old-bundle-on-refresh not independently verified in production. |
| Business-owner | n/a | |
| Builder | 🟡 | SW does not serve an old onboarding bundle by design; needs production SW verification. |

### 6. Malformed routes
| Level | Status | Outcome |
|---|---|---|
| End-user | ✅ | Dead links (`/app/people`, `/app/dashboard`, `/app/profile`, awards/kudos/polls) fixed as alias routes (Session 12). |
| Business-owner | ✅ | All `/app/*` links resolve. |
| Builder | ✅ | Route-vs-reference drift scan (reusable method) in AGENTS.md; no dead links. |

### 7. Stale FABRIC / old UI references
| Level | Status | Outcome |
|---|---|---|
| End-user | ✅ | Product terminology renamed to Avenize; old "FABRIC" references removed in the UI surface. |
| Business-owner | ✅ | |
| Builder | ✅ | |

---

## Phase 2 — Finish the new UI (P1)

### 8. Workspace selection (personalization controls the whole app)
| Level | Status | Outcome |
|---|---|---|
| End-user | ✅ | Selected tools appear; deselected tools disappear; selection persists after refresh + logout/login (Session: workspace personalization). |
| Business-owner | ✅ | Role permissions still override personalization; personalization can never grant unauthorized access; direct URL access remains protected (`RequireModule` + RLS). |
| Builder | ✅ | New users get sensible defaults; `user_workspace_selections` table; telemetry on select/deselect. |

### 9. Adaptive Experience Context
| Level | Status | Outcome |
|---|---|---|
| End-user | ✅ | One authoritative context (role, permissions, selected tools, complexity) drives sidebar/dashboard/search. |
| Business-owner | ✅ | Owner's selections + role flow across all screens. |
| Builder | ✅ | `useExperienceContext` is the single source (Session: adaptive experience). |

### 10. Adaptive Dashboard
| Level | Status | Outcome |
|---|---|---|
| End-user | ✅ | Dashboard connects to workspace selection; shows only relevant KPI groups; "attention" is contextual; quick actions adapt (Session: adaptive dashboard). |
| Business-owner | ✅ | Adapts to role, company size, active modules. |
| Builder | ✅ | Capability-driven sections; `RepresentationEngine` lets users choose view (Session 16). |

### 11. Progressive complexity
| Level | Status | Outcome |
|---|---|---|
| End-user | ✅ | Solo/small-business experience hides department/approval machinery; advanced features reveal as the business grows (Session: progressive complexity). |
| Business-owner | ✅ | No forced manual hiding for businesses that don't need it. |
| Builder | ✅ | Automatic complexity transitions based on team size + active modules. |

### 12. Website → onboarding → app UX continuity
| Level | Status | Outcome |
|---|---|---|
| End-user | ✅ | Same terminology, visual language, value proposition, information hierarchy across landing → onboarding → app (Session 17). |
| Business-owner | ✅ | Onboarding naturally leads into the personalized workspace. |
| Builder | ✅ | Mobile + desktop follow the same design system; no "marketing site → generic SaaS dashboard" disconnect. |

### 13. Mobile UI consistency
| Level | Status | Outcome |
|---|---|---|
| End-user | ✅ | Mobile build (Android APK + iOS simulator) green in CI; shares brand tokens with web (Session 12). |
| Business-owner | ✅ | |
| Builder | 🟡 | APK is debug-keystore-signed (not Play-Store ready); iOS is simulator-only (not installable on real iPhones). Real-device distribution needs a release keystore / Apple Developer certs. |

---

## Phase 3 — Make Avenize intelligent (P1)

### 14. Platform self-instrumentation
| Level | Status | Outcome |
|---|---|---|
| End-user | ✅ | Telemetry captures module switching-off, onboarding abandonment, setup abandonment, ignored automations, feature activation/reuse, workflow completion/abandonment. |
| Business-owner | ✅ | Owner sees adoption + reuse + quick-turnoff in Owner Intelligence. |
| Builder | ✅ | `usage_events` + 6 RPCs; wired into Onboarding/Quotes/workspace-selection. 7 tests. CI green. |

### 15. Owner-only intelligence section
| Level | Status | Outcome |
|---|---|---|
| End-user | ✅ | Ordinary users never see it (client UX gate + RPC gate + RLS — defense-in-depth). |
| Business-owner | ✅ | `/app/owner-intelligence` surfaces onboarding completion, feature adoption, quick-turnoff, ignored automations, workflow funnel. Owner/admin gated. |
| Builder | ✅ | `owner_intelligence` RPC; #21 boundary (operational/usage only, never walled content). 14 tests. Cross-tenant leak from #14 fixed. |

### 16. Sector / module analytics
| Level | Status | Outcome |
|---|---|---|
| End-user | ✅ | Owner sees how their business compares to its sector (anonymized, sample-size labels). |
| Business-owner | ✅ | `sector_benchmark` RPC — anonymized sector aggregate vs own metrics. |
| Builder | 🔴 | **External** market variance (emerging sector behavior, product-market gaps, new-feature opportunities, positioning) blocked on sourced external data — NOT fabricated (§22). First-party sector benchmark is done. |

### 17. Market reality-gap analytics
| Level | Status | Outcome |
|---|---|---|
| End-user | ✅ | Reality Gap page surfaces said-vs-used (`said_vs_used`). |
| Business-owner | ✅ | "What you said you need vs what you actually use." |
| Builder | 🔴 | External market comparison (Avenize vs. competitors) needs sourced external data — blocked (§22). |

### 18. Behavior-driven recommendations
| Level | Status | Outcome |
|---|---|---|
| End-user | ✅ | USAGE-001 (selected-but-unused), USAGE-002 (workflow abandonment), SECTOR-001 (sector-popular-not-enabled) surface as actionable recommendations in the Cockpit. |
| Business-owner | ✅ | Recommendations are specific (name the module/workflow), small-data-guarded, with accept/reject/act. |
| Builder | ✅ | `run_behavior_recommendation_rules` + cron wiring. 8 tests. |

### 19. Builder / board dashboard (#34)
| Level | Status | Outcome |
|---|---|---|
| End-user | n/a | Not a customer surface. |
| Business-owner | n/a | A business owner is NOT a platform admin and gets "unauthorized." |
| Builder | ✅ | `/builder` — platform-wide onboarding conversion, module adoption, sector×module heatmap. `platform_admins` allowlist gate. Aggregate-only (#21). 11 tests. |

### 20. Cross-module intelligence (deterministic)
| Level | Status | Outcome |
|---|---|---|
| End-user | ✅ | Recommendation engine (8 financial/operational rules + 3 behavior rules) runs hourly; surfaces in Cockpit + MPR. Outcome loop (accept→act→outcome→effectiveness). Automation execution engine is real (007: deal/invoice/task/staff triggers fire live). |
| Business-owner | ✅ | Governed metrics, Business Health score, OKR progress, risk register, monthly review — all deterministic SQL over real data. `automation_health` RPC surfaces success/failure rates + recent runs on Owner Intelligence. Scheduled automations now fire hourly. |
| Builder | 🟡 | `module_status.automations` reason corrected (was stale — the engine was always real). Scheduled-automation executor + pg_cron added. NL querying + proactive surfacing remain Phase-3 generative (deferred per §33). |

### Intelligence foundation (§28, tenant isolation, walled content)
| Level | Status | Outcome |
|---|---|---|
| End-user | ✅ | Tenant-isolated intelligence store (RLS, business-scoped). |
| Business-owner | ✅ | Owner analytics cannot expose customer content; sensitive/walled groups excluded from general intelligence by construction. |
| Builder | ✅ | Separate intelligence permissions; no proactive AI surfacing from privileged data; #21 boundary enforced + tested. |

---

## Phase 4 — Product depth (P2)

### Security / compliance
| Capability | Status | Notes |
|---|---|---|
| 2FA (TOTP) | ✅ | Enforced at login (Session 10 MFA gate); backup codes hashed. |
| Biometric auth | ⬜ | Not started. |
| Enterprise SSO | 🟡 | `module_status.sso = false`; settings page exists, no IdP wired. |
| Auto provisioning/deprovisioning | ⬜ | Not started. |
| Compliance roadmap | ⬜ | Not started. |
| Disaster recovery docs | ✅ | Trust & Recovery page (`trust_health`); DR posture documented honestly (Supabase-managed backups). |
| Data residency | ⬜ | Not started (Supabase region only). |

### Localization / accessibility
| Capability | Status | Notes |
|---|---|---|
| Multi-language | 🟡 | Runtime supports 10 complete locale catalogs and centralized locale/formatting infrastructure; broad page-by-page translation rollout remains open. |
| Local date/number/currency formatting | ✅ | `LocaleContext` formatCurrency/formatDate; RepresentationEngine formatting. |
| Screen-reader support | ✅ | Lighthouse accessibility 100 (Session 18); aria-labels added. |
| Adjustable text size | ⬜ | Not started. |
| Color-contrast compliance | ✅ | WCAG AA verified (Session 18); BRAND colors tested against soft-tint backgrounds. |

### Engagement / retention
| Capability | Status | Notes |
|---|---|---|
| Contextual help | ✅ | Help Guide (SarahChat rebranded); ToolOnboardingPopup per-tool coachmarks. |
| Feature walkthroughs | ✅ | `useToolOnboarding` hook (Session 3). |
| Recognition / gamification | 🟡 | GamificationContext exists; Company Wall has recognition. Partial. |
| Weekly/monthly digest | ✅ | Monthly Performance Review (`/app/review`, printable). |
| Referral / invite mechanics | ✅ | Invite flow (`/join/:inviteId`, `accept_invite` RPC). |

### Extensibility / integrations
| Capability | Status | Notes |
|---|---|---|
| Public API coverage | ✅ | `api-gateway` edge function — read-only public API (contacts/deals/invoices/products/tasks) gated by `verify_api_key` RPC. API keys now hashed (SHA-256) at rest, not plaintext. Business-scoped + RLS backstop. |
| Webhooks | ✅ | `dispatch-webhooks` remains available for authenticated webhook dispatch; queued deliveries now have a live `dispatch-webhook-deliveries` worker, Vault-backed authentication, pg_cron scheduling, retry handling, and verified HTTP 200 cron invocation. |
| Integration gallery | 🟡 | Integrations page exists; Termii SMS + WhatsApp routing fixed (Session 10); Paystack/Flutterwave live. |

### Core architecture
| Capability | Status | Notes |
|---|---|---|
| Multi-location | 🟡 | Partial — locations referenced in some tables. |
| Multi-currency | 🟡 | User-facing currency chooser is implemented and independent of country; organization/legal-entity currency is supported in global structure. Full transaction/accounting cross-currency certification remains open. |
| Multi-entity consolidation | 🟡 | Organization + parent/subsidiary model and consolidated KPI/financial reporting are implemented and live; production customer-data verification remains outstanding. |
| Shared identifiers across modules | ✅ | Context graph (Session 13: `link_entities`, `business_relationships`). |
| Reusable approval primitive | ✅ | `ApprovalRouter` + `approvals` engine (Session 7); SoD fix (Session 5). |
| Document versioning / co-editing | ⬜ | Not started. |
| Audit trails | ✅ | `audit_row_change` triggers extended to intelligence tables (Session 14, `trust_health`). |
| Data retention / deletion controls | 🟡 | Organization retention policy, legal holds, processing-run ledger, eligibility checks and hourly scheduling are live-verified. Actual destructive deletion/archive execution remains open and separately controlled. |

### Automation health (#20 partial)
| Level | Status | Outcome |
|---|---|---|
| End-user | ✅ | Automations page exists; runs table (`automation_runs.status` = success/failed) tracks outcomes. Data-trigger automations (deal/invoice/task/staff) fire live via Postgres triggers. Scheduled automations fire hourly via pg_cron. |
| Business-owner | ✅ | Ignored automations + automation health (success rate, recent runs, never-run) surfaced in Owner Intelligence. |
| Builder | 🟡 | `module_status.automations` reason corrected (was stale — the engine was always real). Scheduled executor + `automation_health` RPC added. Real trigger execution now: data-triggers via Postgres triggers, scheduled via pg_cron. Live production verification confirms the scheduled automation infrastructure is present; no execution rows were observed in the last hour, so customer-specific scheduled automation behavior remains unproven without a real scheduled automation. |

---

## Business-module completeness (tracked separately — PRD requirements)

### Sales
| Capability | Status | Notes |
|---|---|---|
| Contacts / deals | ✅ | CRM + deals; `emit_deal_won` fixed (Session 13). |
| Industry terminology | 🟡 | Partial. |
| Deal-product linking | ✅ | Quotes → invoices; deal lineage. |
| Proposals / contracts | ✅ | Legal module (Session 7); Quotes (Session 4). |
| E-signature | ✅ | Full signing flow (Session 4: `/sign/:token`, RPCs). |
| Time / billing | ✅ | Time tracking + invoices. |
| Scheduling links | ✅ | Public appointments (`/book/:slug`). |
| Campaign ROI tied to revenue | 🟡 | UTM/referrer capture persists through signup into `discovery_referrals`; `discovery_roi` links explicit deal/subscription revenue. Live campaign-to-paid-revenue certification remains outstanding. |
| Automatic lead routing | ⬜ | Not started. |

### Inventory / POS
| Capability | Status | Notes |
|---|---|---|
| Product catalog | ✅ | Products + inventory (two stock models). |
| Stock levels | ✅ | `products.stock` + `inventory`. |
| Low-stock alerts | ✅ | `InventoryLow` event fixed (Session 15); INV-001 recommendation. |
| BOM / manufacturing | ⬜ | Not started. |
| Vendors / procurement | ✅ | Vendors + POs + RFQ (Sessions 2, 7). |
| Purchase orders | ✅ | PO lifecycle + goods receipt (`apply_goods_receipt`). |
| POS | ⬜ | Not started. |
| Barcode scanning | ⬜ | Not started. |
| Receipt printing | ⬜ | Not started. |
| Offline transaction capture | ⬜ | Not started. |
| Local payment rails | ✅ | Paystack + Flutterwave. |

### Work / projects
| Capability | Status | Notes |
|---|---|---|
| Task dependencies | ✅ | Canonical `work_dependencies` model + `blocked_work` blocker display + prerequisite management UI. |
| Subtasks | 🟡 | Partial. |
| Milestones | ✅ | Projects Nigeria. |
| Capacity / workload | ✅ | `capacity_intelligence` RPC. |
| Project templates | ✅ | Tenant-scoped reusable templates + transactional project/task instantiation + Projects entry point. |
| Portfolio dashboard | ✅ | Projects + Executive Cockpit. |
| Goal cascading | ✅ | OKR engine (Session 14: objectives → key results → metric links). |

### Intelligence (generative layer)
| Capability | Status | Notes |
|---|---|---|
| Natural-language querying | 🔴 | Phase 3 generative — deferred per §33 (build only after core modules have real paying customers + transaction history). |
| Cross-department automation | 🟡 | Event bus coordinates; execution engine incomplete. |
| Proactive surfacing | ✅ | Critical recommendations notify the owner (Session 14); Cockpit feed. |
| Automation health | ✅ | `automation_health` RPC + scheduled executor (see #20 above). |
| Deterministic fallback views | ✅ | All intelligence is deterministic SQL over real tables (§22/§38). |

---

## Verification baseline (this closure)
- **tsc:** clean (0 errors)
- **vite build:** 0 warnings
- **vitest:** 164/164 passing (was 61 at Session 9 → +103 across the intelligence + extensibility phases)
- **schema drift:** 0 (frontend `.from()`/`.rpc()` references all backed by migrations)
- **CI:** Schema Drift ✅, CI ✅ (migrations apply clean), Vercel ✅
- **Commits this session:** #14 telemetry, #18 owner intelligence + cross-tenant fix, #16/#17 sector + behavior rules, #19/#34 builder dashboard, #20 automation health + scheduled executor, #extensibility API key gateway + plaintext-storage fix — all on main, all CI green.

## What "done" means here
Every ✅ in this checklist is verified in the codebase with tsc clean, build succeeding, tests passing, and CI green. It does NOT mean the live database has the migrations applied, or that production end-to-end testing has run. The deploy caveat (apply `080`–`20260101000014` to live Supabase, project `kgsgqvatyleetyquffya`) is the single remaining blocker for every DB-backed ✅ to become real for actual users. Everything marked 🔴 (external data, generative AI) is deliberately deferred — fabricating it would violate the §22 anti-hallucination rule that has governed the entire intelligence build.


## Continuous closeout verification — 2026-09-29

The numbered external gates were re-checked in order during the current closeout pass:

1. **GitHub Actions runner evidence — BLOCKED externally.** Latest repository run `36554782605` (Avenize Control Plane, main) completed in failure at `2026-09-29T10:18:55Z`; its job `109361217684` returned `steps: null`, so the failure occurs before executable workflow steps and cannot certify the runner. The signed mobile workflow therefore remains source-complete but execution-unverified.
2. **Signed native artifacts — UNVERIFIED.** `.github/workflows/mobile-signed-release.yml` contains Android signed APK/AAB and iOS archive/IPA paths, and Android release signing is wired to CI environment variables. No artifact is claimed until a runner successfully executes the workflow.
3. **Real-device acceptance — UNVERIFIED.** No connected Android/iOS physical-device evidence is available in the current tool context; source readiness is not treated as device acceptance.
4. **Cloudflare production delivery/auth — UNVERIFIED/BLOCKED.** Direct checks of app.avenize.com, /login, and avenize.com were not accessible through the current web verification path; historical direct evidence remains the Cloudflare-managed 403 challenge. No successful authenticated production journey is claimed.
5. **Real Paystack lifecycle + attribution — UNVERIFIED.** Repository payment closeout and reconciliation infrastructure exists, but the required controlled production purchase → provider verification/webhook → ledger → entitlement → attribution evidence is still absent. The live payment closeout report is admin-gated from the available verification context, so no customer revenue certification is inferred.
6. **Physical mobile critical paths — UNVERIFIED.** Signed builds and device acceptance cannot be certified without successful native artifact execution and real-device testing.
7. **Supabase native leaked-password protection — PLAN-LIMITED; COMPENSATING CONTROL IMPLEMENTED.** Supabase's native Auth control remains unavailable on the current plan. Avenize now performs a free HIBP k-anonymity check locally before web signup and password-setting/reset operations, with fail-closed behavior and automated tests. This is recorded as an application-layer compensating control; the Supabase Advisor warning is not being misrepresented as cleared.

**Result:** source implementation continues to advance, but the external evidence gates remain fail-closed. Ads readiness stays **NO-GO / external evidence required** until these gates are actually demonstrated.


## AI Operations / release-gate follow-up — 2026-12-29

- Suite 45 caught a wrong expected audit transition (test expected inactive→inactive; pause correctly writes active→inactive). Assertion corrected in `4da40cf`; exact-head database rerun pending.
- Vercel Preview workflow now pulls isolated Preview env, validates Supabase config, verifies the built artifact and deploys Preview only. Contract and release-verifier expectations aligned (`14ece90`, `a283ac7`, `e5e6301`, `4f9ff24`). No Preview deployment is certified yet.
- Launch-performance browser smoke now asserts the current homepage, module links, relationship-map interaction and FAQ rather than retired copy/sections (`6d9bde0`).
- Invite confirmation now consumes the callback token through authenticated server-side `accept_invite` after PKCE/MFA; no bearer invite token is persisted in localStorage (`0638448`, `a14680e`). Onboarding no longer reads the dead OAuth local-storage key (`e37b09b`).
- Browser-storage audit now distinguishes non-sensitive consent preferences from authentication/session secrets (`4c0ec9e`).
- Open blockers remain: Deno locked esm.sh/tslib integrity mismatch; unrelated cross-module journey `NOT_AUTHORIZED`; npm audit earlier reported 3 critical/33 high/12 moderate; Semgrep reported 79 blocking findings; stale Brand Constitution policy contradicts approved brand and Vercel direction.
- Latest source fixes are not yet certified. Keep PR #1191 draft; do not merge or release until exact-head CI, suite 45, security review and Preview validation pass.


## Security hardening continuation — 2026-12-29

- Prior Semgrep artifact reported 4 ERROR findings and 2 workflow-wide secret exposure warnings. Fixes committed: shell injection removed from production workflow inputs (`b305d7c`); Nuclei no longer installs via curl-to-shell (`178f63f`); convergence probe subprocess receives only allowlisted database inputs (`7feb43f`); unused Supabase secrets removed from CI workflow-wide env (`b19e13a`); native payment handoff redirect restricted to fixed Avenize scheme/host/path (`596657b`); Dependabot 7-day cooldown added (`39ba184`).
- Latest exact-head CI was queued on code head `39ba184`; subsequent docs update `87d53a7` did not change application code. Rerun results are not yet available.
- Remaining release blockers: suite 45 corrected assertion still needs passing rerun; Vercel Preview and marketing smoke still need successful execution; Deno lock integrity mismatch unresolved; cross-module journey `NOT_AUTHORIZED` remains; npm audit and remaining Semgrep findings require remediation; Brand Constitution remains inconsistent with approved Avenize brand/Vercel direction.
- PR #1191 remains draft; NO-GO. No production changes.

---

## Master workstream register update — 2026-12-30 13:50 WAT

### Control point
- PR #1191, feat/avenize-ai-operations-dashboard, current source head observed: f762836858ce7e78a1691c6ff66ae46bfac256fa. Draft / open / unmerged. Release remains **NO-GO**.
- Evidence below belongs to this exact head unless explicitly identified as a preceding run. Do not transfer results between commits.

### Ordered active register
1. **Core CI + exact-head regression suite — PENDING.** Current exact-head CI run 52752333442 is queued. Earlier run 52738389169 passed Type Check, Design Constitution, Localization, UI Contract, UX, Lint, Agent Harness, Schema Drift, Migrations Apply Clean and Session Lifecycle; Unit Tests failed on a deployment-contract expectation mismatch (148 files: 147 passed, 1 failed; 1,375/1,376 tests). A later Preview run on the current head passed all unit tests: 148/148 files and 1,375/1,375 tests. Do not mark the full CI gate passed until 52752333442 completes and its build/E2E jobs are green.
2. **Schema / governance generated artefacts — OPEN.** Exact-head Schema Drift run 52752333468: schema-drift and migration-test jobs passed; governance and contract-manifest jobs failed because seven committed generated manifests/contract files are stale and supabase/contract/integrity_seed.sql is newly generated. Operationalization run 52752333602 independently confirms the same 7-file diff (1,241 insertions / 301 deletions). Review generator provenance and each semantic delta, regenerate deterministically, then selectively commit validated artefacts. The integrity seed is a generated contract artifact, **not a migration**; never apply it to Production.
3. **Vercel Preview — CODE PATH VERIFIED, DEPLOYMENT BLOCKED BY HOBBY QUOTA.** Exact-head Preview run 52752333761: project-access preflight passed; Preview metadata check passed and confirmed isolated Supabase entries; deployment API returned HTTP 402 due exhausted Hobby daily deployment quota. No paid upgrade or Production fallback. Retry only after quota reset. No deployment READY claim.
4. **Launch Performance — BLOCKED BY MISSING STAGING SECRET.** Exact-head run 52752333575 fails closed because protected GitHub Environment preview lacks VITE_SUPABASE_URL (and the paired staging anon key must also be present). Owner-side setup required: configure VITE_SUPABASE_URL and VITE_SUPABASE_ANON_KEY in the protected GitHub Actions environment named preview, using staging-only values. Never copy Production credentials.
5. **Mobile native builds — OPEN / ENVIRONMENT BLOCKED.** Android fails on the same missing Preview Supabase URL. iOS still tries Vercel CLI project linking and fails with User not found (404) despite API project access. Align iOS with the same protected staging-only environment contract; do not use Production credentials or widen token scope as a workaround.
6. **Launch Security / adversarial security — OPEN.** Exact-head Launch Security 52752333740 retains WARNs for effective RLS inventory, route/RPC authorization, tenant isolation, mass-assignment, trusted throttling/bot protection and strict input validation. Adversarial security audit 52752333616 remains non-green; Semgrep source scan and dependency/repository hygiene passed. Remediate real findings; do not suppress or relabel WARNs as PASS.
7. **Historical secret and mobile security scans — OPEN.** Free Security Certification 52752333416: npm high/critical audit, OpenSSF Scorecard, Dependency Review passed; TruffleHog history scan and Gitleaks failed; MobSF source scan failed; CodeQL was still in progress at last observation. Investigate findings individually; no blanket allowlist, history rewrite or rotation without confirmed secret and controlled plan.
8. **Production security probe — EXTERNALLY BLOCKED.** ASAL-5 run 52752333536 reports Cloudflare Managed Challenge HTTP 403 for avenize.com, avenize.com/security and app.avenize.com/app. This prevents origin-header inspection and is not a security pass. Preserve Cloudflare protections; use an approved verification route, not a bypass.
9. **Acquisition readiness — NO-GO / EXTERNAL EVIDENCE.** Exact-head run 52752333413 reports 12 PASS, 0 FAIL, 4 BLOCKED, 5 NOTE. Blockers include hosting cutover/source-of-truth reconciliation, live Cloudflare verification, a real production payment lifecycle/revenue attribution proof, and successful CI evidence. No live payment or hosting change authorized.
10. **Independent certification + release decision — OPEN.** Complete current-head CI, schema/governance, security, Preview, performance, mobile as required, independent review and external evidence. Keep PR Draft and release NO-GO until all applicable evidence is current and green.

### Safeguards
- No Production deployment, DNS/alias change, production database migration, customer-data change, payment action, secret disclosure/rotation, Cloudflare security weakening, or paid Vercel upgrade was performed.
- Keep the integrity_seed.sql artifact out of migrations. Do not increase Android minSdk without a compatibility decision. Distinguish implemented, verified, independently validated, certified and released.
- Owner action required for Preview environment: configure staging-only VITE_SUPABASE_URL and VITE_SUPABASE_ANON_KEY in GitHub Environment preview. Owner action also required to resolve Vercel Hobby daily deployment quota by waiting for reset; no paid upgrade is assumed.


## 2026-12-30 exact-head continuation — approval test isolation

- Prior exact head: `63051b55555e371411a2506de13284040bd8f409`.
- The new commission RPC migration corrected the composite assignment defect; the fresh database chain progressed beyond the multi-business commission assertions. The chain then failed later at the self-approval negative test because it reused the multi-step approval `e4444444-4444-4444-4444-444444444444` after the preceding test had correctly completed it. The subsequent call therefore raised `Approval is no longer pending`, not the intended self-approval denial.
- Corrected the test fixture rather than weakening the assertion: added a dedicated pending approval whose requester is an authorized manager, then tested that same requester attempting to approve it. The test now checks the record remains pending at step 1 and no audit row is written.
- Test correction commit: `75efeac6ff09b4f85d6e87e24462a0907c986556`.
- On head `63051b5`, CI completed lint, UX, localization, migration apply, edge-function type check, unit tests, type check and build successfully; Playwright E2E was still running at last poll. Fresh migration chain failed only at the test-order/fixture issue above; security invariants passed.
- Schema Drift: migration-test, schema-drift, shadowed-columns, dead-UI, pricing and design checks passed; contract-manifest and governance failed because deterministic generated artifacts differ from committed manifests. Operationalization produced a 7-file tracked diff (1,241 insertions / 301 deletions) and a new `supabase/contract/integrity_seed.sql`; generated output must be reviewed and regenerated deterministically before selective commit. The seed is an artifact, not a migration; do not execute it against production.
- Launch Security, Acquisition Readiness, Performance, Mobile Native Build, Vercel Preview and Free Adversarial Security Battery remain failed on this head; ASAL-5 passed on this run. Inspect exact job logs and remediate genuine findings; do not treat a failed aggregate as a pass.
- Next: validate the corrected database suite on the new exact head; inspect Launch Security / acquisition / Preview / mobile failure logs; reconcile generated manifests only after provenance and semantic review. PR #1191 remains draft / NO-GO. No production data, payments, secrets, DNS, Cloudflare settings or production release changed.


## 2026-12-30 follow-up — mobile QA and release evidence blockers

- Corrected the self-approval database test fixture in `75efeac6ff09b4f85d6e87e24462a0907c986556`; a dedicated pending approval is now used so the negative test does not reuse an approval already completed by the multi-step test.
- Removed an unnecessary Vercel CLI `vercel link` step and its token/team/project environment from iOS QA in `eea140ba128654915fd3fd335f520a9d096879d4`. The iOS job did not use the linked project after that step; removing it avoids a known CLI-only `User not found (404)` failure. The build still requires the protected Preview credentials and remains unverified until rerun.
- Android and Launch Performance fail closed because GitHub Actions environment `preview` does not currently provide `PREVIEW_SUPABASE_URL` and `PREVIEW_SUPABASE_ANON_KEY` (mapped to the VITE build variables). Vercel Preview variable metadata exists, but the workflow cannot retrieve sensitive plaintext from Vercel's metadata API. Owner action: add the two staging-only values as secrets to GitHub Environment `preview`; do not use Production values.
- Vercel Preview exact-head run reached both project-access and Preview-variable metadata checks successfully, then stopped because the Vercel Hobby deployment quota was exhausted. No paid upgrade or Production fallback was attempted.
- Launch Security evidence remains: PASS for public client key, encryption-at-rest/TLS, password delegation, query parameterization, content escaping, upload controls, response trimming, security headers, HTTPS and dependency scan; N/A for custom session cookies; BLOCKED for historical Git-secret purge; WARN for effective RLS inventory, route/RPC authorization, tenant isolation, mass-assignment, trusted auth throttling, bot protection and strict server input validation. These are evidence gaps and must be closed with concrete inventory/tests/configuration, not by changing statuses.
- Acquisition Readiness on the same head: 13 PASS, 1 FAIL, 3 BLOCKED, 5 NOTE. The one FAIL is live Cloudflare HTTP verification; Production payment lifecycle/revenue attribution and successful CI execution remain BLOCKED. Vercel Preview is not evidence of Production custom-domain serving.
- Current source head at this update: `eea140ba128654915fd3fd335f520a9d096879d4`; exact-head workflow results have not yet been returned. PR #1191 remains draft / NO-GO. No Production data, payment, secret, DNS, Cloudflare security setting or Production release was changed.


## 2026-12-30 latest exact-head diagnosis — second approval fixture isolation defect

- Prior tested head: `94c7d87a2821d8791d5313d91f4807bc340d901f`. Fresh Chain Verification run `52755875163`: Security invariants passed; fresh database migration chain failed at `tests/database/34_rls_policy_closure.sql:372` with `Approval is no longer pending`.
- The earlier correction `75efeac6` isolated the self-approval scenario, but inspection of the exact current test file showed a second stale fixture: the unauthorized-staff negative test still attempted to decide multi-step approval `e4444444-4444-4444-4444-444444444444` after the authorized manager test had completed it.
- **Implemented:** commit `bbf9a263bce67b8bcb1cb5c8fe45375ea47d51cf` adds a distinct pending approval requested by ordinary staff and points the unauthorized decision, unchanged-state assertion, and forged-audit guard at that fixture. Authorization assertions are unchanged; no policy or RPC behavior was weakened.
- Exact-head Chain Verification, CI, Schema Drift and other workflows for `bbf9a263` are queued/in progress. Do not mark the fixture fix verified until the fresh chain completes.
- Other exact-head evidence from `94c7d87`: CI passed; UX, CodeQL, Brand Constitution, Dependency Review, Store Readiness, Capability Foundation, Agent Harness, Standalone Feature Completeness and ASAL-5 passed. Chain Verification failed only at the approval test fixture; Schema Drift contract-manifest and governance failed on generated drift; Operationalization produced seven changed generated files plus `integrity_seed.sql` (not a migration); Launch Security and security certification remain failed on substantive evidence gaps/findings.
- Preview, Launch Performance, Android and iOS fail closed because the protected GitHub `preview` environment does not contain staging-only `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY`. Do not substitute Production credentials. Vercel Preview also cannot deploy while Hobby deployment quota is exhausted; no paid upgrade or Production fallback.
- Gitleaks scanned 27,695 commits / ~135.64 MB and reported 165 historical matches; TruffleHog reported 25 unverified results and 0 verified secrets. These are not cleared findings. Review exact matches and classify; do not rewrite history or rotate secrets absent confirmed credentials and a controlled plan.
- Acquisition source gate remains NO-GO: one live Cloudflare HTTP verification failure and three blocked evidence items, including production payment lifecycle/revenue attribution. Cloudflare challenge responses are not treated as a security pass.
- PR #1191 remains Draft / NO-GO. No Production deployment, data/payment change, secret disclosure/rotation, DNS change, Cloudflare security weakening, or paid Vercel upgrade was performed.
