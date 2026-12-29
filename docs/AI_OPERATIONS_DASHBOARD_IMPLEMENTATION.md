# Avenize AI Operations Dashboard — Implementation Workfile

**Date:** 2026-12-29  
**Branch:** `feat/avenize-ai-operations-dashboard`  
**Base:** `ee853666ec98fde08273db0f83dad35f6829b227`  
**Status:** Dashboard, approval wiring and Sarah runtime pause gate implemented in source; exact-head verification and certification remain open.  
**Product boundary:** This is an Avenize surface inside the existing application, not a separate Operly clone or a new workflow engine.

## Product outcome

Give an authorized business member one operational view of Avenize's existing AI agents, workflow execution, Sarah action runs, activity and human approval checkpoints. Keep automation moving while making high-impact decisions explicit and auditable.

## Existing capability map

| Dashboard capability | Existing Avenize source | Implementation rule |
|---|---|---|
| Agent roster / active state | `ai_agents` | Read within the authenticated member's business; do not create a second agent registry. |
| Workflow execution history | `automation_runs` joined to `automations` | Scope through the parent automation's `business_id`; do not assume the run table itself has a tenant column. |
| Sarah live runs | `sarah_action_runs` | Use existing statuses: requested, awaiting_approval, approved, executing, verified, failed, rejected, expired. |
| AI action approval | `sarah_action_approvals` + `approve_sarah_action` / `reject_sarah_action` | Use existing server-side RPCs; preserve requester/approver separation, risk-role rules, expiry and audit updates. |
| Business approvals | `approval_requests` compatibility view | Keep decisions in the existing approval workflow; link to the existing Approvals page. |
| Agent observations | `ai_agent_logs` joined to `ai_agents` | Preserve claim type and human-reviewed status. |
| Connected apps | Per-business connection registry not yet confirmed | Do not count platform-level integrations as customer-connected apps. |
| Time saved | No attributable time-saved telemetry confirmed | Do not display an estimate as a measured KPI. |
| Global pause / resume | `set_ai_agents_active` + `ai_agent_control_state` + immutable `ai_agent_control_events`; `claim_sarah_action` checks the business pause state under a row lock | Implemented in source. Owner/admin-only RPC; blocks new Sarah execution claims while paused. Existing in-flight Sarah actions may finish. Existing non-AI workflow automations are deliberately unaffected. Database suite 45 is wired but not yet executed. |

## Layout normalization

Use the existing Avenize shell and design tokens; do not copy Operly's shell dimensions over the product's existing navigation.

- Existing Avenize desktop sidebar: 240px (`w-60`), not 248px.
- Existing desktop top header: 56px (`h-14`), not 52px.
- Existing workspace main padding: 24px (`md:p-6`).
- At a 1440px viewport, the remaining workspace is 1200px; after 24px left/right padding, the dashboard content width is 1152px.
- Dashboard header band: minimum 98px within the workspace, below the existing 56px shell header.
- Two-column content: 656px primary + 16px gutter + 480px secondary = 1152px.
- The original 656px + 536px + 16px pairing is 1208px and does not fit either a 1192px or 1152px content area.
- Cards stack at tablet/mobile breakpoints; the approval queue spans the full dashboard content width.

## Source changes started

- `src/pages/AgentOperations.tsx`: new tenant-scoped operational dashboard.
- `src/App.tsx`: lazy route `/app/ai-operations`, protected by the existing intelligence module gate.
- `src/components/Shell.tsx`: AI Operations navigation entry and route-module mapping.
- Uses existing agent, automation, Sarah action, approval and agent-log sources.
- Approval actions use the existing `approve_sarah_action` / `reject_sarah_action` server RPCs with explicit confirmation.
- Owner/admin pause/resume uses a server-enforced RPC, persistent business pause state, append-only business/agent audit events, and a runtime guard at Sarah's execution-claim boundary.
- Query failures are displayed as unavailable, not silently converted into zero.
- No demo data, fake connected-app count or invented time-saved metric.

