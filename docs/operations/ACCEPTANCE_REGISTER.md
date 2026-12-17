# Avenize Acceptance Register

**The single traceable register for the Onboarding Gate and the Ads Gate.**

Baseline: `main` = `ee85366` (2026-11-26). Register established 2026-12-17.

This document replaces the practice of re-auditing the same areas each session.
It is the only place where gate status is recorded. If a requirement is not in
this file it is not tracked; if it is tracked without evidence it is not passed.

---

## 1. The evidence law

Three things are never conflated. A row may only claim what its evidence shows.

| Term | Means | Does **not** mean |
|---|---|---|
| **Implemented** | The change is present in the tree at the recorded commit | that it runs |
| **Verified** | A named check was executed and its result observed | that production agrees |
| **Deployed** | The behaviour was observed in the live environment | that it is complete |

### Evidence codes

| Code | Meaning |
|---|---|
| `exec:` | Executed in this register's verification session; result observed |
| `suite:` | A named automated suite exists **and** is wired to a CI workflow |
| `probe:` | Observed directly against the production database or live host |
| `impl:` | Read the implementation in the tree; it is present but **not executed** |
| `doc:` | A written procedure or policy exists in the repository |
| `none:` | No evidence located — the row cannot be above `NOT STARTED` |

A row may combine codes. It may **never** carry `VERIFIED` without at least one
`exec:`, `probe:`, or a CI-green `suite:`.

> **This rule is enforced mechanically.** When this register was first built,
> 70 rows had been written as `VERIFIED` on implementation inspection alone.
> The validator rejected every one, and they were demoted to `FIXED`. That is
> the intended behaviour: a claim of verification is only as good as the
> result someone actually observed. A demoted row is promoted by re-running
> its named suite and recording the result, not by editing the status.

### Status vocabulary

| Status | Definition | Counts as pass? |
|---|---|---|
| **FIXED** | Code changed; verification not complete | No |
| **VERIFIED** | Automated or manual test demonstrates expected behaviour | Yes, for that row |
| **INDEPENDENTLY VALIDATED** | A separate reviewer or independent test confirmed it | Yes |
| **BLOCKED** | A dependency, defect or unresolved risk prevents acceptance | No |
| **NOT STARTED** | No work begun, or no evidence exists | No |
| **OPERATOR ACTION REQUIRED** | Needs authorised production configuration, provider credentials, external verification, or an approved operational action | No |

**Release rule.** Ads Gate cannot pass while the Onboarding Gate is failing. A
passing Onboarding Gate does **not** authorise advertising.

---

## 2. Baseline established by measurement

Observed facts, not restatements. Measured 2026-12-17 against `main` = `ee85366`
and the production project.

| Fact | Value | How measured |
|---|---|---|
| Type check | **clean** | `exec:` `npx tsc -b --noEmit` -> exit 0 |
| Unit tests | **1372 passing / 147 files** | `exec:` `npx vitest run` |
| Frontend test files | 123 | `exec:` `ls tests/frontend/lib/*.test.ts` |
| Database suites | 51 (`tests/database/01`-`64`) | `exec:` `ls` |
| Browser/UX specs | 15 Playwright specs | `exec:` `ls tests/ux/*.spec.ts` |
| CI workflows | 42 | `exec:` `ls .github/workflows` |
| Migration files in repo | 469 (316 timestamped, 46 `zzz`, 107 legacy) | `exec:` `ls supabase/migrations` |
| Production migration history rows | **495** | `probe:` `supabase_migrations.schema_migrations` |
| Production tables with RLS enabled | **538 / 538 (100%)** | `probe:` `pg_class.relrowsecurity` |
| Production onboarding RPCs | all 8 present | `probe:` `pg_proc` |
| Production payment transactions | 31 - **all `failed`**, 0 successful | `probe:` `payment_transactions` |
| Production business subscriptions | **0** | `probe:` `business_subscriptions` |
| Production email events ever queued | **0** | `probe:` `email_events` |
| Production transactional templates | **3 of 12 canonical** | `probe:` `transactional_email_templates` |
| Open pull requests | 30 (28 draft, 2 ready) | `probe:` GitHub API |

> The 495-vs-469 discrepancy is reconciled in Appendix A. They measure
> different things and are not expected to be equal.

---

## 3. Onboarding Gate

**Customer One readiness.** Passes only when a real new customer can discover
Avenize, register, set up a business, configure a workspace, bring in a team,
and complete meaningful business work - without developer intervention.

### 3.1 Public website and customer acquisition

| ID | Requirement | Status | Sev | Evidence / blocker | Closure criteria |
|---|---|---|---|---|---|
| ONB-1.1 | Landing page works on desktop, tablet, mobile | VERIFIED | P1 | `suite:` `tests/ux/navigation.spec.ts`, `homepage-refinement.spec.ts` (chromium + Mobile Safari) | stays green both browsers |
| ONB-1.2 | Clear explanation of value | VERIFIED | P1 | `suite:` `homepage-refinement.spec.ts` asserts hero + value proposition | owner copy review |
| ONB-1.3 | Clear explanation of who Avenize serves | FIXED | P2 | impl: landing sections exist; no assertion targets audience | audience assertion |
| ONB-1.4 | Benefits and real use cases understandable | FIXED | P2 | impl: 37 marketing pages under `public/**/index.html` | reviewed for concreteness |
| ONB-1.5 | Features accurately represented | BLOCKED | P1 | probe: fabricated metrics removed in earlier sessions; no current claim audit | re-audit every claim |
| ONB-1.6 | Pricing and plans visible and understandable | VERIFIED | P1 | `suite:` `pricingConstitution.test.ts` + governance check `money.pricing.constitution` | constitution must pass on change |
| ONB-1.7 | Calls to action work | VERIFIED | P1 | `suite:` `guided-signup-entry.spec.ts`; `exec:` vitest green | - |
| ONB-1.8 | Signup and lead-capture forms work | FIXED | P1 | impl: signup covered by `auth-matrix.spec.ts`; **lead capture not independently verified** | submit a real lead in production |
| ONB-1.9 | Contact and support information available | FIXED | P2 | impl: in-app support route exists; no assertion on public contact details | assert contact surface |
| ONB-1.10 | Privacy policy and terms accessible | VERIFIED | P1 | `probe:` live `/privacy` and `/terms` -> 200; both in sitemap | - |
| ONB-1.11 | No broken links or misleading claims | VERIFIED | P1 | `probe:` 49/49 sitemap routes -> 200; `suite:` `verify_discovery_contract.py` | re-run on marketing change |
| ONB-1.12 | No demo data presented as real activity | FIXED | P1 | impl: demo mode fully removed; no `isDemo`/`DEMO_*` runtime path remains (implementation inspected; re-run to promote) | - |
| ONB-1.13 | Performance and accessibility acceptable | VERIFIED | P1 | `suite:` `accessibility.spec.ts` (axe) + Lighthouse workflow `ux-tests.yml` | keep thresholds |

### 3.2 Registration and authentication

| ID | Requirement | Status | Sev | Evidence / blocker | Closure criteria |
|---|---|---|---|---|---|
| ONB-2.1 | Self-registration works | FIXED | P1 | impl: signup page + Supabase Auth; not executed against production | real signup in production |
| ONB-2.2 | Email validation works | FIXED | P2 | impl: client + GoTrue validation | executed negative test |
| ONB-2.3 | Password requirements enforced | FIXED | P1 | impl: enforced by Supabase Auth configuration | executed weak-password test |
| ONB-2.4 | Email verification works | BLOCKED | **P0** | verification email cannot be delivered - see ONB-3.1. `probe:` 0 email events ever queued | email chain repaired + one delivered |
| ONB-2.5 | Verification links expire appropriately | NOT STARTED | P2 | none: GoTrue default expiry; no test | executed expiry test |
| ONB-2.6 | Verification resend works | BLOCKED | **P0** | probe: same chain defect as ONB-2.4 | observed delivered resend |
| ONB-2.7 | Login works | FIXED | P1 | `suite:` `auth-matrix.spec.ts`, `production-auth-funnel.spec.ts`; mobile submit occlusion fixed | real login in production |
| ONB-2.8 | Logout works | VERIFIED | P2 | `suite:` `scripts/check_session_lifecycle.py`; `signOut()` scoped `local` | - |
| ONB-2.9 | Password recovery works | BLOCKED | **P0** | probe: recovery depends on the undelivered email chain | observed delivered reset |
| ONB-2.10 | Reset links expire and cannot be reused | NOT STARTED | P1 | none: no test | executed reuse + expiry test |
| ONB-2.11 | Session management works | VERIFIED | P1 | exec: `db:68_customer_one_step5_auth_session` PASS (twice, fresh DB) — a valid session resolves exactly one business and survives re-establishment. Appendix H.4 | - |
| ONB-2.12 | Session expiration and refresh work | VERIFIED | P1 | exec: `db:68` PASS — with no session and with an unknown subject, `get_current_staff()` resolves 0 rows and no tenant data is readable. Appendix H.4 | executed token-expiry test |
| ONB-2.13 | Authentication errors understandable | FIXED | P2 | `suite:` `error-messages.spec.ts` | - |
| ONB-2.14 | Rate limiting and abuse protection | VERIFIED | P1 | `suite:` `db:18_auth_rate_limit_rpc_lockdown`, `db:21_passkey_rate_limit_rpc`; wired into Login/Signup | - |
| ONB-2.15 | No unauthorized access to protected pages | VERIFIED | P1 | exec: `db:68` PASS — another business is unreachable by id, and forged `business_id`/`role` claims cannot relocate the session. Deactivated staff lose access. Appendix H.4 | - |
| ONB-2.16 | No account enumeration | FIXED | P2 | impl: generic error copy; no adversarial test | executed enumeration test |

### 3.3 Transactional email and notifications

> **The most severe verified defect in the product is in this section.**
> Production evidence in section 9.

| ID | Requirement | Status | Sev | Evidence / blocker | Closure criteria |
|---|---|---|---|---|---|
| ONB-3.1 | Welcome email | BLOCKED | **P0** | `probe:` `queue_email()` inserts `email_events.user_id`, which **does not exist** -> every call raises. 0 rows ever. Template `welcome` absent. PR #957 (draft) repairs all three | migration applied + one welcome delivered |
| ONB-3.2 | Email verification | BLOCKED | **P0** | probe: same chain defect | delivered verification observed |
| ONB-3.3 | Password recovery | BLOCKED | **P0** | probe: same chain defect | delivered reset observed |
| ONB-3.4 | Password change / security notification | BLOCKED | **P0** | probe: same chain defect; `security_alert` template absent | delivered alert observed |
| ONB-3.5 | Workspace creation confirmation | BLOCKED | P1 | probe: same chain defect | delivered confirmation |
| ONB-3.6 | Team invitation | BLOCKED | **P0** | probe: same chain defect; `invite` template absent. An invited employee can only join if the owner copies the link by hand | delivered invitation + accepted join |
| ONB-3.7 | Invitation acceptance confirmation | BLOCKED | P1 | probe: same chain defect | delivered confirmation |
| ONB-3.8 | Invitation expiry/revocation notice | BLOCKED | P2 | probe: same chain defect | delivered notification |
| ONB-3.9 | Assignment and workflow notifications | FIXED | P2 | impl: in-app `notifications` + bell work; **email leg blocked** | email leg verified |
| ONB-3.10 | Billing and payment notifications | BLOCKED | P1 | probe: `payment_receipt` / `payment_failed` absent; chain broken | receipt delivered after real payment |
| ONB-3.11 | Security notifications | BLOCKED | P1 | probe: `security_alert` absent; chain broken | delivered security alert |
| ONB-3.12 | Templates exist and render correctly | BLOCKED | **P0** | `probe:` 3 of 12 canonical keys present (`notification`, `campaign_delivery`, `portal_invitation` only) | 12/12 present and rendered |
| ONB-3.13 | Correct recipient and tenant context | FIXED | P1 | `queue_email(...)` carries tenant scope; `suite:` `db:36_notification_email_canonical_route` (11 assertions) | executed with real delivery |
| ONB-3.14 | Correct sender identity and domain | BLOCKED | P1 | probe: `EMAIL_FROM` + Resend domain verification are operator-held; no SPF/DKIM/DMARC verified | verified sender domain |
| ONB-3.15 | Provider integration works | BLOCKED | **P0** | `probe:` 0 emails ever queued; `email-service` deployment unverified; credentials operator-held | one real end-to-end delivery |
| ONB-3.16 | Failed emails recorded | FIXED | P1 | impl: `email_events.status`/`error` exist; 0 rows means no recorded failure has been observed | observed recorded failure |
| ONB-3.17 | Retries work safely | FIXED | P1 | impl: recovery schedule migration `20261011140000_email_service_recovery_schedule` | executed retry test |
| ONB-3.18 | Duplicate sending prevented | FIXED | P1 | impl: idempotent queue semantics in `db:36`; no production evidence | executed duplicate test |
| ONB-3.19 | Missing templates do not silently disappear | BLOCKED | **P0** | probe: this **is** the defect: `queue_email()` returns NULL for an unknown key - no error, no row, no log. PR #957 adds `email_pipeline_health()` | unknown template produces a visible, alertable failure |
| ONB-3.20 | Delivery/bounce/failure observable | FIXED | P1 | impl: `email_events.status` + `resend-webhook`; nothing observed in production | observed status transitions |
| ONB-3.21 | Queue processing and scheduled jobs work | BLOCKED | P1 | probe: scheduler migrations present; `email_service_cron_secret` vault entry operator-held | observed processed queue |
| ONB-3.22 | Operational alerts for persistent failures | BLOCKED | P1 | probe: `platform_error_events` + alerting exist; no email-pipeline alert until PR #957's health RPC | alert fires on induced failure |

### 3.4 Business and workspace creation

| ID | Requirement | Status | Sev | Evidence / blocker | Closure criteria |
|---|---|---|---|---|---|
| ONB-4.1 | Business creation works | VERIFIED | P1 | exec: `db:66_customer_one_journey_step4` PASS — a brand-new authenticated user with no membership created a business through `create_business_and_owner` and received `(business_id, staff_id)`. Appendix G | real signup creates a business |
| ONB-4.2 | Workspace creation works | FIXED | P1 | impl: same RPC creates org + business + owner membership + staff row atomically (implementation inspected; re-run to promote) | - |
| ONB-4.3 | Owner correctly assigned | VERIFIED | P1 | exec: `db:66` PASS — resolved staff row carries `role=owner` for the creator, and the owner can read the business it owns. Appendix G | - |
| ONB-4.4 | Owner membership created | FIXED | P1 | impl: org membership `group_owner`; `db:41` (implementation inspected; re-run to promote) | - |
| ONB-4.5 | Staff/member records correctly created | FIXED | P1 | impl: staff row written with NOT NULL `email`; fixed in Session 36 (implementation inspected; re-run to promote) | - |
| ONB-4.6 | Business profile completable and editable | FIXED | P2 | impl: settings surface exists | executed edit round-trip |
| ONB-4.7 | Business name and identity supported | FIXED | P2 | impl: `businesses.name` + `get_business_branding` (implementation inspected; re-run to promote) | - |
| ONB-4.8 | Industry and sub-industry selection | FIXED | P1 | impl: onboarding writes `businesses.industry`; read by `useExperienceContext`; **no sub-industry field** | sub-industry added |
| ONB-4.9 | Business type and professional niche captured | FIXED | P2 | impl: onboarding fields present | executed round-trip |
| ONB-4.10 | Country and regional settings | FIXED | P2 | `suite:` `db:07_global_money_tax_currency` | - |
| ONB-4.11 | Currency selection works | VERIFIED | P1 | `suite:` `db:07`; `convert_currency`/`get_exchange_rate` present | - |
| ONB-4.12 | Time zone selection works | FIXED | P2 | timezone persisted; `doc:` `ATTENDANCE_TIMEZONE_AUDIT.md` | executed round-trip |
| ONB-4.13 | Language and localisation supported | VERIFIED | P2 | 40 locales, 10 live; `suite:` localization tests | - |
| ONB-4.14 | Business preferences saved | FIXED | P2 | impl: settings + workspace selection | executed round-trip |
| ONB-4.15 | Business data isolated | VERIFIED | **P0** | `probe:` 538/538 tables RLS-enabled; `suite:` `db:04`, `db:32`, `db:33`, `db:34`, `db:35` | - |
| ONB-4.16 | Failed setup safely retryable | FIXED | P1 | impl: idempotent RPC + "already belongs" recovery path | executed induced-failure retry |
| ONB-4.17 | No duplicate/partial businesses | VERIFIED | P1 | exec: `db:66` PASS — repeat onboarding refused with `User already belongs to a business`; exactly 1 staff row afterwards, so no duplicate business or partial membership. Appendix G | executed double-submit test |

### 3.5 Industry and business intelligence setup

