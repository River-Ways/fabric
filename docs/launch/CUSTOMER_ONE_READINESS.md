# Avenize Customer One Readiness

**Purpose:** Get one real business safely onboarded and operating on Avenize, then turn the verified path into a repeatable process for customers 2–10.

**Current decision: NO-GO for an unrestricted production launch. Controlled pilot remains conditional on the P0 evidence below.**

This ledger deliberately separates implemented code, live production evidence, automated test evidence, and items that remain unverified. A green-looking screen, a draft PR, or a static source check is not customer acceptance.

## Pilot boundary

- Invite-only, one business at a time, with direct operator support.
- Ads Gate is a separate release workstream; no advertising or measurement promises are made during the pilot.
- No unrestricted public signup until the launch-security and acquisition gates pass.
- No Avenize subscription charge until a real payment transaction and ledger/entitlement reconciliation are certified.
- No anonymous public booking writes until trusted rate limiting and abuse controls are in place.
- Only modules and journeys that pass the Customer One acceptance tests may be enabled for the pilot. Other modules must show an honest unavailable/coming-soon state, not fabricated data or a silent failure.
- No production migration, deployment, billing change, or customer-data write is authorized by this document.

## Live production evidence (read-only inspection, 2026-12-03)

The connected production database was inspected without writes.

| Capability | Evidence | Remaining proof |
|---|---|---|
| Business creation | `create_business_and_owner(text,text,text,text)` is SECURITY DEFINER and authenticated-only. Candidate migration `20261203200000_onboarding_inherit_organization_locale_defaults.sql` adds an advisory-lock duplicate guard, inherits organization country/currency/timezone, creates the owner membership and `#general` channel atomically, and seeds an **inactive** Nigeria VAT suggestion only for `NG`; it cannot be applied until the owner confirms tax setup. | Exact-head `45_customer_one_onboarding.sql` test must pass; operator must confirm the customer's actual country, currency and timezone before finance use. Fresh signup and first workspace still need a controlled real-account test. |
| Invite acceptance | `accept_invite(text,text)` exists, is SECURITY DEFINER, authenticated-only, checks one-time token, expiry, invited email, membership and token consumption. | Real invite → auth callback → accepted membership → correct workspace. |
| Membership resolution | `get_current_membership()` and `resolve_current_user_context()` exist and are authenticated-only. | End-to-end workspace switching and role matrix. |
| Staff tenant identity | Read-only production catalog confirms authenticated users have UPDATE privileges on `staff.business_id` and `staff.user_id`; the self-update policy is keyed to `auth.uid()` but does not freeze either column. No identity-immutability trigger is installed. | Candidate adds `20261203220000_staff_tenant_identity_immutability.sql` and an authenticated-session regression test. This is a P0 tenant-isolation repair; exact-head migration replay and negative test must pass before onboarding. |
| Organization boundary | Read-only production review found browser owners could change `businesses.organization_id` without proving membership/authority in the destination organization. | Candidate migration `20261203250000_business_organization_immutability.sql` now blocks browser-role organization transfers; `25_business_organization_immutability.sql` exercises a two-organization negative case. Exact-head migration and security tests must pass. |
| User-owned tenant keys | Read-only production review found six user-owned business-scoped tables allowed their own rows' `business_id` to be retagged. | Candidate migration `20261203230000_tenant_business_id_immutability.sql` now covers `onboarding_progress`, `user_ai_memory`, `user_goals`, `user_learning`, `user_pinned_items` and `user_xp`, in addition to the existing shared-record inventory. Exact-head replay and negative tests must pass.
| Public booking | Anonymous direct table privileges were broader than the intended boundary; the production writer RPC is not executable by anonymous users. | Apply and verify the narrow read-only public RPC migration; keep public writes disabled until abuse protection is certified. |
| Documents storage | The `documents` bucket is private and production object policies are scoped to the active staff business path. Document and folder tables allow tenant-scoped reads to staff and reserve management writes for owner/admin/manager. The server-side MIME/size policy migration `20260918090000_harden_documents_storage_type_size` is **not** recorded in production migration history. The live bucket contract is 10 MiB and PDF/JPEG/PNG/WebP only. | Candidate UI and migration now match the live bucket contract (10 MiB, four MIME types) and use short-lived signed URLs; apply the server-side policy through the approved release and pass two-tenant upload/open/download tests before certifying document storage. |
| Cashflow and Executive Cockpit | Production `cashflow_entries` exists with RLS enabled and a same-business policy; its canonical fields include `business_id`, `amount`, `type` and `date`. The legacy `cashflow` and separate `transactions` tables also exist. | Candidate Cash Flow and Executive Cockpit now use paginated `cashflow_entries` with explicit business filters; dashboard metrics distinguish empty from unavailable and show UNKNOWN when cashflow, pipeline, people or capacity sources fail. Exact-head tests and real-workspace reconciliation remain pending. |
| Email and payments | Candidate migration `20261203280000_restrict_email_queue_to_owner_welcome.sql` revokes browser access to generic `queue_email` and exposes only a no-argument owner-welcome RPC that derives the verified address, owner membership, tenant, template and payload server-side. Production delivery remains unverified: the email-service Vault cron secret must be configured in Vault and the Edge Function, then a controlled send observed. | Apply only through the approved release; prove owner-only queueing, verified-recipient binding, event persistence, provider delivery, retry/bounce handling and tenant isolation. Do not claim successful delivery or charge customers through Avenize until tested end-to-end. |