## Acceptance criteria

1. Route is authenticated and gated by existing module access; no public or platform-admin bypass.
2. Every query is scoped to the active business, including child-table joins through the tenant-owned parent.
3. A tenant-A session cannot see tenant-B agents, runs, logs or approvals even when a different business ID is supplied.
4. AI action approvals call only the existing server-side approval RPCs; server-enforced requester/approver separation, risk-role checks and expiry remain authoritative.
5. Approval state changes only after the server confirms success; errors remain visible and refresh state is read back.
6. Empty, loading, partial-error and unavailable states are distinct from a true zero.
7. No time-saved or connected-app KPI is shown without a measured, attributable source.
8. Global AI pause/resume is owner/admin-only, tenant-scoped, audited and blocks new Sarah execution claims; already executing actions may finish. Existing non-AI workflow automations remain independent.
9. Keyboard access, focus visibility, readable status text and mobile stacking pass accessibility/UX checks.
10. Typecheck, lint, unit tests, production build and authenticated tenant-scope browser checks pass on the exact PR head before certification.

## Ordered remaining work

| Priority | Work | Status |
|---|---|---|
| P0 | Verify exact-head typecheck/build and query contracts | Not run |
| P0 | Add tenant-isolation and role/risk/expiry tests for AI approval surface | Not run |
| P0 | Verify owner/admin pause/resume migration, runtime claim gate and adversarial database suite 45 | Implemented in source; tests wired, execution outstanding |
| P1 | Verify per-business connected-app schema and health semantics | Not yet mapped |
| P1 | Define attributable time-saved event model and calculation | Not yet implemented |
| P1 | Responsive, keyboard and screen-reader QA | Not run |
| P1 | Independent review and Preview validation | Not run |

**Evidence rule:** Source presence is implementation evidence only. Do not mark verified, certified or released until exact-head checks and runtime evidence are recorded.


## Latest CI findings and corrections — 2026-12-29

- Removed the CodeQL-reported unused local variable from `src/pages/AgentOperations.tsx` (commit `2be5c5a`).
- Added the missing Vite `preview` script so the launch-performance workflow can start its built artifact (commit `99c3366`). This is a workflow prerequisite fix; it does not constitute a deployed Preview.
- Corrected the documented invocation in database suite 45 (commit `211c1fd`).
- The Chain Verification run on the preceding source head applied the full migration chain and passed its RLS attack suite, including the migration containing the AI control plane. Its separate cross-module journey suite failed at `tests/database/16_cross_module_journeys.sql:424` with `NOT_AUTHORIZED`; this is a separate existing journey failure and must be investigated without weakening authorization.
- The dedicated AI control-plane suite 45 is included in `scripts/verify-local-ci.sh --with-db`, but has not yet been executed. The Chain Verification workflow did not run suite 45.
- The preceding Launch Performance run passed typecheck, lint and production build, then failed to start the Preview server because the `preview` npm script was absent. The script is now present; a successful rerun is still required.
- Repository-wide gates surfaced unrelated blockers: the Brand Constitution script enforces the retired “The Avenue for Business” wording and a Cloudflare-only deployment policy; Operationalization regenerated 11 unrelated governance/contract/source artifacts and correctly failed rather than leaving them uncommitted; Dependency Review rejects GPL license identifiers; the launch-security audit remains BLOCKED/WARN on repository-wide controls; and the security scans report dependency and historical-secret-fixture findings requiring separate triage. None of these findings is being waived or represented as resolved by the AI Operations change.
- Production dependency audit identified high-severity advisories affecting DOMPurify and React Router. Resolve against the lockfile and test compatibility before changing dependency versions; do not apply a blind force-upgrade.
- GitHub Actions were queued again for the latest branch head after the fixes. Until those exact-head runs complete, the feature remains source-implemented but not verified, certified or released.

## Updated ordered closure register