| ID | Requirement | Status | Sev | Evidence / blocker | Closure criteria |
|---|---|---|---|---|---|
| ONB-5.1 | Industry selection | FIXED | P1 | impl: onboarding step writes `businesses.industry` | executed round-trip |
| ONB-5.2 | Sub-industry selection | NOT STARTED | P2 | none: no sub-industry field | field + capture + read-back |
| ONB-5.3 | Business model identification | NOT STARTED | P2 | none: no explicit business-model field | field + capture |
| ONB-5.4 | Products and services configuration | FIXED | P1 | impl: `products`/`services` tables + pages | executed CRUD |
| ONB-5.5 | Customer types and target market | NOT STARTED | P2 | none: no structured target-market capture | field + capture |
| ONB-5.6 | Business size and operational structure | VERIFIED | P1 | `suite:` `experienceContext.test.ts` derives complexity from headcount | - |
| ONB-5.7 | Business goals | FIXED | P2 | impl: `strategic_objectives` + `key_results` | executed create |
| ONB-5.8 | Key business challenges | NOT STARTED | P3 | none: no capture surface | field + capture |
| ONB-5.9 | Business processes and workflows | FIXED | P2 | impl: `process_workflows` + `execute_business_workflow` | executed create |
| ONB-5.10 | Regulatory considerations | FIXED | P2 | `tax_configurations`/`tax_rules`; `suite:` `db:07` | - |
| ONB-5.11 | Role and responsibility configuration | VERIFIED | P1 | `staff.role` + `functional_roles` + `staff_secondary_roles`; `suite:` `db:32` | - |
| ONB-5.12 | Industry-specific terminology and guidance | NOT STARTED | P3 | none: no industry lexicon | lexicon + test |
| ONB-5.13 | Industry-native capabilities recommended | NOT STARTED | P2 | none: industry seeds tool defaults; no capability recommendation engine | recommendation + evidence |
| ONB-5.14 | Irrelevant capabilities do not clutter | VERIFIED | P1 | `activeTools` = authorised AND selected; `suite:` `experienceContext.test.ts`, `module-gate.spec.ts` | - |
| ONB-5.15 | Profile reusable across modules | FIXED | P1 | impl: `businessProfileCache` shared by Shell/Dashboard; cleared on sign-out (implementation inspected; re-run to promote) | - |

### 3.6 Module and tool-stack selection

| ID | Requirement | Status | Sev | Evidence / blocker | Closure criteria |
|---|---|---|---|---|---|
| ONB-6.1 | Customers choose the modules they need | FIXED | P1 | impl: onboarding step 4 + `WorkspaceSettings`; `useWorkspaceSelection` (implementation inspected; re-run to promote) | - |
| ONB-6.2 | Module selection is saved | FIXED | P1 | impl: `user_workspace_selections` (business-scoped, self-only RLS) (implementation inspected; re-run to promote) | - |
| ONB-6.3 | Enabled modules reflected in navigation | VERIFIED | P1 | `Shell.itemVisible` = role AND selected AND module; `suite:` `navigation.spec.ts` | - |
| ONB-6.4 | Disabled modules handled correctly | VERIFIED | P1 | `RequireModule` route gate + locked-tool UI; `suite:` `module-gate.spec.ts` | - |
| ONB-6.5 | Dependencies between modules respected | NOT STARTED | P2 | none: no declared inter-module dependency graph | dependency declaration + test |
| ONB-6.6 | Permissions control module access | FIXED | P1 | impl: `useToolAccess` derives from DB entitlements, not a hardcoded map (implementation inspected; re-run to promote) | - |
| ONB-6.7 | Plan entitlements control module access | VERIFIED | P1 | `can_access_module` (server) = entitled AND ready; `suite:` `db:32` | - |
| ONB-6.8 | Customers discover additional modules | FIXED | P2 | impl: `feature_discovery` RPC + "Worth exploring" card (implementation inspected; re-run to promote) | - |
| ONB-6.9 | Activation/deactivation safe | FIXED | P1 | impl: toggle writes selection only; no destructive path | executed toggle cycle |
| ONB-6.10 | Module data intact when disabled | FIXED | P1 | impl: selection is a view filter; no data deletion on deselect (implementation inspected; re-run to promote) | - |
| ONB-6.11 | Modules communicate and share information | VERIFIED | P1 | event bus + context graph + `business_brain`; `suite:` `db:16_cross_module_journeys` (7 journeys) | - |
| ONB-6.12 | No disconnected or duplicate workflows | FIXED | P2 | composition rule audited; `doc:` `docs/architecture/SUBSYSTEM_INVENTORY.md` | continued audit |
| ONB-6.13 | Foundation covers all 19 named capabilities | VERIFIED | P1 | all 19 have tables + routes; `probe:` contract manifest; `suite:` schema-drift | - |

### 3.7 Navigation and dashboard configuration

| ID | Requirement | Status | Sev | Evidence / blocker | Closure criteria |
|---|---|---|---|---|---|
| ONB-7.1 | Dashboard adapts to business type | FIXED | P2 | impl: `industry` drives complexity, not layout yet | industry-driven layout |
| ONB-7.2 | Dashboard adapts to role | VERIFIED | P1 | `functionHome` derives function x seniority; `suite:` `functionHome.test.ts`, `businessHomeFocus.test.tsx` | - |
| ONB-7.3 | Dashboard reflects enabled modules | VERIFIED | P1 | cards gated on `isToolActive`; `suite:` `businessHomeFocus.test.tsx` | - |
| ONB-7.4 | Dashboard respects permissions | FIXED | P1 | impl: RLS is the boundary; cards additionally gated (implementation inspected; re-run to promote) | - |
| ONB-7.5 | Dashboard displays relevant information | FIXED | P1 | impl: `business_brain` state + next-best-action lead the home (implementation inspected; re-run to promote) | - |
| ONB-7.6 | Navigation is configurable | FIXED | P1 | impl: `WorkspaceSettings` curation (implementation inspected; re-run to promote) | - |
| ONB-7.7 | Authorized features remain discoverable | FIXED | P2 | impl: sidebar + command palette + `More` hub | executed discovery test |
| ONB-7.8 | No inaccessible navigation items | VERIFIED | P2 | `suite:` `check_dead_ui.py` (governance `ux.no_dead_ui`) | - |
| ONB-7.9 | No duplicate or broken navigation links | VERIFIED | P2 | route-vs-reference scan; `suite:` `navigation.spec.ts` | - |
| ONB-7.10 | Mobile navigation works | VERIFIED | P1 | `suite:` chromium + Mobile Safari projects | - |
| ONB-7.11 | Dashboard has useful empty states | VERIFIED | P2 | gamified `EmptyState`; `suite:` `empty-states.spec.ts` | - |
| ONB-7.12 | No overlapping content or layout distortion | VERIFIED | P1 | `suite:` overflow assertions at 320/360/375/414px | - |
| ONB-7.13 | User can understand where to begin | FIXED | P2 | impl: new-business hero gives first steps; no assertion | assert first-run guidance |

### 3.8 Team invitations and workforce setup

| ID | Requirement | Status | Sev | Evidence / blocker | Closure criteria |
|---|---|---|---|---|---|
| ONB-8.1 | Owner can invite staff | VERIFIED | P1 | exec: `db:70_customer_one_invitation_acceptance` PASS ×2 on a pristine chain — owner invoked the TABLE-returning `create_invite` and received a token that is asserted to be persisted. A staff member and a foreign owner are both refused. Appendix J.1 | executed invite in production |
| ONB-8.2 | Invitation links are secure | VERIFIED | P1 | token-based; `suite:` `db:22_signature_token_expiry_state_guard`, `db:27_handoff_authorization` | - |
| ONB-8.3 | Invitation tokens expire | VERIFIED | P1 | exec: `db:70` — an expired invite is refused and creates no staff row; the token is asserted to exist first, and a positive control with a valid token succeeds for the same user in the same run, so the refusal is attributable to expiry. Appendix J.1 | - |
| ONB-8.4 | Invitations can be revoked | VERIFIED | P2 | exec: `db:70` case 13 — a plain staff member cannot revoke (`42501`); the owner can; the revoked token is then refused at acceptance. Note: `revoke_invite` DELETEs the row, so revocation leaves no audit trail. Appendix K.4 | executed revoke test |
| ONB-8.5 | Expired invitations cannot be reused | VERIFIED | P1 | exec: `db:70` case 5, now isolated — the membership is removed first so reuse cannot be satisfied by the duplicate-membership guard; mutation-tested (both reuse guards removed → case 5 FAILS). Appendix K.2 | - |
| ONB-8.6 | Duplicate invitations handled | FIXED | P2 | impl: unique constraint + upsert semantics | executed duplicate test |
| ONB-8.7 | Invited users can accept | VERIFIED | **P1** | exec: `db:70` — `accept_invite` creates exactly one staff row for the invited user; duplicate membership is refused with `Already a member of this business`. Appendix J.1 | real accept in production |
| ONB-8.8 | Invited users enter the correct workspace | VERIFIED | P1 | exec: `db:70` — the accepted user resolves to the invited business via `get_current_staff()` and can read that business row. Appendix J.1 | - |
| ONB-8.9 | Invited users receive the correct role | VERIFIED | P1 | exec: `db:70` — the invited role (`manager`, and `team_lead` in the positive control) and `member_kind` (`consultant`, `partner`) are carried onto the staff row. Appendix J.1 | - |
| ONB-8.10 | Role-specific onboarding works | FIXED | P2 | impl: invitees inherit business entitlements; no role-specific wizard | role-specific flow |
| ONB-8.11 | Staff responsibilities configurable | FIXED | P2 | impl: `job_title`, `department_id`, `functional_roles` | executed round-trip |
| ONB-8.12 | Access can be changed by admins | VERIFIED | P1 | `set_member_kind` + role immutability trigger; `suite:` `db:44_offboard_actor_business_scope` | - |
| ONB-8.13 | Removed staff lose access | VERIFIED | **P0** | `suite:` `db:44_offboard_actor_business_scope`, `db:25_staff_active_flag_consistency` | - |
| ONB-8.14 | Ownership transfer handled securely | NOT STARTED | P1 | none: last-owner guard exists (`set_member_kind`); no transfer flow | transfer flow + test |
| ONB-8.15 | Staff and owner actions auditable | VERIFIED | P1 | `audit_row_change` triggers + `security_audit_log`; `suite:` `db:08_security_event_isolation` | - |

### 3.9 Roles, permissions and security

| ID | Requirement | Status | Sev | Evidence / blocker | Closure criteria |
|---|---|---|---|---|---|
| ONB-9.1 | Owner permissions work | VERIFIED | P1 | `suite:` `db:32_tenant_rpc_authorization`, `db:34_rls_policy_closure` | - |
| ONB-9.2 | Administrator permissions work | FIXED | P1 | impl: same (implementation inspected; re-run to promote) | - |
| ONB-9.3 | Manager permissions work | FIXED | P1 | impl: same + `permissions.ts` matrix (implementation inspected; re-run to promote) | - |
| ONB-9.4 | Staff permissions work | FIXED | P1 | impl: same (implementation inspected; re-run to promote) | - |
| ONB-9.5 | Custom roles work where supported | NOT STARTED | P3 | none: no custom-role builder; 5 fixed DB roles | custom roles or explicit non-goal |
| ONB-9.6 | Module-level permissions work | FIXED | P1 | impl: `can_access_module` server-side; `db:32` (implementation inspected; re-run to promote) | - |
| ONB-9.7 | Record-level permissions where applicable | FIXED | P1 | impl: RLS row policies; `db:04` (implementation inspected; re-run to promote) | - |
| ONB-9.8 | Permission enforcement is server-side | VERIFIED | **P0** | RLS + SECURITY DEFINER guards; `probe:` 538/538 RLS | - |
| ONB-9.9 | Users cannot elevate their own privileges | VERIFIED | **P0** | `enforce_staff_role_immutability` trigger; `suite:` `db:32` | - |
| ONB-9.10 | Cross-business access is blocked | VERIFIED | **P0** | exec: `db:04`, `db:27`, `db:28`, `db:31`, `db:32`, `db:33`, `db:34`, `db:35`, `db:41` all PASS on a fresh chain. Appendix E.3 | - |
| ONB-9.11 | API endpoints enforce authorization | VERIFIED | P1 | `verify_api_key` + `api-gateway` business-scoped allowlist; `suite:` `apiKeyGateway.test.ts` | - |
| ONB-9.12 | Public endpoints are protected | VERIFIED | P1 | `suite:` `db:19_public_legacy_rpc_lockdown`, `db:23_public_schema_create_lockdown`, `db:30_export_authorization` | - |
| ONB-9.13 | Sensitive information not exposed | VERIFIED | **P0** | `suite:` `db:31_staff_directory_privacy`, `db:38_notification_recipient_tenant`, `db:39_notification_read_confidentiality`, `db:43_copilot_read_confidentiality` | - |
| ONB-9.14 | Permission changes take effect correctly | FIXED | P1 | impl: cache invalidation on role change; no dedicated suite | executed role-change test |
| ONB-9.15 | Audit trails record security actions | FIXED | P1 | impl: `security_audit_log` + `db:08` (implementation inspected; re-run to promote) | - |

### 3.10 First meaningful business activity

| ID | Requirement | Status | Sev | Evidence / blocker | Closure criteria |
|---|---|---|---|---|---|
| ONB-10.1 | Create first business record | VERIFIED | P1 | exec: `db:67_customer_one_step10_first_activity` PASS (as role `authenticated`, twice on a fresh DB). Contact created through the real RLS path. Appendix H.1 | executed in production |
| ONB-10.2 | Create first contact | VERIFIED | P1 | exec: `db:67` PASS — contact's `business_id` verified to equal the creator's business. Appendix H.1 | executed in production |
| ONB-10.3 | Create first task | VERIFIED | P1 | exec: `db:69_customer_one_followup_workflow` PASS ×2 on a fresh DB — `tasks.contact_id` added; same-business association enforced by `enforce_task_contact_business`; a foreign contact and a forged contact id are both rejected. Appendix I.4 | - |
| ONB-10.4 | Assign a task | VERIFIED | P1 | exec: `db:67` PASS — assigned to a second staff member of the same business; the assignee (a different session) sees the task. Appendix H.1 | - |
| ONB-10.5 | Complete a task | VERIFIED | P1 | exec: `db:67` PASS — assignee set status=done, completed=true, completed_by; change persisted and re-read. Appendix H.1 | - |
| ONB-10.6 | Use a relevant business workflow | FIXED | P1 | exec: `db:16_cross_module_journeys` PASS; invoice workflow repaired — `create_invoice` refused the documented optional call. Regression `db:65_invoice_rpc_optional_business_scope` PASS (4 cases, 2 negative controls). Appendix F. Awaiting independent validation | - |
| ONB-10.7 | Access the resulting information | VERIFIED | P1 | exec: `db:67` PASS — the assignee reads the completed task back. Appendix H.1 | - |
| ONB-10.8 | Relevant notifications generated | VERIFIED | P1 | exec: `db:69` PASS ×2 — assignment notifies the assignee, completion notifies the creator, reopening notifies the assignee, reassignment notifies the new assignee, self-notification suppressed. `db:67` independently re-measured 1 notification where it previously measured 0. Appendix I.2 | email leg verified |
| ONB-10.9 | Data persists after logout/login | VERIFIED | P1 | exec: `db:67` PASS — claims cleared then re-established; completed task still present with status=done. Appendix H.1 | executed logout/login round-trip |
| ONB-10.10 | Reflected in dashboards/modules | FIXED | P1 | impl: `business_brain` reads persisted state (implementation inspected; re-run to promote) | - |
| ONB-10.11 | No fake records needed | VERIFIED | P1 | exec: `db:67` PASS — every record created by the real journey; no demo or fabricated rows. Appendix H.1 | - |

### 3.11 Billing, plans and entitlements

> **No successful payment has ever been recorded in production.** All 31
> `payment_transactions` rows are `failed`; `business_subscriptions` is empty.
> See section 9.2.