These catalog checks establish that the RPCs exist and have the stated grants. They do not substitute for a real browser-based onboarding test.

## Product readiness snapshot

The standalone-feature registry currently marks these seven major products **partial**. Their core workflow, CRUD, ownership/permissions and tenant-isolation capabilities are generally marked verified, but standalone depth is incomplete.

| Product | Current registry status | Important remaining gaps |
|---|---|---|
| CRM | Partial | Discovery/detail depth, notifications, escalation, reporting, bulk operations, import/export, error recovery and production observability. |
| Projects & Tasks | Partial | Discovery, import/export, reporting, notifications, audit depth, error recovery and production observability. |
| People / Organogram | Partial | Workforce lifecycle, notifications/escalation, documents, reporting, testing and production observability. |
| Meetings | Partial | Full lifecycle, follow-up/capture, reporting, audit depth and production E2E. |
| Operational Intelligence | Partial | Discovery, notifications/escalation, bulk/import-export, admin configuration and observability. |
| Revenue Intelligence | Partial | Actionable owner-driven workflows, recovery measurement, lifecycle and E2E coverage. |
| Payments | Partial | Live payment journey, investigation depth and recovery/reporting certification. |

Do not interpret these statuses as proof that every page is broken. They identify capability gaps that must be tested against the first customer's actual workflow.

## Customer One P0 acceptance

### 1. Identity and workspace
- [ ] Signup, email verification, login, logout and password recovery work end-to-end.
- [ ] A new customer can create exactly one correctly owned business workspace.
- [ ] Confirm the customer's actual operating country, base currency, timezone and tax regime before entering finance data; never assume the Nigeria defaults are correct for a non-Nigerian business. The suggested VAT row remains inactive until explicit owner confirmation.
- [ ] Invite acceptance consumes a one-time token and assigns the intended role.
- [ ] Workspace switching cannot retain stale data or permissions from the previous tenant.
- [ ] Unauthorized and cross-tenant reads/writes are denied by database policy, not merely hidden in navigation.

### 2. Core business workflows
- [ ] Agree the customer's required modules before enabling them.
- [ ] Every enabled module can create, read, update and archive its real records.
- [ ] Lists, detail pages, search/filter and empty/error/loading states work.
- [ ] Ownership, role permissions, notifications and audit history are correct for the selected workflows.
- [ ] No demo records, fabricated totals or success messages unsupported by persisted data.
- [ ] Documents upload to private storage, use scoped signed URLs, and support open/download/star actions without cross-tenant access.
- [ ] Finance figures reconcile to the underlying records and display UNKNOWN when the source is unavailable.