| Priority | Work | Status / evidence |
|---|---|---|
| P0 | Exact-head typecheck, lint, unit tests and production build | Previous head: typecheck/lint/build passed in Launch Performance; latest-head rerun pending. |
| P0 | Apply full migration chain and execute AI control-plane suite 45 | Migration chain applied successfully on previous head; suite 45 wired in local CI, execution outstanding. |
| P0 | Investigate cross-module journey authorization failure | Open: `16_cross_module_journeys.sql:424`, `NOT_AUTHORIZED`; preserve authorization boundaries. |
| P0 | Independently verify pause/resume authorization, tenant isolation, audit integrity and Sarah claim guard | Source + test authored; independent execution/review outstanding. |
| P1 | Resolve repository dependency advisories and static security findings | Open; no blind upgrades or scan suppressions. |
| P1 | Correct stale Brand Constitution / hosting policy checks | Open separate platform-governance work; current gate contradicts approved Avenize brand and Vercel direction. |
| P1 | Preview artifact smoke and responsive/keyboard/accessibility QA | Preview script added; latest rerun pending; human browser QA outstanding. |
| P1 | Independent review, certification and release decision | Not started; PR remains draft. |

**Release boundary:** no production migration application, customer-data change, payment, secret rotation/disclosure, DNS change, hosting traffic switch or production deployment was performed in this pass.


## Follow-up corrections after exact-head CI feedback — 2026-12-29

- Fresh-database Chain Verification applied all 470 migrations and passed the RLS attack suite. It then ran suite 45 and exposed an assertion defect: the test expected an inactive-to-inactive audit transition even though the implementation correctly records active-to-inactive on pause. Corrected suite 45 to assert `previous_is_active = true` and `new_is_active = false` for both agent events (`4da40cf`). The corrected suite has not yet rerun.
- The Vercel Preview workflow now validates the environment pulled from the Vercel Preview project, runs the deployment-env preflight, verifies the built artifact and deploys only with `--target=preview`. Deployment contract tests and the release verifier now check this actual workflow rather than requiring raw Cloudflare-style environment injection (`14ece90`, `a283ac7`, `e5e6301`, `4f9ff24`).
- The marketing performance smoke test was asserting a removed homepage heading, section IDs and onboarding dialog. Replaced those obsolete expectations with the current canonical homepage's heading, modules, relationship map, FAQ, canonical links and interaction state (`6d9bde0`).
- Fixed an invite confirmation security/flow defect found by browser-storage review: new invite signups already return through `/auth/callback?token=...`, but the callback did not consume that token; the app instead persisted it in localStorage with no consumer. The authenticated callback now calls the existing server-side `accept_invite` RPC after PKCE exchange and MFA checks, and Join no longer stores the bearer token in browser storage (`0638448`, `a14680e`). Onboarding also no longer reads a dead OAuth profile-storage key; it uses authenticated user metadata (`e37b09b`).
- Narrowed the browser-storage audit so the non-sensitive `cookie_consent` preference record is not mistaken for an authentication cookie. This does not exempt tokens, passwords, MFA data or other sensitive values (`4c0ec9e`).
- The earlier edge-function test failure is an integrity mismatch for the locked remote specifier `https://esm.sh/tslib@2.8.1/denonext/tslib.mjs` (actual SHA-256 differs from the committed lock). Do not rewrite the hash blindly; verify the upstream package/source or replace the remote transitive dependency with a pinned, integrity-verifiable npm import.
- The earlier performance run reached the marketing browser smoke and failed because its expected content was obsolete; the smoke test is now aligned with the live source. Latest exact-head rerun remains pending.

## Updated closure register — after follow-up fixes

