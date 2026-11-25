# Replica-assisted Ads Gate verification (Avenize adaptation)

Status: **AUDIT BASELINE ONLY — NOT ADS APPROVAL**. This workstream does not replace the release ledger or authorize production writes.

## Scope and boundaries
- Preserve Cloudflare Workers/Static Assets hosting, Supabase RLS/Auth, Paystack, existing identity, and the production freeze.
- Use Replica methods as **inspection and test-design guidance**, not as a cloning or replacement implementation.
- Do not install or execute unreviewed upstream code, introduce paid dependencies, change billing, run migrations, or deploy.
- Marketplace and full support system are post-ads, not pre-ads blockers.
- A feature is complete only when reproducible evidence exists. README descriptions alone are not verification.

## Sequential work protocol
1. **Recon**: inventory route, component, persona, action, backend dependency, and empty/loading/error states. Attach source paths.
2. **Feature matrix**: assign criticality (must/should/could), status (verified/partial/broken/untested/deferred), evidence URL or test name, and owner.
3. **Design**: audit navigation, responsiveness, contrast, accessibility, progressive disclosure and user-role experiences.
4. **Backend**: verify server-side authorization and tenant isolation, RLS, membership failures, idempotency and Paystack reference handling. Never substitute UI checks for authorization.
5. **Test**: run non-destructive unit/integration/e2e tests; record commands, SHA, outcomes, reproduction and severity.
6. **Diff**: score only against Avenize's approved requirements, not against an unrelated app; exclude intentionally deferred features.
7. **Fix**: make the smallest isolated code change per issue, add regression coverage, run checks and submit draft PRs; no production promotion during NO-GO.
8. **Gate**: reconcile with authoritative release ledger and external owner prerequisites. No GO unless independently verified.

## First-pass journeys to verify
| Journey | Required evidence |
| --- | --- |
| Signup, sign-in, Google OAuth, recovery | Test logs; negative/error paths |
| Organization setup and invitations | Role matrix and membership denial tests |
| CRM and related navigation | Route smoke and realistic create/read/update workflows |
| Projects, Tasks, Finance, People | Persona-specific end-to-end tests and persistence |
| In-app actionable notifications | Recipient authorization, dismiss/read state, links and error handling |
| Admin and account continuity | Multiple-admin access, delegation, removal, recovery and audit |
| Subscription and Paystack | Verified reference, idempotent webhook, reconciliation and cancellation paths |
| Security | Tenant boundary, RLS, authorization, rate limits and abuse prevention |
| Marketing funnel | Landing to signup to activation to payment attribution |
| Production readiness | CI runner evidence, backup/restore rehearsal, migrations and Cloudflare release evidence |

## Release blockers not solved by Replica
- Track A: verified Supabase database access, backup/restore evidence and reconciliation.
- Track B: functional GitHub Actions runner capacity and required checks.
- Other unresolved issues in the current authoritative Ads Gate ledger.

## Evidence template
Each finding must include: ID, SHA, module, persona, reproduction, expected, actual, severity, source path, test command/output, fix PR, verification SHA, status, and gate impact.

## Completion rules
- No claims of 100% compliance based solely on a checklist or a passing build.
- No silent closure of failures or blocked checks.
- No merges or deployments without required checks and approvals.
- Report one consolidated summary after completing all work possible within the available access; explicitly identify anything blocked or unverified.

## Upstream provenance
Replica Skill by Jake Schincariol: https://github.com/Jakeschincariol/replica-skill (MIT; independently review license and source before copying scripts). Relevant methods: replica-recon, replica-test, replica-diff, replica-design, replica-backend, replica-launch.

## Evidence review — 2026-10-21

- Local isolated Python audit suite: `python -m unittest discover -s /mnt/data/avenize_audit/tests -p test_replica_ads_gate.py -v`: **7 passed**, 0 failures. This validates a local copy of the two audit files, not the full repository or production application.
- GitHub Actions commit `ecbe22a01f75dab9c33abba8b3e18f3646d6ade0`: 14 associated workflows concluded **failure**, including CI, UX, CodeQL and security. CI run `39514438716`, security run `39514438684`, UX run `39514439022` each expose job-level failures. CI Build and E2E jobs were skipped. The GitHub integration's job response omits runner allocation and step details; therefore the job failures cannot independently be attributed to test defects or runner quota from these records alone.
- Owner action sheet `docs/operations/OWNER_ACTION_SHEET_2026-10-16.md` independently documents a previously observed runner allocation failure (`runner=` empty, `steps=0`) and requires a new successful runner probe; no successful probe was verified in this review.
- Track A remains **BLOCKED**: no newly verified restorable Supabase production backup, approved migration reconciliation, or post-apply production proof was observed. No database operation was attempted.
- No verified live Paystack end-to-end subscription proof or independently certified production release evidence was produced in this review.

**Decision: NO-GO.** Passing static audit tests does not substitute for CI, live database recovery, payment or Cloudflare deployment evidence. Do not change this decision without recording evidence from the authoritative release process.

---

## Reconciliation note (2026-10-22, candidate branch)

This gate was ported from `origin/audit/replica-ads-gate-adaptation` into the
candidate as the one artefact that branch held and the candidate did not. The
rest of that branch (173 files differing, 14,586 deletions relative to the
candidate) is not a superset: its 466 migrations are fewer than the candidate's
486, and it lacks the candidate's convergence-planner strengthening
(`UPGRADE_HAZARD_MIGRATIONS`, the function-shaped closure rule), the
`tests.local_ci_parity` gate and three payment database suites.

**A defect was found and fixed on port.** The redirect detector read:

```python
is_redirect = bool(re.search(r"<Navigate\\b", tag))
```

In a raw string `\\b` is a literal backslash followed by `b`, not a word
boundary, so `<Navigate` never matched and every redirect alias was classified
as a critical `must` route. The branch's own test
(`test_redirect_alias_does_not_count_as_verified_feature`) failed against its
own script - 9/10 - which is how it was found. Corrected to `r"<Navigate\b"`;
10/10 now pass, and the inventory drops from 19 `must` routes to 16 because
three redirect aliases were being counted as destinations requiring evidence.

The gate's verdict is unchanged and honest: `NO-GO`, 0 routes verified with
evidence. It is a source inventory, not a runtime verification, and it says so.