### 3. Security and reliability
- [ ] Fresh-database migration chain applies cleanly and is replay-safe.
- [ ] Two-tenant adversarial RLS/RPC tests pass on the exact candidate head.
- [ ] Module route gates fail closed on entitlement, readiness or RPC errors.
- [ ] Authenticated session and invite lifecycle tests pass.
- [ ] Backups and a restore procedure are verified before storing critical customer records.
- [ ] Error monitoring, support contact and incident ownership are active.
- [ ] Desktop and mobile journeys are keyboard-accessible and responsive.

### 4. Commercial and operational boundaries
- [ ] Pilot pricing and terms are communicated directly; no unverified automated charge.
- [ ] Paystack live transaction, webhook idempotency, ledger and entitlement reconciliation pass before Avenize billing is used.
- [ ] Email delivery and bounce/failure handling pass before delivery is promised.
- [ ] Public advertising, analytics attribution and public booking writes remain outside the pilot until their separate gates pass.

## Current engineering evidence

- Integration candidate: [PR #870](https://github.com/River-Ways/fabric/pull/870).
- Ads Gate / operationalization remains separate: [PR #810](https://github.com/River-Ways/fabric/pull/810).
- Brand Constitution passed on an earlier exact integration head; rerun is required after the latest security-audit changes.
- Current-head CI, migration-chain, adversarial security, operationalization and preview checks must complete before this ledger can move to GO.
- The launch-security audit remains a public-launch gate. Its RLS inventory, production auth matrix, two-tenant evidence, native auth throttling, bot protection and route-level input validation warnings must not be silently converted to PASS.

## Release decision rules

**GO for one controlled customer** only when every applicable P0 test above has exact-head evidence, the selected module scope is documented, and a human operator is ready to support the pilot.

**NO-GO** if tenant isolation, workspace ownership, authentication, data persistence, backup/recovery, or any enabled customer-critical workflow is unverified or failing.

**Not required for Customer One:** completing every standalone mini-product, opening Ads Gate, unrestricted self-serve signup, or activating unverified automated billing. These remain separate milestones toward customers 2–10 and public launch.

## Evidence ledger update format

For every item, record: exact commit SHA, test/workflow run URL, result, affected files/migrations, production impact (if any), and the independent reviewer. Never mark an item complete from an audit plan or an agent's claim alone.


## Security remediation update — 2026-12-03

The following source-level corrections were committed to the Customer One integration branch. They are **not yet CI-verified, independently certified, or applied to production**:

| Finding | Source correction | Evidence / remaining work |
|---|---|---|
| Auth callback treated an MFA lookup error as no MFA | Callback now uses `getUserMfaStrict` and stops routing when the security-settings lookup fails. | Commit `a7ce15eba5da4bc62168cafd21b7c3916decc9c0`; contract test `2c6dcbfe345402705c50e3bb85015536548f09ed`. Run callback/invite tests and review native server-enforced MFA separately. |
| SECURITY DEFINER email fan-out read a caller-overridable custom setting for its outbound URL while attaching the Vault cron secret | Removed the caller-controlled URL; the function now uses the fixed reviewed Supabase email-service endpoint. | Migration commit `924f38f9aaa1d215a7589bdceb5ef95321c804e3`; contract test `17c7c8adf585f28b01fe3b4f708aac1fc3e75d09`. Verify migration on a disposable database and inspect trigger ownership/grants before any production application. |

No production migration, secret, deployment, customer record, or billing state was changed. GitHub returned no workflow runs or combined status entries for the latest source commit at the time of this update. The PR remains **NO-GO** until exact-head CI, disposable migration replay, independent security review, and the applicable Customer One acceptance evidence are complete.


## Email trigger privilege tightening — 2026-12-03

- The welcome-email migration now explicitly revokes EXECUTE on `public.fanout_email_event()` from `PUBLIC`, `anon`, and `authenticated`. The existing database trigger remains the invocation path; browser roles receive no direct function privilege. This complements the fixed outbound endpoint and Vault-secret fail-closed behavior.
- Added a contract assertion in `tests/security/emailFanoutContract.test.ts` for the revoke statement.
- Source commits: migration `68fb78d4880de7ac51e78853db77e86bbd7f7912`; contract test `2eaefdfb1d16e4c5dab9cc4db159873c6301ef23`.
- **Verification:** source changes committed; test has not been executed and migration has not been replayed against a disposable database. Before any production application, verify the existing trigger remains attached and fires under its owner after the revoke. No production database, secret, Edge Function, or customer data was changed.


## Staff membership tenant-binding finding — 2026-12-03

A second read-only production catalog query reconfirmed that `authenticated` has table UPDATE and column UPDATE privileges on `staff.business_id` and `staff.user_id`. The same read-only check counted 39 production businesses and 39 active staff memberships, confirming this is a live multi-tenant system rather than an isolated single-tenant deployment. A separate catalog check also confirmed authenticated UPDATE on `businesses.organization_id` with no organization-transfer guard installed. The same ACL review found a permissive `businesses_own_update` policy and table-level UPDATE grants to authenticated/anon, allowing any active member to attempt changes to plan, subscription and other protected business columns. The only self-scoped UPDATE policy checks `auth.uid()`; the current production trigger set does not include `staff_identity_immutability`. This leaves a direct tenant/auth-identity reassignment path through the user's own staff row. No mutation was attempted.

The integration candidate now includes migration `20261203220000_staff_tenant_identity_immutability.sql`, which rejects changes to staff `id`, `business_id`, and `user_id` while preserving ordinary profile updates. `tests/database/22_staff_tenant_identity_immutability.sql` exercises the authenticated self-update path, and CI runs it after the RLS attack suite. **This is source-level remediation only until exact-head migration replay and the regression test pass; it has not been applied to production.**


### Staff self-reactivation guard — candidate remediation 2026-12-03

The live `staff_self_update` policy also permits an inactive member to update their own row. The existing profile trigger did not govern `active`, `is_active`, or offboarding audit fields. This left a self-reactivation path after a manager had deactivated the account.

Candidate migration `supabase/migrations/20261203240000_staff_lifecycle_self_update_guard.sql` adds a dedicated lifecycle trigger. Browser sessions may change access-status fields only when the actor is a different, active owner/admin/manager in the same business; service-role and direct database administration remain available. The regression test now deactivates a normal member through the canonical RPC, switches to that member's authenticated identity, attempts direct self-reactivation, and asserts that the write is rejected and the account remains inactive. Existing profile edits remain covered as an allowed path.

This is candidate-only source hardening. It has not been applied to production and is not certified until the exact-head migration, database and application test suites pass.

### Shared-record tenant reassignment sweep — 2026-12-03

A further read-only catalog sweep found additional permissive self/creator update policies where a caller could keep their own `created_by`, `staff_id`, or `user_id` predicate true while changing a shared row's `business_id`. The affected production tables include the nine shared tables `channels`, `kb_spaces`, `events`, `meeting_chat_messages`, `notifications`, `time_blocks`, `time_entries`, `time_off_requests`, and `timesheets`, plus six user-owned business-scoped tables: `onboarding_progress`, `user_ai_memory`, `user_goals`, `user_learning`, `user_pinned_items`, and `user_xp`. The personal tables remain user-scoped; the guard prevents their business context from being retagged. `user_workspace_selections` is intentionally excluded because it is the mutable active-workspace selector.

Candidate migration `supabase/migrations/20261203230000_tenant_business_id_immutability.sql` adds a `BEFORE UPDATE OF business_id` trigger to those 15 tables when the table and column exist, for browser roles, while preserving the trusted service-role and direct database-maintenance path. `tests/database/23_tenant_business_id_immutability.sql` asserts every applicable trigger across the 15-table candidate set is installed and verifies that the shared guard rejects a tenant reassignment. CI runs this regression after the RLS attack suite. The staff identity migration separately freezes `staff.id`, `staff.business_id`, and `staff.user_id`. Candidate migration `20261203250000_business_organization_immutability.sql` also freezes `businesses.organization_id` for browser roles so a business cannot be attached to an unrelated organization; CI test `25_business_organization_immutability.sql` verifies the trigger and denial. Candidate migration `20261203260000_business_update_authority_closure.sql` removes the permissive member-wide update policy, limits profile/locale changes to owner/admin/manager, and revokes browser updates to plan, subscription, identity and hierarchy fields; CI test `26_business_update_authority_closure.sql` verifies the role and column boundary.

These are candidate-only database controls. No production mutation or migration has been performed. Exact-head fresh migration replay, trigger assertions, CI and independent review are still required before any approval to apply them.



### Migration-order correction — staff lifecycle guard

The first fresh-database replay exposed that the legacy schema adds `deactivated_at`, `deactivated_by`, and `deactivation_reason` after the new guard's timestamp. The guard now compares the trigger rows as JSONB and runs on staff updates without statically referencing columns that do not yet exist at that migration point. This preserves coverage after the later columns are installed and allows fresh migration replay to validate the full chain. The prior replay failure remains a failed run; a new exact-head replay is required to establish the correction.


## Regression-contract correction — 2026-12-03

- Review found the email-trigger privilege assertion had over-escaped regex metacharacters and would not match the intended SQL statement. Corrected the expression to match the literal schema-qualified function name and parentheses.
- Test source commit: `6d5d719c9da8df59a67bc8053df05f9caecb4e78`.
- The contract remains **not executed**; this is a source correction, not a passing test result.


## Transactional email delivery-state ordering — 2026-12-03

- Found a delivery-ledger ordering defect: `opened`, `bounced`, and `complained` shared the same precedence, so an early open event could prevent a later bounce or complaint from being recorded. Complaint events could also fail to supersede a bounce.
- Updated the canonical status precedence so `opened` is below terminal outcomes, `bounced`/`failed`/ `cancelled` rank above opens, and `complained` ranks highest. The Resend webhook now imports the shared status map, event mapper, and Svix verifier instead of maintaining duplicate implementations.
- Added regression assertions for open→bounce, open→complaint, bounce→complaint, and complaint→bounce ordering.
- Source commits: shared helper `547deafa64dac717575a3df8551d7a36a37dd464`; tests `14a5f913add60cc92f18638a126cde1442904132`; webhook `94ac6fb7a77306673b1d16b8f76bb29ac78fb025`.
- **Verification:** source refetch confirms the new ordering, tests, and shared webhook imports. Test execution, Deno edge-function tests, and provider webhook replay remain pending; no email provider or production state was changed.


## App-wide MFA gate fail-closed correction — 2026-12-03

- Found that the app-wide `MfaGate` still used the legacy best-effort `getUserMfa` helper. A failed `user_mfa` query returned `null`, which could be interpreted as MFA not enabled and allow the SPA to render.
- Changed the gate to use `getUserMfaStrict`. Lookup errors now stop rendering protected app content and show an explicit security-verification error with a return-to-sign-in action; they are not treated as an absent MFA row.
- Added a regression contract asserting strict lookup, removal of the best-effort call, and the fail-closed error state.
- Source commit: `7b107b29b8229fddb22409cd33938d9a11a22b62`; regression contract commit: `51666b3f13096d115b349f5c0dab14ee88c45994`.
- **Verification:** source changes were committed through GitHub and will be refetched for content confirmation. The Vitest contract has not been executed; this remains a client-side gate, not server-enforced Supabase MFA/AAL. Exact-head CI, native MFA enforcement assessment, independent review and end-to-end verification remain outstanding. No production state was changed.


## Owner welcome queue authorization — 2026-12-03

- The candidate adds `queue_owner_welcome_email()` as a narrow authenticated RPC: it queues only for the caller's own verified owner account. Generic `queue_email()` is service-role-only; `fanout_email_event()` remains trigger-only for browser roles.
- `tests/database/28_email_queue_authority.sql` verifies anon/authenticated/service-role grants and the verified-owner, ordinary-staff, and unverified-owner cases. CI now runs this test after the Customer One onboarding contract.
- **Queue authorization is not delivery certification.** Production's Vault `email_service_cron_secret` was absent in the read-only check and no recent `email_events` were recorded. The Resend/API-key state is not proven absent. Do not promise automated welcome delivery until a real provider delivery and failure/retry path are verified; send the first customer's welcome instructions manually in the meantime.


## Exact-head verification refresh — 2026-12-04

**Candidate reviewed:** PR #870 head `be537273a8116237d8fa4501f3d51b6addf1b7ae` (workflow merge commit `01dda89aabaa94bcc952cde3dc595bb0705c022e`). These are GitHub workflow observations from the 2026-12-03 run set, not proof of production configuration or customer operation.

| Evidence | Observed result | Interpretation |
|---|---|---|
| Type Check | PASS | Static type check completed on the candidate merge. |
| Unit Tests | PASS — 160 files / 1,452 tests | Earlier five failing tests are no longer failing on this run set. |
| UX Tests | PASS | Candidate UX test suite completed. |
| Lint | PASS | 1,118 warnings remain; review security-relevant warnings, do not treat warnings as proof of safety. |
| CodeQL / dependency review / TruffleHog / MobSF / npm high-critical audit / Scorecard | PASS | These checks do not substitute for reviewing Gitleaks' separate historical findings. |
| Gitleaks | FAIL — 46 findings across 15,703 commits | Findings require item-by-item triage and rotation of any real exposed credentials. No blanket allowlist or history rewrite is authorized. |
| Android | FAIL — manifest parse | Root cause identified: XML comment contained illegal `--` within its content. Source correction committed separately on `fix/customer-one-android-manifest-and-readiness-20261204`, commit `720c886005a1a83cf2e9541386ddf1ceca833eea`. Android build must be rerun on that branch before marking fixed. |
| Launch security audit | FAIL CLOSED | RLS inventory (4), route-level server authorization (6), object/tenant access proof (7), trusted auth throttling (11), bot protection (12), and strict server input validation (14) remain WARN. Controls 6, 7 and RLS are direct pilot P0s. Auth throttling and bot controls require explicit review of the invite-only pilot threat model and authoritative Supabase/edge configuration; they must not be assumed present. |
| Production security probe | BLOCKED | Cloudflare Managed Challenge returned 403 for the marketing root, security page and app route. Blocked is not PASS; use an authorized operator/browser verification path without weakening production protections. |
| Preview deploy preflight | FAIL | The preview job had empty `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY`, so the preview build could not connect to Supabase. Configure least-privilege preview-only values in the preview environment; never copy production secrets into an untrusted PR context. |
| Acquisition readiness | NO-GO / 2 external blocks | Live Cloudflare verification and real production payment/revenue attribution remain blocked. Payment/ads evidence is not a prerequisite for an invite-only manually supported pilot unless Avenize billing is enabled. |

### Source-only Android correction

The Android manifest comment was changed from an invalid XML comment containing an internal double-hyphen to a colon separator. The exported launcher/callback activity and non-exported FileProvider attributes were not changed. This is a narrow syntax correction, not a security-policy relaxation. Commit `720c886005a1a83cf2e9541386ddf1ceca833eea` is on a new isolated branch and has not been merged or deployed.

### Current disposition

**NO-GO / NOT CERTIFIED.** The unit-test suite is now green in the observed run set, but Gitleaks has 46 historical findings, the launch-security audit still fails closed on material authorization and tenant-isolation evidence, Android requires a fresh build after the source correction, production probes are blocked by Cloudflare challenge, and the preview environment lacks its own Supabase build configuration. No production configuration, secret, migration, customer record, billing state, merge or deployment was changed by this verification refresh.