| Priority | Work | Status / evidence |
|---|---|---|
| P0 | Corrected suite 45 pause audit transition assertion | Source corrected; exact-head DB rerun pending. |
| P0 | Vercel Preview environment + artifact verification | Workflow and contract tests corrected; latest run pending; no Preview URL certified yet. |
| P0 | Invite confirmation after email verification | Source path corrected to call server-side `accept_invite`; automated callback test and exact-head execution still required. |
| P0 | Marketing performance smoke | Test aligned to current public homepage; exact-head browser run pending. |
| P0 | Edge-function dependency integrity | Open: esm.sh transitive `tslib` hash mismatch; investigate upstream integrity without bypassing lock enforcement. |
| P1 | Cross-module journey failure | Still open: `tests/database/16_cross_module_journeys.sql:424`, `NOT_AUTHORIZED`; preserve server-side authorization. |
| P1 | High/critical npm dependency advisories | Still open: earlier audit reported 48 total vulnerabilities (3 critical, 33 high, 12 moderate); exact package-level remediation and regression tests required. |
| P1 | Semgrep findings | Still open: 79 findings; triage by rule/path, do not suppress wholesale. |
| P1 | Brand Constitution mismatch | Still open: current gate enforces retired tagline/neutral palette/Cloudflare-only production policy, contrary to approved Avenize brand and Vercel direction. Requires coordinated source + gate correction, not a skip. |
| P1 | Independent authorization and mobile/accessibility QA | Outstanding. |

**Current release status:** source fixes committed; no certification, merge, production migration, production deployment, or customer-data change.


## Additional security hardening — 2026-12-29

- Triaged the prior Semgrep artifact (79 findings): it contained 4 ERROR findings and 2 workflow-level secret-exposure warnings, alongside supply-chain and lower-severity warnings. Corrected the three production workflow shell-injection sites by moving dispatch values into environment variables (`b305d7c`); replaced the Nuclei `curl | bash` installer with a pinned Go module install (`178f63f`); restricted the convergence probe child process to an explicit allowlist of database inputs instead of inheriting the full environment (`7feb43f`); removed unused Supabase secrets from the workflow-wide CI environment (`b19e13a`); constrained the native checkout return redirect to the fixed Avenize custom scheme/host/path (`596657b`); and added a seven-day Dependabot cooldown (`39ba184`).
- These are source/configuration corrections, not a clean security certification. Latest Semgrep rerun and dependency audit are pending. Remaining findings include mutable GitHub Action references, dynamic URL fetches in governance probes, Android exported deep-link activity (required for the app's launcher/deep links and still needs platform security review), and a static X-Frame-Options rule hit requiring review.
- Latest code head: `39ba184eeaef75eb15fb51cf059666ae45e9b8da`. The latest exact-head workflows are queued; do not infer test success from queued jobs.

## Current ordered closure register

| Priority | Work | Status |
|---|---|---|
| P0 | Suite 45 pause audit assertion | Corrected; latest fresh-database run queued. |
| P0 | Invite email-confirmation callback | Server-side `accept_invite` now consumes token after PKCE/MFA; exact-head tests and browser journey still pending. |
| P0 | Vercel Preview workflow | Preview env preflight + artifact verification + Preview-only deploy implemented; latest run queued; no URL certified. |
| P0 | Marketing performance smoke | Aligned to current homepage; latest browser run queued. |
| P0 | Deno lock integrity mismatch | Open; verify/re-pin the esm.sh `tslib@2.8.1` source rather than changing a hash blindly. |
| P1 | Cross-module journey authorization | Open: `16_cross_module_journeys.sql:424`, `NOT_AUTHORIZED`; investigate without weakening authorization. |
| P1 | npm dependency vulnerabilities | Open; earlier report: 3 critical, 33 high, 12 moderate. Patch versions known for React Router (7.18.5+) and DOMPurify (3.4.17+) but lockfile regeneration and compatibility tests remain required. |
| P1 | Remaining Semgrep warnings / mutable actions | Open; latest rerun pending. |
| P1 | Brand Constitution and production-hosting policy | Open; gate enforces retired brand identity and Cloudflare-only policy, contrary to approved Avenize brand and Vercel direction. |
| P1 | Independent authorization, responsive and accessibility QA | Outstanding. |

**Release status:** NO-GO. PR remains draft. No production database, customer data, payment, DNS, secret rotation or production deployment changed.