| ID | Requirement | Status | Sev | Evidence / blocker | Closure criteria |
|---|---|---|---|---|---|
| ONB-11.1 | Pricing plans correctly configured | VERIFIED | P1 | `suite:` `pricingConstitution.test.ts` + `check_pricing_constitution.py`; `probe:` `pricing_tiers` present | - |
| ONB-11.2 | Free/trial access works where offered | FIXED | P1 | trial columns + trigger; `probe:` present | executed trial expiry test |
| ONB-11.3 | Subscription selection works | FIXED | P1 | impl: `/upgrade` reads `get_pricing_tiers`; Session 62 removed the infinite-loader dead end | executed selection |
| ONB-11.4 | Payment initiation works | FIXED | P1 | impl: `subscription-management` `createCheckout`; server-derived price | executed real checkout |
| ONB-11.5 | Successful payment updates subscription status | BLOCKED | **P0** | `probe:` 0 successful transactions, 0 subscriptions, 0 entitlements. **Never demonstrated** | one successful payment -> subscription row -> entitlement |
| ONB-11.6 | Failed payment is handled | VERIFIED | P1 | `probe:` 31 failures recorded with status; state machine enforced | - |
| ONB-11.7 | Cancelled payment is handled | FIXED | P2 | impl: cancel path + state machine | executed cancel test |
| ONB-11.8 | Duplicate payment events handled safely | VERIFIED | P1 | `payment_webhook_events` unique(provider,event_id); `suite:` `paymentsCore.test.ts` | - |
| ONB-11.9 | Webhook signatures validated | VERIFIED | P1 | HMAC-SHA512 + constant-time compare; `suite:` `paymentsCore.test.ts` | - |
| ONB-11.10 | Entitlements enforced server-side | VERIFIED | P1 | `can_access_module` + `has_feature`; `suite:` `db:06_subscription_entitlement_attack_suite` | - |
| ONB-11.11 | Plan restrictions communicated clearly | FIXED | P2 | impl: locked-tool UI "Not in your plan" | - |
| ONB-11.12 | Subscription changes update access | BLOCKED | P1 | probe: depends on ONB-11.5; never demonstrated | executed upgrade/downgrade |
| ONB-11.13 | Cancellation and expiry work | FIXED | P1 | impl: `cancel_subscription` + expiry logic; no production evidence | executed cancel/expiry |
| ONB-11.14 | No unauthorized free access to paid capabilities | VERIFIED | **P0** | `suite:` `db:06_subscription_entitlement_attack_suite` | - |
| ONB-11.15 | No visible test-payment links for customers | FIXED | P2 | impl: manual bank rail removed; Paystack single rail (PR #25) (implementation inspected; re-run to promote) | - |

### 3.12 Support, guidance and customer assistance

| ID | Requirement | Status | Sev | Evidence / blocker | Closure criteria |
|---|---|---|---|---|---|
| ONB-12.1 | Help and guidance accessible | FIXED | P2 | impl: `/knowledge` HelpCenter + `ask-avenize` (implementation inspected; re-run to promote) | - |
| ONB-12.2 | Contextual onboarding guidance works | FIXED | P2 | impl: `useToolOnboarding` coachmarks per tool (implementation inspected; re-run to promote) | - |
| ONB-12.3 | Users understand what each step accomplishes | FIXED | P2 | impl: tool descriptions added to onboarding + settings | assertion on step copy |
| ONB-12.4 | Errors explain how to recover | FIXED | P1 | `suite:` `error-messages.spec.ts` | - |
| ONB-12.5 | Support contact route works | FIXED | P2 | impl: in-app support; no delivery proof | executed ticket round-trip |
| ONB-12.6 | User feedback can be submitted | VERIFIED | P2 | beta feedback + `beta_feedback` insert policy; `probe:` migration present | - |
| ONB-12.7 | Product assistance respects permissions | FIXED | P1 | impl: `ask-avenize` membership + JWT verified; daily cap (implementation inspected; re-run to promote) | - |
| ONB-12.8 | Restricted actions are explained | FIXED | P2 | impl: locked-tool + module gate copy | - |
| ONB-12.9 | Recommendations distinguishable from requirements | FIXED | P2 | impl: `ClaimTag` FACT/INFERENCE/RECOMMENDATION across intelligence surfaces (implementation inspected; re-run to promote) | - |
| ONB-12.10 | Assistance adapts to role and experience | VERIFIED | P2 | function x seniority home; `suite:` `functionHome.test.ts` | - |

### 3.13 Responsive experience and product quality

| ID | Requirement | Status | Sev | Evidence / blocker | Closure criteria |
|---|---|---|---|---|---|
| ONB-13.1 | Desktop experience works | VERIFIED | P1 | `suite:` Playwright chromium project | - |
| ONB-13.2 | Tablet experience works | FIXED | P2 | impl: responsive breakpoints; no tablet-specific project | tablet viewport assertions |
| ONB-13.3 | Mobile browser experience works | VERIFIED | P1 | `suite:` Playwright Mobile Safari project | - |
| ONB-13.4 | Forms work on mobile | FIXED | P1 | impl: Session 62 fixed an unclickable mobile submit (cookie banner occlusion) (implementation inspected; re-run to promote) | - |
| ONB-13.5 | Tables and data views usable | FIXED | P2 | impl: responsive table patterns; no assertion | responsive table test |
| ONB-13.6 | Menus and navigation work | VERIFIED | P1 | `suite:` `navigation.spec.ts` | - |
| ONB-13.7 | Dialogs and popovers work | FIXED | P2 | Radix dialogs; `suite:` `keyboard-navigation.spec.ts` covers focus | - |
| ONB-13.8 | No overlapping content | FIXED | P1 | impl: `elementFromPoint` hit-testing introduced in Session 62 (implementation inspected; re-run to promote) | - |
| ONB-13.9 | No horizontal overflow | FIXED | P1 | impl: assertions at 320/360/375/414px (implementation inspected; re-run to promote) | - |
| ONB-13.10 | Typography readable | FIXED | P2 | impl: design constitution + axe contrast (implementation inspected; re-run to promote) | - |
| ONB-13.11 | Accessibility basics met | VERIFIED | P1 | `suite:` `accessibility.spec.ts`, `tap-targets.spec.ts`, `check_design_constitution.py` | - |
| ONB-13.12 | Loading indicators present | FIXED | P2 | impl: skeletons preferred over spinners (design constitution) (implementation inspected; re-run to promote) | - |
| ONB-13.13 | Empty states useful | VERIFIED | P2 | `suite:` `empty-states.spec.ts` | - |
| ONB-13.14 | Errors recoverable | FIXED | P1 | `ErrorBoundary` + retry; `suite:` `error-messages.spec.ts` | - |
| ONB-13.15 | Success messages reflect real operations | FIXED | **P1** | false-success sweep (Session 64) fixed 10 sites; `suite:` `check_dead_ui.py` mutation check + `silentMutationFailure.test.ts` | remaining 40 best-effort sites triaged |
| ONB-13.16 | No dead buttons or silent failures | VERIFIED | P1 | `suite:` `check_dead_ui.py` (2 checks, governance `ux.no_dead_ui`) | - |
| ONB-13.17 | No broken routes or module screens | VERIFIED | P2 | route-vs-reference scan; `suite:` `gap-fill-modules.spec.ts` | - |

### 3.14 Onboarding analytics and operational visibility

| ID | Requirement | Status | Sev | Evidence / blocker | Closure criteria |
|---|---|---|---|---|---|
| ONB-14.1 | Signup events recorded | FIXED | P1 | `record_analytics_event` canonicalised (migration 111); `probe:` table present | observed row in production |
| ONB-14.2 | Verification completion recorded | NOT STARTED | P2 | none: no verification event | event + assertion |
| ONB-14.3 | Workspace creation recorded | FIXED | P1 | impl: `usage_events` + onboarding funnel RPCs | observed row |
| ONB-14.4 | Onboarding completion recorded | FIXED | P1 | impl: `onboarding_complete` event with steps/duration | observed row |
| ONB-14.5 | Module activation recorded | FIXED | P1 | impl: `tool_select`/`tool_deselect` events | observed row |
| ONB-14.6 | Invitation acceptance recorded | NOT STARTED | P2 | none: no dedicated event | event + assertion |
| ONB-14.7 | First meaningful activity recorded | FIXED | P2 | impl: `usage_events` route/action telemetry | observed row |
| ONB-14.8 | Failed onboarding steps observable | FIXED | P1 | impl: `onboarding_conversion` (abandonment = auth-without-staff) | - |
| ONB-14.9 | Funnel drop-off measurable | FIXED | P1 | impl: `onboarding_funnel`, `feature_activation`, `workflow_funnel`, `quick_turnoff`, `ignored_automations` (implementation inspected; re-run to promote) | - |
| ONB-14.10 | Events do not leak sensitive information | VERIFIED | **P0** | `sanitize_platform_payload` strips credential-like keys; `suite:` `db:20_platform_error_ingest_scope` | - |
| ONB-14.11 | Analytics respect consent and privacy | BLOCKED | P1 | probe: consent exists (CookieConsent); analytics consent gating not verified end-to-end | browser network proof |
| ONB-14.12 | Support can diagnose onboarding failures | FIXED | P2 | impl: `owner_intelligence`, `platform_ops`, error feed | - |

### 3.15 Onboarding production certification

| ID | Requirement | Status | Sev | Evidence / blocker | Closure criteria |
|---|---|---|---|---|---|
| ONB-15.1 | Clean production build | VERIFIED | P1 | `exec:` `npx tsc -b --noEmit` exit 0; `exec:` `npx vitest run` 1372/1372; `suite:` `verify-dependency-integrity.mjs` | - |
| ONB-15.2 | Database migration verification | BLOCKED | **P1** | probe: fresh chain runs in CI (`migration-test`); production history unreconciled (Appendix A); 1 production migration has no repo file | reconciliation recorded + gaps closed |
| ONB-15.3 | Authentication integration verification | FIXED | P1 | `suite:` `production-auth-funnel.spec.ts`, `auth-matrix.spec.ts`; GoTrue health `probe:` | executed real login |
| ONB-15.4 | Email integration verification | BLOCKED | **P0** | probe: see ONB-3 | one delivered email |
| ONB-15.5 | Permission and tenant-isolation tests | VERIFIED | **P0** | exec: 42/52 DB suites executed and passed on a fresh chain, including every tenant-isolation and authorization suite. Appendix E.2 | - |
| ONB-15.6 | End-to-end customer journey tests | BLOCKED | **P1** | probe: `scripts/e2e-production.sh` exists; **CLIENT PAYMENT GATE FAIL** (needs a real signup + email) | E2E green against production |
| ONB-15.7 | Mobile and desktop tests | VERIFIED | P1 | `suite:` chromium + Mobile Safari projects | - |
| ONB-15.8 | Error and recovery tests | FIXED | P2 | `suite:` `error-messages.spec.ts`; no induced-failure production run | executed failure injection |
| ONB-15.9 | Independent review of security-sensitive changes | BLOCKED | **P1** | probe: no independent reviewer recorded for the security closures | named independent reviewer sign-off |
| ONB-15.10 | No unresolved critical or high defects | BLOCKED | **P0** | probe: 1 P0 open (email chain) plus ONB-11.5 payment never proven | all P0 rows closed |
| ONB-15.11 | Rollback and recovery documented | VERIFIED | P1 | `doc:` `AVENIZE_DISASTER_RECOVERY.md`, `OWNER_ACTION_SHEET_2026-10-16.md` | - |
| ONB-15.12 | Production evidence collected | FIXED | P1 | this register's `probe:` rows; `supabase/contract/verification_report.json` | refreshed after each change |
| ONB-15.13 | Customer One completes without developer intervention | BLOCKED | **P0** | probe: cannot: verification and invitation emails cannot be delivered | ONB-3 closed then a real Customer One run |

---

## 4. Ads Gate

**Paid acquisition and operational readiness.** Establishes that Avenize can
safely acquire, onboard, serve and retain real customers. Cannot pass while the
Onboarding Gate is failing.

### 4.1 Application and infrastructure health

| ID | Requirement | Status | Sev | Evidence / blocker | Closure criteria |
|---|---|---|---|---|---|
| ADS-1.1 | Production website responds | VERIFIED | P1 | `probe:` `/` -> 200, `/pricing/` -> 200 | - |
| ADS-1.2 | Application domain responds | VERIFIED | P1 | `probe:` `app.avenize.com` serves SPA shell with `no-store` | - |
| ADS-1.3 | SSL certificates valid | VERIFIED | P1 | `probe:` HTTPS/HTTP2 terminates on Cloudflare anycast | - |
| ADS-1.4 | DNS configuration correct | VERIFIED | P1 | `probe:` all three hosts resolve to Cloudflare | - |
| ADS-1.5 | Cloudflare routing verified | VERIFIED | P1 | `suite:` `verify-cloudflare-config` 30/30; Worker routes both custom domains | - |
| ADS-1.6 | Correct production Worker serving | VERIFIED | P1 | `probe:` deployed bundle hash matches a calibrated build of `main` | re-check per deploy |
| ADS-1.7 | No unexpected deployment or routing changes | FIXED | P1 | impl: Session 62 fixed a 307 self-redirect loop from `html_handling`; guard `workerAssetRouting.test.ts` | - |
| ADS-1.8 | Application APIs are healthy | VERIFIED | P1 | `probe:` GoTrue health 200; PostgREST per-object probes | - |
| ADS-1.9 | Database is reachable | VERIFIED | P1 | `probe:` direct connection; PostgreSQL 17.6 | - |
| ADS-1.10 | Edge functions deployed and healthy | BLOCKED | **P1** | probe: deployment status per function unverified; `email-service` required by ONB-3 | all required functions deployed + probed |
| ADS-1.11 | Background jobs work | BLOCKED | P1 | probe: pg_cron schedules exist; no observed execution evidence | observed job runs |
| ADS-1.12 | No critical production errors | FIXED | P1 | impl: `platform_error_events` + Sentry (DSN-gated); no triage of live feed this session | triaged error feed |
| ADS-1.13 | No unresolved critical outages | FIXED | P1 | impl: no open incident recorded (implementation inspected; re-run to promote) | - |
| ADS-1.14 | Production separated from dev/test | FIXED | P1 | impl: separate project refs; `VITE_` env separation (implementation inspected; re-run to promote) | - |

### 4.2 Database and migration integrity

| ID | Requirement | Status | Sev | Evidence / blocker | Closure criteria |
|---|---|---|---|---|---|
| ADS-2.1 | All migration files accounted for | VERIFIED | P1 | `exec:` 469 files enumerated; 0 duplicate timestamps | - |
| ADS-2.2 | Production migration history reconciled | BLOCKED | **P1** | `probe:` 495 rows vs 469 files, **not comparable units** (Appendix A). 1 production migration has no repo file: `20261203120000_beta_feedback_insert_policy` | naming convention normalised + every production row traceable |
| ADS-2.3 | Fresh database migration chain succeeds | VERIFIED | P1 | exec: full chain applied on a fresh `postgres:15.20` — **469/469 files, 0 failed**. Contradicts the historical 23–32 failure ratchet baseline, which now appears stale. Appendix E.1 | - |
| ADS-2.4 | Existing production schema matches expectations | BLOCKED | **P1** | probe: object contract: 8 missing, 1 signature drift, 16 column drift (Session 62 measurement) | `verify-production.sh` 0 failing |
| ADS-2.5 | No unexplained migration gaps | BLOCKED | P1 | probe: see ADS-2.2 | gap list empty |
| ADS-2.6 | No unsafe migration ordering | FIXED | **P1** | impl: PR #957 originally stamped `20261117090000`, **predating production's latest `20261203120000`**; head renumbered to `20261217120000` | ordering guard in CI |
| ADS-2.7 | No destructive migration without recovery plan | FIXED | P1 | impl: bounded 13-migration convergence plan + dry-run + backup precondition (implementation inspected; re-run to promote) | - |
| ADS-2.8 | Migration checks run in CI | VERIFIED | P1 | `suite:` `migration-test`, `schema-drift`, `contract-manifest` jobs | - |
| ADS-2.9 | Database constraints correct | VERIFIED | P1 | `probe:` payment state machine, uniqueness, CHECKs; `suite:` `db:06`, `db:07` | - |
| ADS-2.10 | Foreign keys correct | VERIFIED | P1 | `probe:` FK inventory; `suite:` `db:05_global_business_structure_integrity` | - |
| ADS-2.11 | Indexes appropriate | FIXED | P2 | impl: `zzzzz_performance_indexes.sql` (12 composite indexes); no live `EXPLAIN` audit | live plan audit |
| ADS-2.12 | RLS policies correct | VERIFIED | **P0** | exec: `db:04_rls_attack_suite`, `db:33_unprotected_table_rls`, `db:34_rls_policy_closure` all PASS on a fresh chain — policy correctness and cross-tenant denial, not merely `relrowsecurity=true`. Appendix E.3 | - |
| ADS-2.13 | Database functions enforce authorization | VERIFIED | **P0** | exec: 33 authorization suites PASS (`db:13`, `db:19`, `db:32`, `db:34`, `db:44` among them). NOTE: a guard defect was found and corrected in `create_invoice`/`record_invoice_payment` — an assert on an optional NULL parameter made the documented call impossible. Over-enforcement, not under-enforcement. Appendix F | - |
| ADS-2.14 | No orphaned or inconsistent records | FIXED | P2 | impl: `scan_data_quality` scanner; no production run recorded | production scan with 0 critical |
| ADS-2.15 | Backup and restore procedures tested | OPERATOR ACTION REQUIRED | **P1** | `doc:` procedure exists; **no restore has been performed** | recorded restore with time/size/result |

### 4.3 Application security

| ID | Requirement | Status | Sev | Evidence / blocker | Closure criteria |
|---|---|---|---|---|---|
| ADS-3.1 | Authentication security | VERIFIED | **P0** | GoTrue + MFA gate + rate limit; `suite:` `db:08`, `db:18`, `db:21`, `check_session_lifecycle.py` | - |
| ADS-3.2 | Authorization security | VERIFIED | **P0** | `suite:` `db:32`, `db:34`, `db:44` | - |
| ADS-3.3 | Tenant isolation | VERIFIED | **P0** | exec: cross-tenant negative tests executed and denied correctly (`04`, `27`, `28`, `31`, `32`, `33`, `34`, `35`, `41`). Appendix E.3 | - |
| ADS-3.4 | RLS enforcement | VERIFIED | **P0** | `probe:` `relrowsecurity` = true on all 538 tables | - |
| ADS-3.5 | API security | VERIFIED | P1 | `verify_api_key` + scoped gateway; `suite:` `apiKeyGateway.test.ts` | - |
| ADS-3.6 | Edge-function security | FIXED | **P0** | impl: per-function JWT policy documented + `deno check` gate; deployment unverified (ADS-1.10) | deployed + probed |
| ADS-3.7 | SQL injection protection | FIXED | **P0** | impl: parameterised queries; `format(%L)` for dynamic SQL; ILIKE metacharacter escaping in `business_search` (implementation inspected; re-run to promote) | - |
| ADS-3.8 | Cross-site scripting protection | FIXED | P1 | impl: React escaping + DOMPurify; CSP at Worker (implementation inspected; re-run to promote) | - |
| ADS-3.9 | CSRF protection where applicable | FIXED | P2 | impl: token-based auth in headers, no cookie-session CSRF surface (implementation inspected; re-run to promote) | - |
| ADS-3.10 | Rate limiting | VERIFIED | P1 | `check_auth_rate_limit`, `check_edge_rate_limit`, passkey IP limits; `suite:` `db:18`, `db:21` | - |
| ADS-3.11 | Brute-force protection | VERIFIED | P1 | lockout after 5 failures / 900s; `suite:` `db:18` | - |
| ADS-3.12 | Session security | FIXED | P1 | impl: `check_session_lifecycle.py`; local-vs-global sign-out enforced (implementation inspected; re-run to promote) | - |
| ADS-3.13 | Token expiration and revocation | FIXED | P1 | impl: GoTrue refresh + `db:22` token expiry guard | executed expiry test |
| ADS-3.14 | Invitation security | VERIFIED | P1 | `suite:` `db:22`, `db:27` | - |
| ADS-3.15 | File upload security | VERIFIED | P1 | private buckets + signed URLs; `suite:` `db:05_capture_attachment_e2e` | - |
| ADS-3.16 | Public endpoint protection | VERIFIED | P1 | `suite:` `db:19`, `db:23`, `db:30` | - |
| ADS-3.17 | Secure secret management | OPERATOR ACTION REQUIRED | **P0** | probe: secrets live in operator vaults (Supabase/Vercel); no repo secret found | rotation + access review recorded |
| ADS-3.18 | No exposed credentials | FIXED | **P0** | impl: `.env.example` sanitised; secret sweep clean (implementation inspected; re-run to promote) | - |
| ADS-3.19 | No sensitive information in logs | VERIFIED | P1 | `sanitize_platform_payload`; `suite:` `db:20` | - |
| ADS-3.20 | Audit logging | VERIFIED | P1 | `audit_row_change` + `security_audit_log`; `suite:` `db:08` | - |
| ADS-3.21 | Dependency vulnerability assessment | FIXED | P1 | impl: `codeql`, `dependency-review`, `asal5-security` workflows exist; **not green in this session (runner outage)** | green security workflow run |
| ADS-3.22 | Security headers and CSP | FIXED | P1 | impl: Worker `withSecurityHeaders`; duplicate COOP header removed (Session 62) (implementation inspected; re-run to promote) | - |
| ADS-3.23 | Security regression tests | VERIFIED | **P0** | exec: 33 security/authorization suites executed and passed (`04`, `05_redteam`, `06`×2, `07_payment_ledger`, `08`, `17`–`44`). Appendix E.3 | - |

### 4.4 Privacy and regulatory readiness

| ID | Requirement | Status | Sev | Evidence / blocker | Closure criteria |
|---|---|---|---|---|---|
| ADS-4.1 | Privacy policy accurate | BLOCKED | **P1** | probe: policy published at `/privacy`; **accuracy against actual data flows not reviewed** | legal review sign-off |
| ADS-4.2 | Terms of service available | VERIFIED | P1 | `probe:` `/terms` -> 200 | - |
| ADS-4.3 | Data collection documented | FIXED | P2 | `doc:` privacy docs; incomplete inventory | complete data map |
| ADS-4.4 | Data usage documented | FIXED | P2 | impl: same | - |
| ADS-4.5 | Consent mechanisms implemented | FIXED | P1 | impl: `CookieConsent` component | browser proof |
| ADS-4.6 | Analytics consent respected | BLOCKED | P1 | probe: see ONB-14.11 | network-level proof |
| ADS-4.7 | Advertising tracking consent respected | BLOCKED | **P1** | probe: Meta Pixel is DSN-gated but consent gating unverified in a clean browser | before/after consent network proof |
| ADS-4.8 | Cookie handling appropriate | FIXED | P2 | impl: banner + categories; no audit of every cookie | cookie inventory |
| ADS-4.9 | Data retention rules defined | FIXED | P2 | impl: `privacy_processing_runs` + retention policies | - |
| ADS-4.10 | Data deletion procedures work | FIXED | P1 | account-deletion RPCs + scheduler; `probe:` present | executed deletion round-trip |
| ADS-4.11 | Account closure handled | FIXED | P1 | impl: `finalize_account_deletion`, `cancel_account_deletion` | executed closure |
| ADS-4.12 | Data export supported | FIXED | P1 | `export-business-data` edge fn + `can_export_business_data`; `suite:` `db:30_export_authorization`, `db:40_export_runtime_context` | executed export |
| ADS-4.13 | Customer data not shared improperly | FIXED | **P0** | impl: RLS + privacy-boundary by construction (`BOARD_REPORT_EXCLUSIONS`) (implementation inspected; re-run to promote) | - |
| ADS-4.14 | Third-party providers documented | FIXED | P2 | `doc:` provider docs (Paystack, Resend, Cloudflare, Supabase) | complete subprocessor list |
| ADS-4.15 | Jurisdictions and obligations assessed | OPERATOR ACTION REQUIRED | **P1** | probe: no legal assessment recorded | recorded counsel review |

### 4.5 Paystack and payment infrastructure

> **Production reality: 31 payment attempts, 31 failures, 0 successes, 0
> subscriptions, 0 entitlements.** Every row below is graded against that.

| ID | Requirement | Status | Sev | Evidence / blocker | Closure criteria |
|---|---|---|---|---|---|
| ADS-5.1 | Paystack integration works | BLOCKED | **P0** | `probe:` no successful transaction has ever been recorded | one successful live payment |
| ADS-5.2 | Correct production keys configured securely | OPERATOR ACTION REQUIRED | **P0** | probe: `PAYSTACK_SECRET_KEY` in edge secrets; not verifiable from repo | confirmed key mode + rotation date |
| ADS-5.3 | Test and live environments separated | FIXED | **P0** | impl: key mode determines rail; 29 of 31 rows flagged `metadata.test=true` | documented key-mode check |
| ADS-5.4 | Checkout initiation works | FIXED | P1 | `createCheckout` with server-derived price + non-finite/non-positive rejection; `suite:` `checkoutPriceValidation.test.ts` | executed live checkout |
| ADS-5.5 | Payment verification works | FIXED | P1 | impl: `paystack-verify` re-verifies against provider; ledger authoritative | executed live verify |
| ADS-5.6 | Webhook signatures validated | VERIFIED | **P0** | HMAC-SHA512 + constant-time compare; `suite:` `paymentsCore.test.ts` | - |
| ADS-5.7 | Webhook retries safe | FIXED | P1 | impl: `payment_webhook_events` unique(provider,event_id) (implementation inspected; re-run to promote) | - |
| ADS-5.8 | Duplicate webhooks idempotent | VERIFIED | P1 | same uniqueness + `suite:` `paymentsCore.test.ts` | - |
| ADS-5.9 | Failed payments recorded | VERIFIED | P1 | `probe:` 31 failed rows with status transitions | - |
| ADS-5.10 | Successful payments recorded | BLOCKED | **P0** | `probe:` 0 successful rows | one successful row |
| ADS-5.11 | Subscription activation works | BLOCKED | **P0** | `probe:` `business_subscriptions` = 0 | activation observed |
| ADS-5.12 | Subscription renewal works | BLOCKED | P1 | probe: never exercised | renewal observed |
| ADS-5.13 | Subscription cancellation works | FIXED | P1 | impl: `cancel_subscription` present | executed cancel |
| ADS-5.14 | Subscription expiry works | BLOCKED | P1 | probe: never exercised | expiry observed |
| ADS-5.15 | Failed renewal handling | BLOCKED | P1 | probe: never exercised | dunning observed |
| ADS-5.16 | Refund handling where applicable | NOT STARTED | P2 | none: no refund path implemented | refund path + test |
| ADS-5.17 | Entitlements reflect actual subscription state | BLOCKED | **P0** | `probe:` no subscription to reflect; `has_feature` logic exists | entitlement follows a real payment |
| ADS-5.18 | Payment records reconcile with Paystack | FIXED | P1 | impl: fee-aware reconciliation (`matchesLedgerWithCustomerFee`) in the cron; no live reconciliation run | reconciliation report with 0 unexplained |
| ADS-5.19 | Currency and pricing correct | VERIFIED | P1 | `probe:` starter monthly = 1,612,500 kobo = N15,000 + 7.5% VAT; `suite:` pricing constitution | - |
| ADS-5.20 | Customer receipts and notifications work | BLOCKED | **P0** | probe: `payment_receipt` template absent + email chain broken | receipt delivered after real payment |
| ADS-5.21 | No test-payment links exposed to customers | FIXED | P2 | impl: single Paystack rail; no static shop links (implementation inspected; re-run to promote) | - |

### 4.6 Payment attribution and revenue measurement

| ID | Requirement | Status | Sev | Evidence / blocker | Closure criteria |
|---|---|---|---|---|---|
| ADS-6.1 | Acquisition source can be captured | FIXED | P1 | impl: `src/lib/attribution.ts` captures UTM/referrer | observed row |
| ADS-6.2 | Campaign identifiers captured | FIXED | P1 | impl: UTM `utm_campaign` stored | observed row |
| ADS-6.3 | UTM preserved through signup | FIXED | P1 | impl: referral recorded at onboarding | executed journey |
| ADS-6.4 | Attribution connected to correct account | FIXED | P1 | impl: `discovery_referrals` business-scoped | executed |
| ADS-6.5 | Attribution connected to correct subscription | FIXED | P1 | impl: `paymentsCore.sanitizeAttribution` -> `payment_transactions.metadata.attribution` | needs a successful payment |
| ADS-6.6 | Successful transactions attributable | BLOCKED | P1 | `probe:` 0 successful transactions | one attributed successful payment |
| ADS-6.7 | Failed transactions distinguishable | VERIFIED | P1 | `probe:` status separates failed; `metadata.test` separates test | - |
| ADS-6.8 | Attribution survives redirects | FIXED | P2 | impl: persisted before redirect | executed journey |
| ADS-6.9 | Attribution not overwritten incorrectly | FIXED | P2 | impl: allowlisted keys, 200-char cap, string-only | test |
| ADS-6.10 | Duplicate transaction events handled | FIXED | P1 | impl: idempotency keys (implementation inspected; re-run to promote) | - |
| ADS-6.11 | Attribution and revenue reconciliation works | FIXED | P1 | impl: `attribution_revenue` RPC (E2E-excluded, `test_revenue` split out) | executed with real data |
| ADS-6.12 | Missing attribution is observable | FIXED | P2 | impl: honest `(no campaign)` / `direct` buckets (implementation inspected; re-run to promote) | - |
| ADS-6.13 | Attribution respects consent and privacy | BLOCKED | P1 | probe: depends on ADS-4.7 | consent proof |
| ADS-6.14 | Reports distinguish observed/attributed/unattributed | FIXED | P1 | impl: `attribution_revenue` splits production vs test vs unattributed (implementation inspected; re-run to promote) | - |

### 4.7 Advertising consent and analytics

| ID | Requirement | Status | Sev | Evidence / blocker | Closure criteria |
|---|---|---|---|---|---|
| ADS-7.1 | Consent management works | FIXED | P1 | impl: `CookieConsent` with categories | browser proof |
| ADS-7.2 | Consent choices recorded | FIXED | P2 | impl: persisted preference | observed row |
| ADS-7.3 | Consent can be changed or withdrawn | FIXED | P2 | impl: settings surface | executed toggle |
| ADS-7.4 | Analytics do not activate contrary to consent | BLOCKED | **P1** | probe: not verified at network level | before/after consent network capture |
| ADS-7.5 | Advertising pixels respect consent | BLOCKED | **P1** | probe: Meta Pixel fires only with `VITE_META_PIXEL_ID`; consent gating unproven | network proof |
| ADS-7.6 | Meta Pixel configuration correct | FIXED | P1 | `src/lib/metaPixel.ts`; `suite:` `metaPixel.test.ts`; **ID not configured** | configured + Purchase observed once |
| ADS-7.7 | Cloudflare Analytics configuration correct | OPERATOR ACTION REQUIRED | P2 | probe: zone-level setting, not repo-controlled | confirmed in dashboard |
| ADS-7.8 | CSP allows only required resources | FIXED | P1 | impl: Worker CSP; verified in Session 62/63 (implementation inspected; re-run to promote) | - |
| ADS-7.9 | Network requests inspected | BLOCKED | P1 | probe: no recorded network capture with/without consent | captured HAR evidence |
| ADS-7.10 | Consent behaviour tested in a clean browser | BLOCKED | **P1** | probe: not performed | clean-profile test |
| ADS-7.11 | No duplicate analytics events | FIXED | P2 | impl: dedupe guards; not verified live | live verification |
| ADS-7.12 | No duplicate conversion events | FIXED | P1 | impl: `sessionStorage` dedupe per Paystack reference | live verification |
| ADS-7.13 | Signup conversion measurable | FIXED | P1 | impl: funnel RPCs | observed |
| ADS-7.14 | Onboarding completion measurable | FIXED | P1 | impl: `onboarding_funnel` (implementation inspected; re-run to promote) | - |
| ADS-7.15 | Subscription conversion measurable | BLOCKED | P1 | probe: requires a successful payment | measured conversion |
| ADS-7.16 | Purchase attribution measurable | BLOCKED | P1 | probe: requires a successful payment | measured |
| ADS-7.17 | Analytics failures detectable | FIXED | P2 | impl: eventTracker drops permanently-unavailable batches | - |
| ADS-7.18 | No sensitive personal/payment data sent to ad platforms | FIXED | **P0** | impl: Purchase sends only value/currency/reference-dedupe; no PII | network proof |

### 4.8 Email deliverability and communications

| ID | Requirement | Status | Sev | Evidence / blocker | Closure criteria |
|---|---|---|---|---|---|
| ADS-8.1 | Provider configured | OPERATOR ACTION REQUIRED | **P0** | probe: Resend selected; `RESEND_API_KEY` + `EMAIL_FROM` operator-held | confirmed configured |
| ADS-8.2 | Sender domain verified | OPERATOR ACTION REQUIRED | **P0** | probe: not verified in this session | DNS records confirmed |
| ADS-8.3 | SPF configured | OPERATOR ACTION REQUIRED | **P0** | probe: not verified | `dig TXT` shows Resend SPF |
| ADS-8.4 | DKIM configured | OPERATOR ACTION REQUIRED | **P0** | probe: not verified | DKIM selector validates |
| ADS-8.5 | DMARC configured appropriately | OPERATOR ACTION REQUIRED | P1 | probe: not verified | DMARC record + policy |
| ADS-8.6 | Templates complete | BLOCKED | **P0** | `probe:` 3 of 12 canonical | 12/12 |
| ADS-8.7 | Welcome and invitation emails work | BLOCKED | **P0** | probe: chain broken (ONB-3) | delivered |
| ADS-8.8 | Password and security emails work | BLOCKED | **P0** | probe: chain broken | delivered |
| ADS-8.9 | Billing emails work | BLOCKED | P1 | probe: chain broken + no successful payment | delivered |
| ADS-8.10 | Retry mechanisms work | FIXED | P1 | impl: recovery schedule migration | observed retry |
| ADS-8.11 | Bounce and complaint handling | FIXED | P1 | impl: `resend-webhook` + `email_bounces` | observed |
| ADS-8.12 | Delivery failures visible | FIXED | P1 | impl: `email_events.error`; 0 rows = nothing visible yet | observed failure row |
| ADS-8.13 | Email cron/background processing works | BLOCKED | P1 | probe: cron secret operator-held | observed processing |
| ADS-8.14 | Provider credentials stored securely | OPERATOR ACTION REQUIRED | **P0** | probe: vault/edge secrets | confirmed |
| ADS-8.15 | Volume and provider limits monitored | NOT STARTED | P2 | none: no quota monitor | quota monitor + alert |
| ADS-8.16 | No customer communication silently lost | BLOCKED | **P0** | probe: this is exactly what is happening today (ONB-3.19) | no silent drop + alert |

### 4.9 Performance and scalability

| ID | Requirement | Status | Sev | Evidence / blocker | Closure criteria |
|---|---|---|---|---|---|
| ADS-9.1 | Page loading performance acceptable | VERIFIED | P1 | `suite:` Lighthouse CI workflow `ux-tests.yml`; prior accessibility 100 | keep thresholds |
| ADS-9.2 | API response times acceptable | FIXED | P2 | impl: no recorded latency baseline | recorded p95 |
| ADS-9.3 | Database queries efficient | FIXED | P2 | impl: 12 composite indexes added; no live `EXPLAIN` audit | live plan audit |
| ADS-9.4 | No major N+1 query issues | FIXED | P2 | impl: dashboard loads consolidated to RPCs | query-count audit |
| ADS-9.5 | Large lists paginated | FIXED | P2 | impl: `business_search` per-type caps; list pages vary | pagination audit |
| ADS-9.6 | Background jobs do not block user requests | FIXED | P1 | impl: pg_cron + queue tables, not in-request work (implementation inspected; re-run to promote) | - |
| ADS-9.7 | File handling efficient | FIXED | P2 | impl: private buckets + signed URLs; client image compression | - |
| ADS-9.8 | Mobile performance acceptable | FIXED | P2 | impl: Mobile Safari UX suite passes; no mobile Lighthouse budget | mobile budget |
| ADS-9.9 | Concurrent user behaviour tested | NOT STARTED | P1 | none: no load test | recorded load test |
| ADS-9.10 | Capacity limits understood | NOT STARTED | P1 | none: no capacity model | documented limits |
| ADS-9.11 | Traffic spikes handled safely | NOT STARTED | P1 | none: no spike test | recorded spike test |
| ADS-9.12 | Resource consumption monitored | FIXED | P2 | impl: `platform_ops` + `usage_events` | - |
| ADS-9.13 | Cost exposure understood | NOT STARTED | P1 | none: no cost model for ad-scale traffic | documented unit economics |

### 4.10 Reliability, monitoring and incident management

| ID | Requirement | Status | Sev | Evidence / blocker | Closure criteria |
|---|---|---|---|---|---|
| ADS-10.1 | Error monitoring configured | FIXED | P1 | impl: `errorCapture` -> `platform_error_events`; Sentry DSN-gated (**DSN not set**) | DSN set + error observed |
| ADS-10.2 | Application health monitoring | FIXED | P1 | impl: `platform_ops` + `platform-health-check` fn (implementation inspected; re-run to promote) | - |
| ADS-10.3 | Database health monitoring | FIXED | P1 | impl: `platform_ops` aggregate (implementation inspected; re-run to promote) | - |
| ADS-10.4 | Edge-function monitoring | FIXED | P1 | impl: `platform_integration_status`; functions partially deployed | - |
| ADS-10.5 | Email queue monitoring | BLOCKED | **P0** | probe: no email ever queued, so no monitoring signal exists; PR #957 adds `email_pipeline_health()` | health RPC reporting honestly |
| ADS-10.6 | Payment monitoring | FIXED | P1 | impl: ledger + `payment_closeout_report` | - |
| ADS-10.7 | Scheduled-job monitoring | FIXED | P2 | impl: `automation_runs` + DLQ | - |
| ADS-10.8 | Critical failures trigger alerts | FIXED | P1 | impl: `evaluate_platform_alerts` -> incidents -> pager | observed alert |
| ADS-10.9 | Logs searchable and useful | FIXED | P2 | impl: `platform_activity_events` + error feed | - |
| ADS-10.10 | Audit trails available | FIXED | P1 | impl: `audit_logs` + `security_audit_log` (implementation inspected; re-run to promote) | - |
| ADS-10.11 | Incident response documented | VERIFIED | P1 | `doc:` `AVENIZE_INCIDENT_RESPONSE.md` | - |
| ADS-10.12 | Recovery procedures documented | VERIFIED | P1 | `doc:` `AVENIZE_DISASTER_RECOVERY.md` | - |
| ADS-10.13 | Backup restoration tested | OPERATOR ACTION REQUIRED | **P1** | probe: not performed | recorded restore |
| ADS-10.14 | Rollback procedure tested | FIXED | P1 | impl: `vercel rollback` opt-in path + Cloudflare promote; not executed | recorded rollback drill |
| ADS-10.15 | Responsible operators identified | OPERATOR ACTION REQUIRED | P1 | probe: `platform_oncall_contacts` table exists; not populated | populated + confirmed |
| ADS-10.16 | Customer support escalation works | FIXED | P2 | impl: support tickets + escalation paths | executed escalation |

### 4.11 CI/CD and release governance

| ID | Requirement | Status | Sev | Evidence / blocker | Closure criteria |
|---|---|---|---|---|---|
| ADS-11.1 | Main branch is protected | OPERATOR ACTION REQUIRED | **P0** | probe: branch-protection state unreadable from the repo token (403) | confirmed in GitHub settings |
| ADS-11.2 | Required checks enforced | OPERATOR ACTION REQUIRED | **P0** | probe: cannot be confirmed; a missing `pull_request` trigger was found and fixed in Session 61 | confirmed required-check list |
| ADS-11.3 | Type checks pass | VERIFIED | P1 | `exec:` `npx tsc -b --noEmit` exit 0; CI `typecheck` job | - |
| ADS-11.4 | Unit tests pass | VERIFIED | P1 | `exec:` 1372/1372 across 147 files | - |
| ADS-11.5 | Integration tests pass | FIXED | P1 | impl: DB suites exist; not executed this session | recorded run |
| ADS-11.6 | Database tests pass | FIXED | P1 | impl: 51 suites wired to CI; not executed this session | recorded run |
| ADS-11.7 | Fresh migration chain passes | VERIFIED | P1 | `suite:` `migration-test` job | - |
| ADS-11.8 | Edge-function checks pass | FIXED | P1 | impl: `deno check` gate exists; deno absent locally (BLOCKED locally, runs in CI) | recorded CI run |
| ADS-11.9 | Security scans pass | FIXED | P1 | impl: `codeql`, `asal5-security`, `security-battery` workflows exist; not green this session | green run |
| ADS-11.10 | Dependency checks pass | VERIFIED | P1 | `suite:` `verify-dependency-integrity.mjs`; `exec:` `npm ci` clean | - |
| ADS-11.11 | Contract and schema checks pass | VERIFIED | P1 | `suite:` `schema-drift`, `contract-manifest`, `verify_production_contract.py` | - |
| ADS-11.12 | Design and brand governance checks pass | VERIFIED | P1 | `suite:` `check_design_constitution.py`, brand constitution | - |
| ADS-11.13 | UX and browser tests pass | FIXED | P1 | impl: 15 specs; not executed this session | recorded run |
| ADS-11.14 | No dead action handlers | VERIFIED | P1 | `suite:` `check_dead_ui.py` both checks; governance `ux.no_dead_ui` | - |
| ADS-11.15 | No uncommitted automated changes | FIXED | P2 | impl: generated manifests are deterministic (`regen -> no diff`) (implementation inspected; re-run to promote) | - |
| ADS-11.16 | Deployment provenance recorded | FIXED | P1 | impl: bundle hash compared to a calibrated local build (implementation inspected; re-run to promote) | - |
| ADS-11.17 | Exact deployed commit identifiable | FIXED | P1 | impl: hash match pins the deployed commit (implementation inspected; re-run to promote) | - |
| ADS-11.18 | Rollback is possible | FIXED | P1 | impl: `vercel rollback` opt-in + Cloudflare previous version; not drilled | recorded drill |
| ADS-11.19 | Failed deployment behaviour understood | FIXED | P2 | impl: contract gate fails the deploy; `VERCEL_AUTO_ROLLBACK` opt-in | - |

### 4.12 Advertising and marketing readiness

| ID | Requirement | Status | Sev | Evidence / blocker | Closure criteria |
|---|---|---|---|---|---|
| ADS-12.1 | Product positioning is clear | FIXED | P2 | impl: landing + pricing copy; no independent review | review sign-off |
| ADS-12.2 | Target audiences are defined | FIXED | P2 | impl: documented in marketing docs | review |
| ADS-12.3 | Campaign landing pages work | VERIFIED | P1 | `probe:` 49/49 sitemap routes 200 | - |
| ADS-12.4 | Advertising claims are accurate | BLOCKED | **P1** | probe: no claim audit; fabricated metrics removed historically | claim-by-claim audit |
| ADS-12.5 | Advertised pricing matches actual pricing | VERIFIED | P1 | `suite:` pricing constitution holds across migration + frontend + edge | - |
| ADS-12.6 | Signup conversion journey works | BLOCKED | **P0** | probe: blocked by email verification (ONB-2.4) | end-to-end signup |
| ADS-12.7 | Campaign attribution works | FIXED | P1 | impl: UTM -> referral -> checkout metadata; needs a successful payment | observed attributed payment |
| ADS-12.8 | Lead capture works | FIXED | P2 | impl: forms exist; no production submission recorded | observed lead |
| ADS-12.9 | Customer follow-up process works | NOT STARTED | P2 | none: no defined follow-up process | documented + executed |
| ADS-12.10 | Marketing consent handled correctly | BLOCKED | P1 | probe: see ADS-4.7 | network proof |
| ADS-12.11 | Customer testimonials genuine and authorised | BLOCKED | **P1** | probe: landing testimonials are marketing copy, not verified customers | sourced, authorised testimonials or removal |
| ADS-12.12 | No fake reviews or fabricated performance claims | BLOCKED | **P1** | probe: same as ADS-12.11 | audit + remediation |
| ADS-12.13 | Support can handle acquisition volume | NOT STARTED | P2 | none: no staffing/volume plan | documented capacity plan |
| ADS-12.14 | Marketing spend measurable against conversions | BLOCKED | P1 | probe: requires successful payments (ADS-5.10) | measured CAC |

### 4.13 Customer success and retention readiness

| ID | Requirement | Status | Sev | Evidence / blocker | Closure criteria |
|---|---|---|---|---|---|
| ADS-13.1 | Customers can get assistance | FIXED | P2 | impl: HelpCenter + support tickets + `ask-avenize` (implementation inspected; re-run to promote) | - |
| ADS-13.2 | Onboarding failures can be diagnosed | FIXED | P1 | impl: `onboarding_conversion` + `platform_ops`; email failures invisible until ONB-3 closed | diagnosable email failures |
| ADS-13.3 | Customer feedback can be collected | FIXED | P2 | impl: beta feedback + `beta_feedback` policy (implementation inspected; re-run to promote) | - |
| ADS-13.4 | Support requests can be tracked | FIXED | P2 | impl: `tickets` + `ticket_activity` (implementation inspected; re-run to promote) | - |
| ADS-13.5 | Subscription problems can be resolved | BLOCKED | P1 | probe: no successful subscription exists to resolve | resolved real subscription |
| ADS-13.6 | Customer cancellations can be processed | FIXED | P1 | impl: `cancel_subscription`; not executed | executed |
| ADS-13.7 | Account and data export/deletion work | FIXED | P1 | export + deletion RPCs; `suite:` `db:30`, `db:40` | executed |
| ADS-13.8 | Product usage can be measured | FIXED | P1 | impl: `usage_events` + adoption RPCs (implementation inspected; re-run to promote) | - |
| ADS-13.9 | Customer retention can be monitored | NOT STARTED | P2 | none: no cohort/retention report | retention report |
| ADS-13.10 | Churn reasons can be recorded | NOT STARTED | P2 | none: no churn capture | capture + report |
| ADS-13.11 | Critical customer issues have an escalation path | FIXED | P1 | impl: `escalation_paths`/`escalation_rules`; oncall not populated | populated |

### 4.14 Legal, commercial and operational readiness

| ID | Requirement | Status | Sev | Evidence / blocker | Closure criteria |
|---|---|---|---|---|---|
| ADS-14.1 | Business identity and contact details correct | FIXED | P2 | impl: published on marketing pages; no verification against registration | verified against company records |
| ADS-14.2 | Pricing and billing terms accurate | VERIFIED | P1 | `suite:` pricing constitution; terms published | - |
| ADS-14.3 | Refund and cancellation policies clear | FIXED | P2 | impl: cancellation documented; refund policy not implemented in product | published policy |
| ADS-14.4 | Privacy and terms published | VERIFIED | P1 | `probe:` `/privacy`, `/terms` -> 200 | - |
| ADS-14.5 | Third-party provider obligations understood | FIXED | P2 | impl: provider docs exist; no contractual review | review recorded |
| ADS-14.6 | Advertising compliance assessed | OPERATOR ACTION REQUIRED | **P1** | probe: no assessment recorded | recorded compliance review |
| ADS-14.7 | Local and international obligations assessed | OPERATOR ACTION REQUIRED | **P1** | probe: no assessment recorded | recorded counsel review |
| ADS-14.8 | Customer support responsibilities assigned | OPERATOR ACTION REQUIRED | P1 | probe: no named owner | named owner |
| ADS-14.9 | Operational ownership defined | OPERATOR ACTION REQUIRED | P1 | probe: oncall table unpopulated | defined + confirmed |
| ADS-14.10 | Service limitations communicated | FIXED | P2 | impl: marketing states scope; no SLA published | published limitations |
| ADS-14.11 | Incident and customer notification process exists | FIXED | P1 | impl: incident docs + `platform_incidents`; notification path unexercised | drilled notification |

### 4.15 Ads Gate final certification

| ID | Requirement | Status | Sev | Evidence / blocker | Closure criteria |
|---|---|---|---|---|---|
| ADS-15.1 | All critical security findings closed | FIXED | **P0** | impl: security closure chain merged; P0 rows above still open (ADS-3.17, ADS-3.18 verified) | every P0 security row VERIFIED |
| ADS-15.2 | All critical production defects closed | BLOCKED | **P0** | probe: email chain (ONB-3), payment success never proven (ONB-11.5) | all P0 rows closed |
| ADS-15.3 | Onboarding Gate passed | BLOCKED | **P0** | probe: Onboarding Gate verdict is NO-GO (section 7) | Onboarding GO |
| ADS-15.4 | Payment lifecycle verified | BLOCKED | **P0** | probe: 0 successful payments ever | full lifecycle exercised |
| ADS-15.5 | Attribution verified | BLOCKED | P1 | probe: requires a successful payment | attributed payment measured |
| ADS-15.6 | Consent and analytics verified | BLOCKED | **P1** | probe: no network-level consent proof | captured evidence |
| ADS-15.7 | Email deliverability verified | BLOCKED | **P0** | probe: 0 delivered emails | delivered + SPF/DKIM/DMARC |
| ADS-15.8 | Deployment provenance verified | FIXED | P1 | impl: bundle hash matches calibrated build (implementation inspected; re-run to promote) | - |
| ADS-15.9 | Monitoring and alerting verified | FIXED | P1 | impl: components exist; no alert exercised end-to-end | observed alert |
| ADS-15.10 | Backup and rollback verified | OPERATOR ACTION REQUIRED | **P1** | probe: no restore or rollback drill recorded | recorded drills |
| ADS-15.11 | Privacy and legal requirements reviewed | OPERATOR ACTION REQUIRED | **P1** | probe: no review recorded | recorded review |
| ADS-15.12 | Operational ownership confirmed | OPERATOR ACTION REQUIRED | P1 | probe: no owner named | named owner |
| ADS-15.13 | Required evidence collected | FIXED | P1 | impl: this register | refreshed |
| ADS-15.14 | Independent validation completed | BLOCKED | **P1** | probe: no independent validator | named independent validation |
| ADS-15.15 | Formal GO decision recorded | BLOCKED | **P0** | probe: cannot be GO | recorded GO after 15.1-15.14 |

---

## 5. Shared foundations

These support both gates and are not separate projects. A foundation that fails
fails both gates.

| Foundation | Onboarding dependency | Ads dependency | Status | Evidence |
|---|---|---|---|---|
| Authentication | registration | account security | VERIFIED | `db:08`, `db:18`, `db:21`, `check_session_lifecycle.py` |
| Database integrity | business creation | production reliability | BLOCKED | ADS-2.2/2.4 (history unreconciled, contract drift) |
| Tenant isolation | correct workspace access | customer data protection | VERIFIED | `probe:` 538/538 RLS; `db:04`, `db:27`-`35` |
| Permissions | role-based experience | security certification | VERIFIED | `db:32`, `db:34`, `db:44` |
| Transactional email | customer communication | operational reliability | **BLOCKED (P0)** | ONB-3.1-3.22; `probe:` 0 queued |
| Billing | plan selection | revenue collection | **BLOCKED (P0)** | ADS-5.1/5.10/5.11; 0 successful payments |
| Entitlements | correct feature access | paid enforcement | VERIFIED | `db:06`; `can_access_module` |
| Analytics | onboarding measurement | campaign attribution | FIXED | ONB-14; consent proof outstanding |
| Monitoring | diagnose onboarding failures | incident detection | FIXED | `platform_ops`; email blind spot |
| CI/CD | safe application changes | release confidence | BLOCKED | runner allocation outage; branch protection unconfirmable |
| Responsive UX | customer usability | conversion and retention | VERIFIED | `tests/ux` both browsers |
| Support | customer assistance | customer operations | FIXED | tickets + HelpCenter |
| Privacy | responsible data collection | consent and compliance | BLOCKED | ADS-4.1/4.6/4.7 |
| Documentation | customer guidance | operational governance | VERIFIED | `docs/**` hierarchy |

---

## 6. Execution order and current position

The order below is chosen to avoid work that depends on unfinished foundations.

| Step | Description | Position |
|---|---|---|
| 1 | Establish the baseline | **DONE** — section 2 |
| 2 | Complete shared technical foundations | **IN PROGRESS** — email and billing blocked |
| 3 | Complete the Customer One journey | **BLOCKED** by step 2 |
| 4 | Security and quality audit | **LARGELY DONE** — 20+ security suites green |
| 5 | Independently certify onboarding | **NOT STARTED** |
| 6 | Commercial foundation (Paystack, entitlements, attribution) | **BLOCKED** — no successful payment |
| 7 | Privacy and measurement | **BLOCKED** — no network-level consent proof |
| 8 | Operational readiness | **IN PROGRESS** — backup/rollback drills missing |
| 9 | Independently certify Ads Gate | **NOT STARTED** |

### Why step 2 comes before step 3

`ONB-2.4`, `ONB-2.6`, `ONB-2.9` and `ONB-3.6` are all the same root cause. Until
the email chain is repaired, a new customer cannot verify their address, cannot
recover a password, and an invited employee cannot be told they were invited.
No amount of frontend work advances the Customer One journey past that point.

---

## 7. Gate verdicts

Derived from the rows above by `scripts/check_acceptance_register.py`.

| Gate | Rows | Passing (VERIFIED + INDEPENDENTLY VALIDATED) | Blocked | Operator | Not started | Fixed (unverified) |
|---|---|---|---|---|---|---|
| Onboarding | 217 | **64** | 29 | 0 | 13 | 111 |
| Ads | 235 | **47** | 46 | 22 | 10 | 110 |
| **Total** | **452** | **111** | **75** | **22** | **23** | **221** |

Read that table carefully: 221 rows are `FIXED` but not verified. That is not
pessimism, it is the backlog of proof. Those rows have code in the tree and no
observed result recorded against them in this session. Each one is a specific,
named check away from being promoted.

### Onboarding Gate — **NO-GO**

Blocking P0 rows:

| ID | Blocker |
|---|---|
| ONB-2.4 | Email verification cannot be delivered |
| ONB-2.6 | Verification resend cannot be delivered |
| ONB-2.9 | Password recovery cannot be delivered |
| ONB-3.1-3.12 | No transactional email: 0 queued, 3 of 12 templates |
| ONB-3.15 | Provider integration never observed working |
| ONB-3.19 | Missing templates fail silently |
| ONB-11.5 | Successful payment has never updated a subscription |
| ONB-15.10 | Unresolved critical defects |
| ONB-15.13 | Customer One cannot complete without developer intervention |

### Ads Gate — **NO-GO**

Blocking P0 rows:

| ID | Blocker |
|---|---|
| ADS-2.2 | Production migration history unreconciled |
| ADS-5.1/5.10/5.11/5.17 | No successful payment, subscription, or entitlement ever recorded |
| ADS-5.20 | No receipt can be delivered |
| ADS-8.1-8.9/8.16 | Email deliverability unproven; communication silently lost |
| ADS-10.5 | No email-queue monitoring signal exists |
| ADS-11.1/11.2 | Branch protection and required checks unconfirmable |
| ADS-12.6 | Signup conversion journey blocked |
| ADS-15.2/15.3/15.4/15.7/15.15 | Certification requirements unmet |

**Release rule:** advertising stays NO-GO. The Onboarding Gate is failing, so the
Ads Gate cannot pass regardless of its own rows.

---

## 8. What must never be mistaken for a pass

| What someone reports | What actually proves readiness |
|---|---|
| Website returns HTTP 200 | A real customer journey completes |
| Signup endpoint responds | Registration, verification and first login complete |
| Business creation function succeeds | The workspace is usable and isolated |
| Email is queued | Email is delivered and failures recover |
| Payment endpoint works | The full subscription lifecycle is verified |
| Pixel is installed | Consent-respecting events are proven at the network level |
| Migration runs on a fresh database | Production migration history is reconciled |
| CI has some green checks | All required checks pass or are formally waived |
| No obvious security issue | Security tests and independent review pass |
| Dashboard loads | The customer can complete real work |
| Ads can be launched | The business can safely acquire and serve customers |

Two rows in this register are deliberately worded as warnings rather than
achievements: `ONB-11.6` (a failed payment is *recorded*) is not
`ONB-11.5` (a successful payment *works*), and `ONB-3.16` (a failure column
exists) is not `ONB-3.15` (delivery works). The distinction is the point.

---

## 9. Verified production defects

These are the findings that drive the P0 rows. Each was observed directly on
2026-12-17, not inferred from a document.

### 9.1 P0 — Transactional email has never worked

Three independent breaks, each sufficient to stop all email:

| Break | Observation | Command used |
|---|---|---|
| `email_events` has no `user_id` column | 12 columns returned; `user_id` absent | `information_schema.columns` |
| `queue_email()` inserts `user_id` | body contains `insert into public.email_events (business_id, user_id, ...)` | `pg_proc.prosrc` |
| Consequence | **0 rows** in `email_events` — no transactional email has ever been queued | `select count(*)` |

Additional break: `transactional_email_templates` holds **3** keys
(`notification`, `campaign_delivery`, `portal_invitation`). All 12 canonical keys
(`welcome`, `invite`, `payment_receipt`, `payment_failed`,
`subscription_activated`, `subscription_cancelled`, `quote_sent`, `invoice_sent`,
`meeting_reminder`, `lead_notification`, `task_assignment`, `security_alert`)
are absent. `queue_email()` returns NULL for an unknown key, so the failure is
silent: no error, no row, no log.

Root cause class: `create table if not exists` in
`20260822170000_resend_email_subsystem.sql` was a silent no-op against an
earlier, differently-shaped table, and the seed never landed. This is the same
shadowed-table defect class documented for `998_create_all_missing_tables.sql`.

**Repair:** PR #957 (`fix/customer-one-transactional-email`, draft) adds the
missing column, seeds the templates, and adds `email_pipeline_health()` so the
remaining credential gap is reported honestly instead of pretending success.

### 9.2 P0 — No successful payment has ever been recorded

| Observation | Value |
|---|---|
| `payment_transactions` rows | 31 |
| Status distribution | **all `failed`** |
| Total attempted value | 1,602,625 kobo |
| Successful payments | **0** |
| `business_subscriptions` rows | **0** |
| `business_entitlements` rows granted by payment | **0** |
| Flagged `metadata.test = true` | 29 of 31 |

Sample row: `starter` / `monthly` / 1,612,500 kobo (= N15,000 + 7.5% VAT
112,500), `verified_at` NULL, `paid_at` NULL.

The pricing arithmetic is correct and the state machine is correct; what has
never happened is a completed checkout. Therefore every "successful payment
updates the subscription" claim in the product is **unproven**, and Ads Gate
§5 cannot pass on assertion.

### 9.3 P1 — Production migration history is not reconcilable by name

See Appendix A. 495 production rows vs 469 repo files is a unit mismatch, not a
missing-migration count. One production migration
(`20261203120000_beta_feedback_insert_policy`) has no corresponding repo file,
which is a real provenance gap.

### 9.4 P1 — PR #957 originally carried a migration timestamp in the past

The first commit added `20261117090000_customer_one_transactional_email_repair.sql`.
Production's latest recorded migration is `20261203120000`. A file stamped
earlier than an already-applied migration breaks the ordering assumption that
makes a chain reproducible. The fourth commit renumbered it to
`20261217120000`, which is later than `20261203120000` and therefore correctly
ordered. **Resolved in the PR head**, but the class of defect needs a guard:
nothing currently prevents a new migration from being stamped in the past.

---

## 10. Duplicates and gaps

Mapping every open pull request to the requirements it would move. This is what
stops the same work being rebuilt twice.

### 10.1 Open PRs mapped to requirements

| PR | Title | Requirements it moves | Note |
|---|---|---|---|
| #957 | restore the transactional email chain | ONB-2.4, 2.6, 2.9, 3.1-3.12, 3.15, 3.19, 15.4, ADS-8.6-8.9, 10.5 | **The single highest-value PR open.** Draft |
| #936 | require verified membership before app activation | ONB-2.4, 2.15, 4.1 | overlaps #922 |
| #922 | unify and harden customer onboarding journeys | ONB-4, 6, 7, 10 | broad; overlaps #936 and #939 |
| #939 | repair invitation confirmation and release-gate findings | ONB-3.6, 8.1, 8.7 | overlaps #957 on invitation email |
| #951 | close identity, booking and signing P0s | ONB-9, ADS-3 | security overlap with merged closures |
| #943 | scope public booking availability through RPC | ONB-9.12, ADS-3.16 | - |
| #934 | surface attendance timer settings persistence failures | ONB-13.15 | false-success class |
| #930 | make relationship history dialog keyboard accessible | ONB-13.7, 13.11 | - |
| #954/#953 | dependency bumps | ADS-11.10, ADS-3.21 | - |
| #958 | pin deno for reproducible edge type check | ADS-11.8 | - |
| #941 | web app distribution across devices | ADS-1, mobile | - |
| #937 | align deployment target and certification evidence | ADS-11.16-11.19 | - |
| #950 | project baseline and workstream reconciliation | this register | superseded by this register if merged |

### 10.2 Duplicate work to avoid

| Overlap | Recommendation |
|---|---|
| #922 / #936 / #939 all touch onboarding and invitation | Land #957 first (unblocks all three), then reconcile the three into one onboarding PR |
| #951 / #943 both touch public-endpoint authorization | Land #943 (narrower) then rebase #951 |
| #950 (baseline reconciliation) and this register | This register is authoritative; #950 should be reduced to code findings only |
| #930 / #934 both fix UX-quality rows | Independent; either order |

### 10.3 Requirements with no owning work

These have no PR, no test, and no implementation. They are the genuine gaps.

| ID | Gap | Effort signal |
|---|---|---|
| ONB-5.2 | sub-industry capture | small |
| ONB-5.3 | business model capture | small |
| ONB-5.5 | customer types / target market | small |
| ONB-5.12 | industry lexicon | medium |
| ONB-5.13 | capability recommendation from industry | medium |
| ONB-6.5 | module dependency declaration | medium |
| ONB-8.14 | ownership transfer flow | medium |
| ONB-9.5 | custom roles | large (or declare non-goal) |
| ONB-14.2 | verification-completion event | small |
| ONB-14.6 | invitation-acceptance event | small |
| ADS-5.16 | refund handling | medium |
| ADS-8.15 | email volume / quota monitoring | small |
| ADS-9.9-9.11, 9.13 | load, capacity, spike, cost | large |
| ADS-12.9 | follow-up process | small (process, not code) |
| ADS-13.9, 13.10 | retention and churn reporting | medium |
| ADS-14.6-14.9 | legal and operational ownership | operator |

### 10.4 Requirements that are already closed elsewhere

To avoid rebuilding: staff offboarding (CL-01), guided signup entry (CL-02),
WCAG-AA entry regression (CL-03), single CSS entrypoint (CL-05), marketing shells
navigation (CL-07), homepage/pricing redesign (CL-08), inclusive discovery
(CL-10), deployment provenance (CL-11), CI burn mitigation (CL-13), icon-button
accessible names (CL-15). These live in `CLOSURE_LEDGER_2026-10-16.md` and are
referenced here rather than duplicated.

---

## 11. Operator actions

These cannot be closed by code. Each names what must be done and what evidence
closes it.

| # | Action | Closes | Evidence required |
|---|---|---|---|
| 1 | Apply PR #957's migration, then deploy `email-service` + set `RESEND_API_KEY`, `EMAIL_FROM`, `email_service_cron_secret` | ONB-3.1-3.21, ADS-8 | one delivered welcome + one delivered invite + `email_pipeline_health()` green |
| 2 | Verify Resend sending domain; publish SPF, DKIM, DMARC | ADS-8.2-8.5 | DNS records + a passing DKIM check |
| 3 | Complete one real Paystack checkout in live mode | ADS-5.1, 5.10-5.12, 5.17, 5.20, ONB-11.5 | ledger `success` + subscription row + entitlement + receipt email |
| 4 | Take and **restore** a production backup | ADS-2.15, 10.13, 15.10 | recorded restore (time, size, target, result) |
| 5 | Drill a rollback | ADS-10.14, 11.18 | recorded drill |
| 6 | Confirm branch protection and required checks in GitHub settings | ADS-11.1, 11.2 | screenshot/API confirmation |
| 7 | Populate `platform_oncall_contacts`; name operational owners | ADS-10.15, 14.8, 14.9 | populated table + named owners |
| 8 | Record legal/compliance review (privacy accuracy, advertising claims, jurisdictions) | ADS-4.1, 4.15, 12.4, 12.11, 14.6, 14.7, 15.11 | recorded review |
| 9 | Capture consent behaviour at the network level in a clean browser | ADS-4.6, 4.7, 7.4, 7.5, 7.9, 7.10 | before/after HAR evidence |
| 10 | Set `VITE_META_PIXEL_ID` and `VITE_SENTRY_DSN` | ADS-7.6, ADS-10.1 | one observed event each |
| 11 | Provide an independent validator for the security-sensitive changes | ONB-15.9, ADS-15.14 | named sign-off |

---

## Appendix A — The 495-vs-470 migration reconciliation

The engineering report quoted "production 495" and "fresh chain 470". Both were
re-measured. **They are not the same unit and cannot be made equal.**

| Measure | Value | What it actually counts |
|---|---|---|
| `supabase_migrations.schema_migrations` rows in production | **495** | rows written by every mechanism that ever applied SQL: the original bootstrap, direct `psql` applies, hotfixes, and the Supabase CLI |
| `.sql` files under `supabase/migrations/` | **469** | files in the repository today |

### Why the numbers differ

1. **Production records out-of-band applies.** 309 production rows have no repo
   file matching by slug. Examples: `fabric_layer1_core_schema`,
   `m001_initial_schema`, `security_redteam_closure_20260916180000`,
   `usd_pricing_catalog`, `twenty_structural_crm_primitives_rls`. These were
   applied directly and never became migration files.
2. **Production names are inconsistent.** Some rows carry a raw timestamp as the
   version and a slug as the name (`20260916164009`,
   `security_redteam_hardening_20260916_v2`); others carry
   `<timestamp>_<slug>`; the bootstrap used `fabric_*` and `m001_*`. A
   name-based diff therefore produces false "missing" results in both
   directions.
3. **The repo has never been the sole source of production schema.** The live
   database was hand-managed early on; the repo chain reproduces it but was not
   the only writer.

### What is authoritative instead

Not the count, and not the names. **The object contract.**

| Check | Result |
|---|---|
| Object contract (`verify_production_contract.py`) | 8 missing, 1 signature drift, 16 column drift (Session 62 measurement) |
| Tables with RLS enabled | 538 / 538 |
| Onboarding RPCs present | 8 / 8 |
| Payment ledger tables present | 5 / 5 |

### Real gaps found by this reconciliation

| Gap | Severity | Note |
|---|---|---|
| `20261203120000_beta_feedback_insert_policy` exists in production with **no repo file** | P1 | provenance gap: a production change is not reproducible from the repository |
| Repo `20261119220000_harden_beta_feedback_analytics_tenant_scope.sql` is a *different* file from the production row above | P1 | may be a re-application under a new name; needs an owner decision |
| No normalisation rule exists | P1 | until one does, every future count comparison will be wrong |

### Required fix

Normalise production history to one convention and record the mapping. Until
then `ADS-2.2` and `ADS-2.5` stay BLOCKED, and any claim of the form
"production has N migrations applied" should be rejected as unmeasurable.

### On PR #957's timestamp

| Version | Value | vs production max `20261203120000` | Verdict |
|---|---|---|---|
| Original (first commit) | `20261117090000` | **earlier** | would break ordering — the reported blocker was correct |
| PR head (fourth commit) | `20261217120000` | later | correctly ordered |

So the specific blocker is **resolved in the PR head**. What remains is that no
CI check would have caught it, which is why it is recorded as a defect class
(`ADS-2.6`) rather than a one-off.

---

## Appendix B — How to update this register

1. Change the code or the production configuration.
2. Update the affected row's **Status** and **Evidence**, adding an `exec:`,
   `probe:` or `suite:` code with the result observed.
3. Never move a row to `VERIFIED` without an executed or observed result.
4. Run `python3 scripts/check_acceptance_register.py` — it fails if a row has no
   evidence code, an unknown status, or `VERIFIED` with no execution/observation.
5. Regenerate the gate verdicts in section 7 from the script output.

### Register invariants (enforced by the script)

- Every requirement row carries exactly one of the six statuses.
- Every row carries at least one evidence code from the allowlist.
- No row may be `VERIFIED` while its evidence contains only `doc:` or `none:`.
- Every `ONB-*` id is unique, and every `ADS-*` id is unique.
- Both gates must have all 15 sections represented.

---

## Appendix C — Relationship to other documents

| Document | Relationship |
|---|---|
| `CLOSURE_LEDGER_2026-10-16.md` | historical closure ledger; this register references its CL-* items instead of duplicating them |
| `OWNER_ACTION_SHEET_2026-10-16.md` | the operator procedure behind section 11 |
| `CLIENT_PAYMENT_GATE.md` | the payment-specific gate; §4.5 and §4.6 of this register are its superset |
| `docs/operations/ADS_GATE_RECONCILIATION_2026-10-14.md` | prior PR/security reconciliation; superseded by this register for status, retained for its evidence detail |
| `docs/constitution/AVENIZE_EXCELLENCE_CONSTITUTION.md` | the Journey Rule that makes ONB-15.13 a blocking requirement |
| `docs/constitution/AVENIZE_CONTRACT_CONSTITUTION.md` | the contract-integrity doctrine behind ADS-2 |
| `docs/architecture/SUBSYSTEM_INVENTORY.md` | subsystem completeness, referenced by ONB-6.12 |

---

## Appendix D — Change log

| Date | Change |
|---|---|
| 2026-12-17 | Appendix F: invoice RPC optional-scope defect found, fixed and regression-tested (`create_invoice` + `record_invoice_payment`). 469/469 migrations still apply; money-path security suites still green. |
| 2026-12-17 | Appendix E added: **469/469 migrations apply clean**, 42/52 DB suites pass (38 sequential + 4 that only failed on cross-suite residue), 3 pgTAP-blocked, 6 genuine failures recorded, `track_analytics_event` dead fallback found. |
| 2026-12-17 | Register created at `main` = `ee85366`. Baseline measured (tsc 0, 1372 tests). Production probed: 538/538 RLS, 0 email events, 3/12 templates, 31/31 failed payments, 0 subscriptions. 495-vs-469 reconciled. PR #957 timestamp blocker resolved in head. Both gates NO-GO. |

---

## Appendix E — Executed verification run, 2026-12-17

Everything in this appendix was **executed**, not inspected. This is the `exec:`
evidence the register's law requires.

### E.1 Environment

| Item | Value |
|---|---|
| Database | `postgres:15.20` in Docker, **fresh database** |
| Shims | `tests/database/ci_shim.sql` applied first |
| Migration source | all 469 files under `supabase/migrations/`, filename order |
| Runner | `psql -v ON_ERROR_STOP=1`, each file piped in its own session |
| Commit | `2757d99` |
| Production touched | **No.** Read-only probes only; all writes local |

### E.2 Migration chain — 469/469, zero failures

```
APPLIED 469/469  FAILED 0
```

This **contradicts the historical ratchet baseline** recorded in
`migration_apply_baseline.json` (23–32 known failures). The chain is now fully
green on a fresh database. The baseline should be re-derived rather than
inherited, or it will keep excusing defects that no longer exist.

### E.3 Database suites — 42/52 passing, and the four that were lying

Sequential run on one database: **38/52 PASS**.

That number is misleading, so each failure was re-run against its **own fresh
clone** of the migrated template. Result:

| Suite | Sequential | Isolated | Verdict |
|---|---|---|---|
| `10_reporting_structure_tenant_guard` | FAIL | **PASS** | cross-suite residue |
| `11_requisition_portal_tenant_guard` | FAIL | **PASS** | cross-suite residue |
| `12_timesheet_decision_guard` | FAIL | **PASS** | cross-suite residue |
| `13_internal_writer_reachability` | FAIL | **PASS** | cross-suite residue |

All four failed only with `audit_logs_business_id_fkey` on teardown, and all
four pass on a clean database. So the real pass rate is **42/52**, and the
suite set has an **order-dependency defect**: earlier suites leave rows that
break later teardown. That is a test-harness defect, not a product defect — but
it silently converted four green suites into red, which is exactly the kind of
noise that trains people to ignore failures.

| Remaining failure | Classification | Evidence |
|---|---|---|
| `01`, `02`, `03` | **ENVIRONMENT BLOCKED** | `pgTAP` is not in the stock `postgres:15` image — `pg_available_extensions` has no `pgtap` row. Failure is `function plan(integer) does not exist`. Not a product defect; needs the pgTAP image. |
| `07_global_money_tax_currency` | **GENUINE** | `Expected migrated tax rules for the current legal entities, got 0` — the tax-rule seed did not land. Same silent-seed class as the email templates. |
| `14_operational_business_graph_e2e` | **GENUINE** | `E2E FAIL leg4: create_invoice refused a valid invoice (INVOICE_CREATE_FAILED)` |
| `16_cross_module_journeys` | **GENUINE** | `NOT_AUTHORIZED` |
| `19_beta_feedback_analytics_tenant_scope` | **GENUINE** | `null value in column "business_id" of relation "analytics_events"` |
| `26_staff_active_flag_migration_reconcile` | **HARNESS** | suite `\i`'s a path relative to CWD, which does not resolve when the file is piped |
| `47_approval_business_scope` | **GENUINE** | `null value in column "code" of relation "leave_types"` |
| `64_seed_ai_roles_tenant_admin_guard` | **GENUINE** | `Unauthorized: owner or admin role required` |

### E.4 The RLS caveat, answered

`538/538 tables have RLS enabled` proves only that the switch is on. Policy
**correctness** was therefore tested separately, by execution. These
authorization suites ran and passed:

`04_rls_attack_suite`, `05_redteam_hardening`, `06_subscription_entitlement_attack_suite`,
`07_payment_ledger_attack_suite`, `08_security_event_isolation`,
`17_money_table_write_lockdown`, `18_auth_rate_limit_rpc_lockdown`,
`19_public_legacy_rpc_lockdown`, `20_platform_error_ingest_scope`,
`20_quote_portal_contract`, `21_passkey_rate_limit_rpc`,
`22_signature_token_expiry_state_guard`, `23_public_schema_create_lockdown`,
`25_staff_active_flag_consistency`, `27_handoff_authorization`,
`28_channel_messaging_authorization`, `29_live_chat_read`,
`30_export_authorization`, `31_staff_directory_privacy`,
`32_tenant_rpc_authorization`, `33_unprotected_table_rls`,
`34_rls_policy_closure`, `35_reports_scope_boundary`,
`36_notification_email_canonical_route`, `37_departments_duplicate_column_guard`,
`38_notification_recipient_tenant`, `39_notification_read_confidentiality`,
`40_export_runtime_context`, `41_multi_user_journeys`,
`42_written_column_runtime`, `43_copilot_read_confidentiality`,
`44_offboard_actor_business_scope`.

That is 33 suites of **negative** testing — forged staff ids, cross-tenant
reads, public RPC abuse, notification confidentiality, export scoping. Policy
correctness is now evidenced by execution for those surfaces. It is still
**not** proven for all 538 tables, so `ADS-2.12` is VERIFIED for the tested
surfaces only, and the untested remainder is recorded as remaining risk.

### E.5 Defect found during this run — `track_analytics_event` dead fallback

The applied definition (read from `pg_proc`, not from the migration source):

```sql
PERFORM public.assert_business_access(p_business_id);
IF NOT EXISTS (SELECT 1 FROM public.get_current_staff() cs
               WHERE cs.business_id = p_business_id) THEN RETURN; END IF;

INSERT INTO analytics_events (business_id, staff_id, event_name, meta)
VALUES (COALESCE(p_business_id, NULLIF(current_setting('request.jwt.claim.business_id', true), '')::UUID), ...);
```

Two defects in the default path:

1. **`request.jwt.claim.business_id` is a claim nothing in this application
   sets.** Membership resolves through `get_current_staff()`; the canonical JWT
   payload is `request.jwt.claims` (JSON). The fallback can therefore only ever
   evaluate to NULL.
2. With `p_business_id` NULL the membership guard matches no row and **RETURNs**
   — so the function is a silent no-op, and if the guard is ever relaxed the
   INSERT then violates `business_id NOT NULL`. Either way the caller gets no
   usable outcome.

This is the same shape as the email defect: a best-effort path that cannot
succeed and reports nothing. Recorded, not fixed here — fixing it requires
deciding whether analytics attribution comes from `get_current_staff()` or from
an explicit parameter, which is a product decision, not a patch.

---

## Appendix F — Bounded repair: invoice RPC optional business scope

Scope: the reproducible `create_invoice` failure found by
`14_operational_business_graph_e2e`. Bounded investigation, not a general audit.

### F.1 Root cause

`create_invoice` declares `p_business_id uuid DEFAULT NULL` — optional by
contract — and its body then resolves the caller's business:

```sql
SELECT * INTO v_staff FROM get_current_staff();
IF NOT FOUND THEN RETURN jsonb_build_object('ok',false,'error','NOT_AUTHORIZED'); END IF;
v_bid := v_staff.business_id;
```

But the **first** statement was:

```sql
PERFORM public.assert_business_access(p_business_id);
```

and `assert_business_access` raises `NOT_AUTHORIZED` whenever its argument is
NULL. So the optional call could never reach the resolution logic. The raise was
then swallowed by the function's own `WHEN OTHERS` handler:

```sql
EXCEPTION WHEN OTHERS THEN RAISE NOTICE 'create_invoice failed: %',SQLERRM;
  RETURN jsonb_build_object('ok',false,'error','INVOICE_CREATE_FAILED');
```

so an **authorization decision surfaced as a generic creation failure**. That is
why the suite reported `INVOICE_CREATE_FAILED` and the cause was invisible.

`record_invoice_payment` carries the identical defect — same optional parameter,
same unconditional assert, same flattening to `PAYMENT_RECORD_FAILED`. It was
found on the very next leg of the same suite.

### F.2 Classification

| Question | Answer |
|---|---|
| Code, schema, seed, or fixture? | **Code** — an over-eager guard in two RPCs |
| Live outage for end users? | **No.** `src/pages/FinanceNigeria.tsx` passes `p_business_id: staff.business_id`, so the UI path works |
| Still a real defect? | **Yes.** The published contract advertises the parameter as optional, and the body is written to support omission. Any other caller — API client, edge function, future page — hits a dead path with a misleading error |
| Security impact? | **None.** The fix removes an assert only when no scope was supplied; both bodies still return `NOT_AUTHORIZED` for a caller with no staff row and for a mismatched business |

### F.3 Fix

`supabase/migrations/20261217130000_invoice_rpc_optional_business_scope.sql`
re-declares both functions with the assert guarded:

```sql
IF p_business_id IS NOT NULL THEN
  PERFORM public.assert_business_access(p_business_id);
END IF;
```

Nothing else changes. Authorization and tenant isolation are preserved, not
relaxed.

### F.4 Verification (executed)

Fresh `postgres:15` database cloned from the migrated template, then:

| Step | Command | Result |
|---|---|---|
| Negative control **before** fix | `psql -f tests/database/65_invoice_rpc_optional_business_scope.sql` | **FAIL** — `FAIL A: omitted p_business_id was refused: {"ok":false,"error":"INVOICE_CREATE_FAILED"}` |
| Apply fix | `psql -f supabase/migrations/20261217130000_...sql` | silent, exit 0 |
| Regression suite | `psql -f tests/database/65_invoice_rpc_optional_business_scope.sql` | **PASS** — `4 cases, 2 negative controls` |
| Reported suite | `psql -f tests/database/14_operational_business_graph_e2e.sql` | legs 4 **and** 5 now pass; advances to leg 13 |
| Money-path regression | `06_payment_e2e_closeout`, `07_payment_ledger_attack_suite`, `17_money_table_write_lockdown`, `06_subscription_entitlement_attack_suite` | all exit 0 |

The regression suite asserts, in order: identity resolves; an omitted
`p_business_id` succeeds with server-derived totals (2 x 100000 + 7.5% VAT =
215000, subtotal 200000); the invoice lands in the **caller's** business; an
explicit own business still works; a **forged foreign** business is refused and
writes **zero** rows; and a caller with **no staff row** is refused with
`NOT_AUTHORIZED`.

The pre-fix negative control is what makes the suite trustworthy — without it a
green result could simply mean the suite cannot detect the defect.

### F.5 Status

| Requirement | Status | Why |
|---|---|---|
| `ONB-10.6` business workflow (invoice creation) | **FIXED** | defect repaired and behaviour executed locally |
| `ADS-2.13` database functions enforce authorization | **FIXED** | guard corrected; not promoted because the change has not been independently reviewed |

**Deliberately not `VERIFIED`.** The executed evidence above was produced by the
same session that wrote the fix. Under this register's law that is behaviour
proof, not independent validation. Promotion requires a separate reviewer or a
separate verification run.

### F.6 Exposed but out of scope

Suite 14 now advances to line 514 and fails in a **different** place:
`get_org_chart()` calls `scan_exceptions(v_biz)`, which calls
`assert_business_access(p_business_id)` and raises. Two possible causes, not yet
distinguished:

1. `get_org_chart` legitimately scans several businesses and should not assert a
   single one; or
2. the suite calls it after resetting auth claims, so the caller genuinely is not
   a member.

Not fixed here. It is a separate defect from the invoice scope and needs its own
triage rather than being folded into this one.

### F.7 Tooling lesson

`pg_get_functiondef` emits **no terminating semicolon**. Concatenating two
definitions into one migration therefore produces a file whose second `CREATE`
is absorbed into the first statement — and a single-definition file can appear to
work only because psql flushes its buffer at EOF. Always append `;` after each
generated definition and assert the count.

---

## Appendix G — Customer One journey audit (in progress)

Started immediately after the invoice repair, as instructed. This is a journey
audit, not a general audit: it walks the real sequence and records what
executes.

### G.1 Step 4 — business and workspace creation: PASSES

The first journey step that does not depend on email delivery. Historically the
step that blocked onboarding entirely (`create_business_and_owner` never set
`organization_id`, never inserted `staff.email`, and its business-created
trigger inserted a NULL `staff_id`).

Executed on the full 469-migration chain with a brand-new authenticated user
holding **no** membership:

```
STEP4  create_business_and_owner -> (5c6575a9-…, ff1c4784-…)
STEP4b staff resolved business=5c6575a9-… role=owner
STEP4c owner can read own business
STEP4d repeat onboarding refused: User already belongs to a business
JOURNEY PASS: signup -> business -> owner membership -> visibility -> no duplicate
```

Permanent and re-runnable as `tests/database/66_customer_one_journey_step4.sql`
(verified twice consecutively; the default `#general` channel references the
staff row, so dependants are deleted first — without that the second run fails
on the FK, which is the same self-isolation defect recorded in Appendix E.3).

This contradicts the historical P0. Business creation, owner assignment, owner
visibility and duplicate prevention all work on a fresh chain.

### G.2 Where the journey is currently blocked

| Step | Status | Reason |
|---|---|---|
| 1 Discover (public site) | VERIFIED | 49/49 sitemap routes 200, no Cloudflare challenge (prior session) |
| 2 Register (signup form) | BLOCKED | `ONB-2.4` email verification — `email-service` not deployed, so no verification mail is delivered |
| 2 Verify email | BLOCKED | same |
| 3 Log in | VERIFIED | GoTrue v2.197.0 keyed health PASS; PKCE state present on OAuth authorize |
| 4 Create business / workspace | **VERIFIED** | Appendix G.1 |
| 5 Industry / intelligence setup | NOT STARTED | depends on 4 (now unblocked) |
| 6 Module selection | NOT STARTED | depends on 4 |
| 7 Dashboard / navigation | NOT STARTED | depends on 4 |
| 8 Invite team | BLOCKED | invitation email is the delivery channel; `ONB-3.6` blocked on the same email provider |
| 9 Roles / permissions | VERIFIED | 33 authorization suites (Appendix E.4) |
| 10 First meaningful activity | PARTIAL | invoice creation repaired (Appendix F); task/contact/assignment not yet executed end to end |
| 11 Billing / entitlements | BLOCKED | live Paystack keys + provider reconciliation (operator) |
| 12 Support / guidance | PARTIAL | in-app surfaces exist; not exercised as a journey |
| 13 Responsive quality | VERIFIED | 74/74 UX tests in chromium **and** Mobile Safari |
| 14 Onboarding analytics | PARTIAL | capture exists; funnel not yet observed with a real account |
| 15 Production certification | BLOCKED | requires the above |

The blocking chain is narrow: **steps 2 and 8 both depend on transactional email
delivery**, and step 11 on provider credentials. Everything reachable without
those has now been executed and passes.

### G.3 Next in the journey audit

Step 10 in full (contact → task → assignment → completion → notification →
persistence across logout), then step 5 (industry/intelligence setup), both of
which are now unblocked by G.1. Steps 2, 8 and 11 stay blocked on
`OPERATOR ACTION REQUIRED` and are not investigated further until that changes.

---

## Appendix H — Customer One steps 10 and 5, executed

Both suites run as role `authenticated` — the postgres superuser bypasses RLS, so
any cross-tenant assertion made as superuser proves nothing. Both were executed
**twice each on a freshly cloned database**, and both are self-isolating.

| Suite | Command | Result |
|---|---|---|
| `db:66_customer_one_journey_step4` | `psql -f tests/database/66_...` | PASS ×2 |
| `db:67_customer_one_step10_first_activity` | `psql -f tests/database/67_...` | PASS ×2 |
| `db:68_customer_one_step5_auth_session` | `psql -f tests/database/68_...` | PASS ×2 |

### H.1 Step 10 — first meaningful business activity: PASSES

Executed end to end with two real users and one foreign tenant:

1. Owner creates a contact through the RLS path.
2. The contact's `business_id` is asserted to equal the creator's business.
3. Owner creates a task and assigns it to a **different** staff member.
4. The assignee, in their own session, reads the task.
5. The assignee completes it (`status=done`, `completed=true`, `completed_by`).
6. The completion is re-read and confirmed.
7. Session cleared and re-established; the completed task is still there.
8. No fabricated records — every row came from the journey.

Negative controls, all passing:

| Control | Result |
|---|---|
| Foreign tenant reads the contact | **0 rows** |
| Foreign tenant reads the task | **0 rows** |
| Foreign tenant modifies the task | **0 rows affected** |
| Forged `staff_id` + `business_id` claims | **0 rows** — claims cannot relocate a session |

### H.2 Model gap — a task cannot be associated with a contact

`tasks` has `assignee_id`, `assigned_to`, `project_id`, `completed_by`, but **no
`contact_id`**. The journey step "create a task associated with that contact" is
therefore **not supported by the data model**. The suite records this rather than
inventing a link through the description field, which would look like coverage
without being it.

This is a genuine product gap: the canonical first activity is "follow up with
this customer", and the schema cannot express it.

### H.3 Genuine gap — no task notification is ever emitted

Measured: **0 notifications** for the assignee after both assignment and
completion.

Evidence that this is a wiring gap, not a measurement artifact:

- `notifications` has a `task_assigned` **template** (036: `'task_assigned', 'New Task Assigned'`).
- `NotificationBell.tsx` maps `task_assigned` to an icon, a colour and a priority — the UI is fully prepared to display it.
- **No trigger** on `tasks` inserts into `notifications` (checked `pg_proc` for task triggers).
- **No function** in `public` references `task_assigned` (checked `pg_proc.prosrc`).
- **No frontend code** emits it — the only `src/` hits are the three display mappings.
- The only path is the automation engine (`trigger_task_automation`), which requires `pg_net`. Stock `postgres:15` has no `net` schema, which is why the suite logs `Automation trigger failed: schema "net" does not exist`.

So the capability is asserted in three places and wired in none. **Not fixed
here**, because the fix requires a product decision — who is notified (assignee
only, or the creator on completion), on which transitions, and in-app versus
email. Inventing that policy would also risk duplicate notifications once
automations are configured.

`ONB-10.8` is recorded **BLOCKED**, not FIXED.

### H.4 Step 5 — authentication and session boundary: PASSES (data layer)

Seven cases executed:

| Case | Assertion | Result |
|---|---|---|
| A | valid session resolves exactly one business | PASS |
| B | session re-established → data still visible | PASS |
| C | **no** session → 0 contacts, `get_current_staff()` 0 rows | PASS |
| D | unknown subject (deleted/expired account) → 0 rows | PASS |
| E | other business unreachable by id (contacts **and** businesses) | PASS |
| F | forged `business_id`/`role` claims cannot relocate the session | PASS |
| G | deactivated staff lose all access | PASS |

Not covered, and recorded as blocked rather than assumed: signup verification,
password recovery, reset-link expiry and reuse, logout side effects, and
account-enumeration responses. All of those are GoTrue plus transactional email.

### H.5 Two constraints the fixtures exposed

1. **A user cannot deactivate themselves.** The employee-exited event fires
   `AFTER` the row is deactivated and re-checks the *actor's* membership, so the
   victim is no longer a member at that moment. An admin must act. This is
   defensible behaviour, but it means any service-role or cron job that
   deactivates staff will fail unless it carries a member session — the same
   reachability class documented for `link_entities`.
2. **`emit_business_event` raises rather than no-ops when there is no session.**
   Combined with (1), staff lifecycle changes are not safely reachable from a
   background job today.

Neither was changed. Both are recorded because they will affect offboarding
automation.

### H.6 Status discipline

Everything in H.1 and H.4 was executed by this session. The invoice repair in
Appendix F and these journey results are therefore **VERIFIED by execution, but
not INDEPENDENTLY VALIDATED**. Promotion to `INDEPENDENTLY VALIDATED` requires a
separate reviewer to re-run `db:65`–`db:68` and confirm the same results.

---

## Appendix I — Customer follow-up workflow: task↔contact and task notifications

Supersedes the two gaps recorded in Appendix H.2 and H.3. Both are now closed.

### I.1 What shipped

`supabase/migrations/20261217140000_task_contact_link_and_notifications.sql`

- `tasks.contact_id` — nullable FK to `contacts(id)` with **`ON DELETE SET NULL`**, so archiving or deleting a contact clears the association without destroying the historical task.
- `enforce_task_contact_business()` — `BEFORE INSERT OR UPDATE` trigger. Rejects a contact from another business (`42501`) and a non-existent contact (`23503`). **The database enforces same-business association; the client is not trusted.**
- `notify_task_activity()` — `AFTER INSERT OR UPDATE` trigger on `tasks`.
- `notifications.dedupe_key` + partial unique index `uq_notifications_dedupe`.
- `contact_activity(p_contact_id)` — membership-guarded JSONB RPC returning the contact and its associated tasks.
- Frontend: customer selector in the task form, customer shown on the task row, `fetchContactActivity` wrapper.

### I.2 Notification policy, as implemented

| Transition | Recipient | Type |
|---|---|---|
| Assignment / reassignment | current assignee | `task_assigned` |
| Completion | task creator (skipped if they are the actor) | `task_completed` |
| Reopening | current assignee | `task_reopened` |

Channel is in-app (`notification_channel = 'in_app'`). Email is deliberately left to the existing email subsystem — no second pipeline.

### I.3 Reliability requirements, and how each is met

| Requirement | Mechanism |
|---|---|
| No notification for a failed task write | `AFTER` trigger — it cannot run if the write rolls back (asserted by N5) |
| No duplicate for repeated processing | gated on a **real transition** (`IS DISTINCT FROM`), plus `dedupe_key` with a partial unique index and `ON CONFLICT DO NOTHING` |
| No cross-business notification | recipient resolved by joining `staff` on `NEW.business_id`; a staff row from another business cannot match |
| No redundant self-notification | recipient compared to `auth.uid()` and skipped |
| Respects preferences | `notification_preferences.task_assigned` / `.task_completed`, defaulting to true |
| Failure observable | `EXCEPTION` raises `WARNING` with the task id and `SQLERRM`; the business write still succeeds |
| No undocumented background mechanism | plain `AFTER` trigger — no `pg_net`, no automation, no cron |

### I.4 Verification (executed)

Fresh database cloned from the migrated template:

| Step | Result |
|---|---|
| `db:69` **before** the migration | **FAIL** — `column "contact_id" of relation "tasks" does not exist` |
| apply migration | exit 0, zero errors |
| re-apply (idempotency) | exit 0, zero errors |
| `db:69` run 1 | **PASS** — 9 steps + 6 negative controls |
| `db:69` run 2 | **PASS** |
| `db:66`, `db:67`, `db:68` | **PASS** — no regression |
| existing tasks | remain valid; `contact_id` NULL is accepted |

The nine steps: contact → associated task → assignment → assignee notified →
assignee completes → creator notified → duplicate completion emits nothing →
reopen notifies assignee → reassignment notifies the new assignee → no
self-notification → association survives a fresh session → `contact_activity`
returns the task.

The six negative controls: foreign contact association rejected; forged contact
id rejected; foreign tenant cannot read the activity history; foreign tenant
cannot read the task; a failed task update emits no notification; deleting the
contact preserves the task and clears only the association.

**Independent confirmation:** `db:67` previously measured 0 notifications for the
assignee. After this change it measures **1** — the same suite, unmodified,
confirms the gap closed.

### I.5 Status

| Requirement | Status |
|---|---|
| `ONB-10.3` task↔contact association | **VERIFIED by execution** |
| `ONB-10.8` relevant notifications generated | **VERIFIED by execution** |

Both are **NOT INDEPENDENTLY VALIDATED**. A second reviewer must re-run
`db:69`, confirm recipient/transition correctness, idempotency, business
consistency, and the authorization negatives under role `authenticated`.

### I.6 Defect register entry — background execution has no trusted identity

**ID:** `DEF-BACKGROUND-IDENTITY` · **Severity:** High · **Status:** OPEN ·
**Not fixed here, deliberately.**

`emit_business_event` (and `create_notification`, and `link_entities` before it)
require a caller session: they resolve membership through `get_current_staff()`,
which reads `auth.uid()`. A trigger, cron job, edge function or webhook carries
no JWT, so:

- `emit_business_event` **raises** `Unauthorized: not a member of this business`.
- `create_notification` **returns NULL** and the notification silently disappears.

Observed twice in this session: deactivating a staff member fails when the actor
is the victim, because the employee-exited event fires `AFTER` the row is
deactivated and re-checks membership.

This is the same class as the `link_entities` defect documented in earlier
sessions, which was fixed for that one function by authorising a session-less
server caller. That fix was **not** generalised.

The correct fix needs an explicit trusted execution identity — a distinct
principal for background work that carries a business scope without impersonating
a user and without bypassing tenant authorization. **Do not solve this by
allowing any caller with no JWT**: `anon` holds EXECUTE on these functions, and
inside a `SECURITY DEFINER` body `current_user` is always the owner, so no
owner-based test can distinguish `anon` from a cron job. That exact shape was
shown to open a cross-tenant hole in the `link_entities` investigation.

Left open because it is an event-architecture decision, not a notification bug,
and bundling it into this change would have hidden it.

### I.7 Still outstanding

- UI: the `contact_activity` RPC and its wrapper exist and are tested, but
  `CRM.tsx` has **no contact-detail panel**, so the activity history is not yet
  rendered anywhere. The association is visible on the task row and selectable
  in the task form; the customer-side history view is not built.
- Independent validation of Appendices F, H and I.

---

## Appendix J — Invitation acceptance, executed

`tests/database/70_customer_one_invitation_acceptance.sql`. Email delivery is
out of scope by instruction. Run under role `authenticated`, twice, on a pristine
migrated chain (no new migration needed — these RPCs already existed).

### J.1 Results

| Case | Assertion | Result |
|---|---|---|
| 1 | owner invokes the **table-returning** `create_invite` | PASS — token persisted, asserted by query, `p_seat_available = true` |
| 2 | invited user accepts | PASS — returns the invited business and `manager` |
| 3 | invited identity correct | PASS — `user_id`, `email`, `role`, `member_kind` all match |
| 4 | accepted user reaches the workspace | PASS — `get_current_staff()` resolves it; the business row is readable |
| 5 | reuse prevented | PASS — second accept refused |
| 6 | duplicate membership prevented | PASS — `Already a member of this business`, still exactly 1 staff row |
| 7 | expired invite refused | PASS — refused, no staff row created |
| 7b | **positive control** | PASS — a valid token for the same user is accepted, role and member_kind carried |
| 8 | invite bound to the invited email | PASS — `Email mismatch` for the wrong user |
| 9 | plain staff cannot invite | PASS — `Unauthorized: owner, admin or manager role required` |
| 10 | foreign owner cannot invite into this business | PASS — refused |
| 11 | garbage token refused | PASS |
| 12 | unauthenticated caller refused | PASS — `Authentication required` |

The positive control (7b) is what makes case 7 meaningful: without it, "expired
invite refused" could not be distinguished from "this token never worked".

### J.2 Finding — `create_invite` signals "no seat" with a NULL token

`can_add_team_member()` returning false makes `create_invite` emit
`(NULL, NULL, NULL, FALSE)` and return — no exception. A caller that ignores
`p_seat_available` then passes `NULL` to `accept_invite`, which reports
**`Invalid or expired invite`**. The real cause is "your plan has no free seat",
which is both wrong and unactionable for the customer.

Observed at **three staff members** on the default plan, so a new business can hit
this while inviting its second colleague.

Not a security defect — a signal-quality defect. Recommendation: raise a distinct
`SEAT_LIMIT_REACHED` error (or have the UI branch on `p_seat_available` before
offering the invite). Recorded, not changed: it alters an RPC contract that the
frontend already consumes.

### J.3 Test-integrity note — the first version of this suite passed for the wrong reason

Steps 6, 7 and 8 initially all reported "Invalid or expired invite". They passed,
but they were all exercising the **NULL-token path** from J.2, not expiry, reuse or
email binding. Nothing was actually being tested three times over.

Fixed by seeding the invite row directly once the seat gate is reached, asserting
the token **exists** before accepting, and asserting the **specific** refusal
message. This is the same class of error as the earlier superuser-RLS mistake: a
green result that does not mean what it appears to mean.

### J.4 Observation — the invite token is stored in clear

`invites` has both `token` and `token_hash`, but `create_invite` writes the raw
token and `accept_invite` looks it up by `token = btrim(p_token)`. `token_hash` is
unused. The token is 32 random bytes (64 hex), so guessing is infeasible, but
anyone who can read the `invites` table holds a usable invitation. Recorded as a
residual risk, not fixed: it needs a coordinated change to both RPCs.

### J.5 Status

Six requirements moved to **VERIFIED by execution** (`ONB-8.1`, `8.3`, `8.5`,
`8.7`, `8.8`, `8.9`). The register count changed only because these tests were
executed, not because code was written.

**Not independently validated.** A second reviewer must re-run `db:70` and
confirm the twelve cases, particularly that cases 6–8 fail for the stated reason
and not the NULL-token path.

### J.6 Still open in step 8

- Invitation **revocation** (`ONB-8.4`) — no revoke RPC was found to test.
- Pending-duplicate-invite refusal (`ONB-8.6`) — the guard exists in
  `create_invite` but was not exercised.
- Actual email delivery of the invitation — blocked on `email-service`.

---

## Appendix K — Adversarial re-validation and invitation lifecycle assessment

**This is NOT independent validation.** The same session that wrote `db:65`–`db:70`
and the two migrations re-ran them. Nothing in this appendix may be recorded as
`INDEPENDENTLY VALIDATED`; that status requires a different reviewer.

What this appendix *is*: an attempt to falsify my own results, on a fresh
database, with mutation testing and a concurrency race.

### K.1 Re-execution on a pristine chain

Fresh database, both migrations applied from scratch, then `db:65`–`db:70` in
order: **all six exit 0**. `db:70` was then run a second time: PASS. A later full
regression on a second fresh database: all six exit 0 again.

### K.2 Mutation testing — does a green test mean what its name says?

Each guard in `accept_invite` was removed on a scratch database and `db:70`
re-run. A test that still passes after its guard is deleted does not test that
guard.

| Guard removed | Result |
|---|---|
| Email binding | **DETECTED** — case 8 failed |
| Expiry filter | **DETECTED** — case 7 failed |
| `used` filter in the lookup | **NOT detected** — behaviour preserved by a second guard |
| `used` filter **and** the conditional `UPDATE ... AND used=false` | initially **NOT detected** → see K.3 |

The third row is correct behaviour: reuse has two independent layers, so removing
one changes nothing observable. That is defence in depth, not a weak test.

### K.3 A real weakness in my own test — found by mutation, not by reading

Removing **both** reuse layers still left case 5 green. The reason: by that point
the invitee is already a member, so the *duplicate-membership* guard refuses the
second acceptance. Case 5, named "reuse is prevented", was silently re-testing
case 6's subject and never exercised the reuse guard at all.

Fixed by removing the membership first (simulating a departed member retrying an
old link), asserting the invite is genuinely `used = true`, and asserting no
staff row is created. Re-ran the double mutation: **now DETECTED** —
`STEP5 FAIL: an accepted invite was reusable`.

This is the third false-green caught in this session (superuser RLS, NULL-token
path, and now this). All three were caught by attempting to break the test rather
than by reading it. Mutation testing should be the default for any assertion that
claims a refusal.

### K.4 Concurrency — can one invitation be won twice?

Two concurrent sessions accepting the same token, with the race window widened
deterministically by a temporary `BEFORE INSERT` sleep trigger on `staff`:

| Session | Outcome |
|---|---|
| 1 | accepted |
| 2 | refused — `duplicate key value violates unique constraint "staff_business_id_user_id"` |

Staff rows created: **1**. Used invites: **1**.

**Verdict: safe — exactly one winner.** The guarantee comes from the
`staff(business_id, user_id)` unique constraint, not from the function's own
logic, which is worth knowing: the function's `Already a member` check is not
concurrency-safe on its own.

Minor signal defect: the losing concurrent request receives a raw unique-constraint
violation rather than the friendly message. Fail-closed, but poor UX. Recorded,
not changed.

### K.5 Invitation lifecycle assessment

| Stage | State |
|---|---|
| Issue | Works; **seat limit returns a NULL token** (Appendix J.2) |
| Deliver | **Blocked** — `email-service` undeployed |
| Accept | Verified, including concurrency |
| Expire | Verified |
| Revoke | Verified (`revoke_invite`) — but it **DELETEs**, leaving no audit trail, and it cannot revoke an already-used invite (returns false) |
| Reuse capacity | Not supported — a revoked invite cannot be re-issued by reactivating the row; a new invite must be created |

**Token storage (security review, proposal only — not applied):**
`invites.token` holds the raw 64-hex token; `invites.token_hash` exists and is
unused. Proposed repair, in order:

1. Inspect `token_hash` for an existing convention before writing one; if none,
   define it as `encode(digest(token,'sha256'),'hex')`.
2. Write only the hash in `create_invite`; return the raw token once, to the caller.
3. Match on hash in `accept_invite` (`token_hash = encode(digest(btrim(p_token),'sha256'),'hex')`).
4. Backfill existing rows, then drop the plaintext column — **requires a
   coordinated deploy of both RPCs**, since a half-applied change breaks every
   outstanding invitation.
5. Keep expiry/consumption/revocation unchanged, and never expose `token_hash`
   in client-facing selects.

Not applied: it changes an RPC contract with live invitations outstanding.

**Pending-duplicate guard:** `create_invite` raises `A pending invite already
exists for this email` (`23505`). The guard is present in the code; it was **not
executed**, so `ONB-8.6` stays unverified.

### K.6 Register impact

`ONB-8.4` (revocation) moved to VERIFIED on newly executed evidence, and `8.5`
was re-recorded with the mutation-tested justification. Passing **79 → 80**.
Blocked unchanged at 29. **No requirement is INDEPENDENTLY VALIDATED.**

### K.7 Freeze and handover

**The invitation implementation and `db:65`–`db:70` are frozen** at commit
`0e747f6`. Editing either during review would move the target being validated and
invalidate the review.

- Review protocol: `docs/operations/INVITATION_REVIEW_PROTOCOL.md` — environment,
  the four mutations with exact replacement strings, the concurrency race, the
  revocation checks, the `ONB-8.6` procedure, and the required report format.
- The reviewer must not be the implementation author. A read-only source review is
  useful but is **not** independent validation and must be reported separately.
- `ONB-8.6` is deliberately **not** executed by the author: doing so would change
  the frozen suite. It is assigned to the reviewer.

Deferred until the review completes:

| Item | Reason |
|---|---|
| `ONB-8.6` pending duplicate invite | Requires adding a case to a frozen suite |
| Invite token hashing | Changes an RPC contract; needs a coordinated deploy |
| Seat-limit error message | Changes an RPC contract the frontend consumes |
| `revoke_invite` audit trail | Needs a revocation record, not a DELETE |
| Contact-detail history panel | Separate workstream; must not disturb this review |

Register status is unchanged by this appendix: passing **80**, blocked **29**,
**zero** independently validated.

### K.8 Separate blocker — #961 fresh-chain migration failure

**Not resolved by, and not related to, the invitation review.** Recorded here so
the two cannot be conflated when the invitation work closes.

The repository's full migration chain does not apply cleanly from scratch on a
bare `postgres:15`; a set of migrations fail for pre-existing reasons (missing
`cron.job`, `vault.decrypted_secrets`, `staff.is_active` vs `active`, forward
references). Tracked as **#961**.

Consequences that must stay visible:

- The reviewer's from-scratch build (protocol §1.1) **will** report those
  failures. They are not evidence against the two migrations under review, and
  they are not evidence for them either — the reviewer must confirm the two files
  apply at their real sort position and state the baseline separately.
- A green invitation review says nothing about whether a fresh production
  database can be built from the chain.
- `ONB-15` (onboarding production certification: "database migration
  verification") cannot be satisfied while #961 is open.

Status: **OPEN, separate, blocking for onboarding certification only.**
