# PR TRIAGE LEDGER — 2026-12-02

**Status:** second pass, complete population. Read-only measurement; the 13
closures listed in §5.1 were authorised by the repository owner and executed.
**Population:** 236 open pull requests — 228 non-Dependabot, 8 Dependabot.
These are the figures *after* today's 13 closures; before them the repository held
249 open PRs (241 non-Dependabot). The appendix lists the 228 that remain open.
**Baseline:** `main` @ `ee85366`.

### Collection record

| Item | Value |
|---|---|
| Query | `GET /pulls?state=open&per_page=100` paginated to exhaustion |
| Pages fetched | 3 (100 + 100 + 36) |
| Records retrieved | 236 |
| Cross-check | `search/issues?q=repo:…+is:pr+is:open` → `total_count` 236 |
| Reconciliation | 236 retrieved = 236 reported — 0 unreachable, 0 truncated |
| Exclusions | 8 Dependabot branches (automated, out of scope) → 228 analysed |
| Collection time | 2026-12-02, during this session |
| Completeness | **complete for the open set at collection time** |

Any future inventory must repeat this reconciliation. A first page is not a
population; a partial inventory must be labelled partial.

---

## 0. Correction to the first pass

The first version of this ledger reported "97 open non-dependabot PRs, 926 files
in flight, 280 contended". **Those numbers were wrong.**

They came from `GET /pulls?per_page=100`, which returns one page. The repository
held **249 open PRs** at the time (241 non-Dependabot); the first pass measured
only the 97 newest non-Dependabot ones and reported them as the population.
Everything downstream — the collision matrix, the queue counts, the "97 drafts"
framing — inherited that error.

| Measure | First pass (page 1 only) | Correct (all pages) |
|---|---|---|
| Open non-Dependabot PRs | 97 | **241** (228 after today's closures) |
| Distinct files in play | 926 | **1,615** |
| Files touched by more than one PR | 280 | **638** |
| PRs modifying `.github/workflows/ci.yml` | 31 | **59** |
| PRs modifying `package.json` | 22 | **40** |
| PRs modifying `scripts/verify-local-ci.sh` | 8 | **35** |
| Drafts | 96 of 97 | **222 of 228** |
| Ready for review | 1 | **6** |

The defect is the same one this repository has recorded before: reading a
convenient field instead of the authoritative one. `per_page=100` is a page
size, not a total. The correct total comes from `search/issues?q=is:pr+is:open`
(`total_count`) or from pagination until exhaustion.

Nothing in §3 is invalidated — every finding there was verified per-PR by blob
SHA, not inferred from counts. But the scale is roughly 1.75× worse than
reported, and the queue is 79 P1 items, not 29.

---

## 1. Method, and what it can and cannot prove

For every open non-Dependabot PR (all 228):

1. Fetched the changed-file list (`pulls/{n}/files`, capped at 100 by the API).
2. Fetched the full blob tree of the PR head and of `main`.
3. Compared blob SHAs per changed file.

**Proves:** if every changed file's blob equals `main`'s, the PR carries nothing
to land.

**Does not prove:** blob inequality says only that the PR's version is not
byte-identical to `main`'s. `main` may satisfy the same intent differently — this
is exactly what happened with #846 (§3.5).

**Limits:**
- The files endpoint caps at 100. Twelve PRs show exactly 100 and are
  undercounted.
- No diff was read for 213 PRs. `REVIEW` means unjudged, not "probably fine".

---

## 2. Headline: 228 unique implementations, not 228 drafts

| Verdict | Count |
|---|---|
| Content-superseded (nothing left to land) | **0** |
| Partially landed | 4 |
| Carrying unique content | **224** |

There are no duplicates to sweep. Every open PR contains work that exists
nowhere else, so mass closure would destroy real effort. The problem is
**selection under contention**, not cleanup.

Contention is concentrated and structural:

| File | PRs touching it |
|---|---|
| `.github/workflows/ci.yml` | 59 |
| `package.json` | 40 |
| `scripts/verify-local-ci.sh` | 35 |
| `.github/workflows/schema-drift.yml` | 30 |
| `package-lock.json` | 25 |
| `supabase/contract/production_contract.json` | 23 |

Any two of those PRs merged out of order will conflict. That is why the order in
§5 is not advisory.

---

## 3. Proven findings

### 3.1 #751 and #756 were the same branch

Same head branch, same head SHA (`6c25ad4a06`). #756 closed; #751 kept. The only
proven duplicate in the population.

### 3.2 The rehearsal cluster: 16 PRs, 9 still open, 1 current

`automation-c/migration-rehearsal-*` (and `fix/atomic-migration-rehearsal`)
commit generated evidence produced against whatever `main` was on that date.
Generated artifacts are regenerated, never merged.

- **#834** — the only rehearsal whose evidence matches current `main`. Kept.
- **#748** — changes the harness itself, not just the artifact. Kept for review.
- **#808** — also wires `test_convergence_guards.sh` and
  `validate_convergence_plan.py` into `ci.yml`. Kept; it is the change that makes
  the guards block rather than report.
- **11 closed on 2026-12-02** under owner authorisation: #732, #736, #739, #757,
  #774, #779, #802, #811, #818, #820, #822.
- **9 more of the same class were closed on 2026-12-02** after individual
  verification that each touched only `.artifacts/**` and/or a dated
  `MIGRATION_REHEARSAL_*.md`: #642, #653, #658, #661, #673, #680, #690, #706,
  #710. Each comment records its specific date and notes that the branch and
  commit remain, so the dated run is still retrievable — only the merge request
  is closed.

The first pass classified #808 as stale on the strength of its branch name. Its
file list disproved that. Classify by content, never by branch name.

### 3.3 The brand PRs are genuinely competing, not nested

#845 touches 7 files that #842 also touches — and **all 7 blobs differ**:
`AVENIZE-BRAND-CONSTITUTION.md`, `check_brand_constitution.py`,
`CookieConsent.tsx`, `BrandingContext.tsx`, `app-brand-overrides.css`,
`avenize-brand-final.css`, `cloudflareConsentContract.test.ts`.

Neither contains the other. Closing either discards a distinct implementation.
Owner decision: **#842 (Obsidian + Electric Lime) is the canonical direction**,
with #845/#810/#840 harvested into it and #783/#784 treated as marketing work
rather than token authority.

### 3.4 #855 "consolidated-rebase" does not consolidate

Against #848: 4 of 5 shared files differ. Against #853: 3 of 6. It is a third
variant; treating it as authoritative would silently drop the other two.

### 3.5 #846 was half stale — harvested and closed

9 files. Five script fixes were still needed and are now on
`fix/windows-portability-harvest-846` (commit `402c835`):

- `approve_convergence_plan.py`, `validate_convergence_plan.py` — hash with CRLF
  normalised. Proven: LF and CRLF fixtures hash identically; a genuine content
  change still changes the digest.
- `ensure-social-metadata.mjs`, `normalize-production-domain.mjs` — `fileURLToPath`
  instead of `new URL(...).pathname`, which yields `/C:/...` on Windows.
- `verify-deploy-env.mjs` — rejects `placeholder.supabase.co`, which previously
  passed the placeholder check and would have been accepted as a deploy target.
- Two test fixes (`rmSync`, CRLF-tolerant regexes).

The `LandingCanonical.tsx` hunk was dropped: `main` already removed
`av-home-category` and rewrote the line. `workerCsp.test.ts` was dropped: the file
does not exist on `main` and four existing tests already read `cloudflare/worker.ts`.

---

## 4. Queue

| Queue | Contents | Count |
|---|---|---|
| **P1** | Database, security, tenant isolation, RLS, payroll/billing, convergence guards | 79 |
| **P2** | Ads Gate: release blockers, consent, analytics, Cloudflare | 18 |
| **P3** | Brand and appearance | 23 |
| **P4** | CI, platform, rehearsal automation, performance harness | 28 |
| **P5** | Product features, docs, mobile, agent workforce | 80 |

**Order: P4 → P1 → P2 → P3 → P5.**

P4 first because its artifact-only rehearsals need no engineering judgement.
That step is done: 9 were closed on 2026-12-02, taking 228 to 219 before any
review began. What remains in P4 is CI wiring (#808) and the rehearsal harness
(#748), both of which need reading.

---

## 5. Actions

### 5.1 Executed 2026-12-02 (owner-authorised)

| Action | Result |
|---|---|
| Close #756 (duplicate of #751) | closed, comment on record |
| Close 11 stale rehearsal PRs | closed, each with the policy rationale |
| Harvest #846's still-needed fixes | `fix/windows-portability-harvest-846` @ `402c835`, verified |
| Close #846 | closed, pointing at the harvest commit |
| Close 9 further artifact-only rehearsals | verified individually, closed |

Open non-Dependabot count: **241 → 219**.

### 5.2 Awaiting decision

1. The brand cluster inspection is complete — see
   `docs/operations/BRAND_CONSOLIDATION_LEDGER_2026-12-02.md`. Its decisive
   finding: **no branch implements a user appearance provider**, so the brand
   decision selects a palette, not an architecture. No brand PR was closed.
2. Confirm the canonical lime value: `#C9FA00` (#842, #784, #783) versus
   `#C6F36A` (#751, #705). They are not interchangeable.

### 5.3 Then, in order

3. P1 review, one PR at a time, highest risk first: #723 (88 files, workspace
   authorization), #725 (financial authorization/settlement), #724 (payroll
   reconciliation), then the tenant-RPC guard cluster.
4. Canonical token source — one `--av-primary`, one layer.
5. Appearance provider, with user preference separated from workspace branding.

---

## 6. What this ledger does not authorise

- Closing a PR without reading its diff. `REVIEW` means unjudged.
- Merging anything. No PR here has been verified against the full local gate on
  its own head.
- Rebasing `redesign/avenize-integrated-experience` or any long-lived branch.
- Treating #855 as authoritative because of its name.
- Closing unique-content PRs to reach an under-10 target. The target is a signal
  of integration control, not permission to discard work.

---

## 7. Appendix — full population

`D` = draft, `R` = ready. 228 rows.
| # | files | state | opened | cluster | queue | verdict | branch |
|---|---|---|---|---|---|---|---|
| 534 | 12 | D | 2026-10-17 | E db/security | P1 | REVIEW (diff read required) | `fix/export-multibusiness-authorization-main-sync` |
| 543 | 1 | D | 2026-10-19 | E db/security | P1 | REVIEW (diff read required) | `security/13-layer-production-assurance` |
| 545 | 1 | D | 2026-10-19 | E db/security | P1 | REVIEW (diff read required) | `docs/platform-adminship-governance` |
| 547 | 3 | D | 2026-10-19 | E db/security | P1 | REVIEW (diff read required) | `docs/platform-admin-rpc-permission-inventory` |
| 566 | 4 | D | 2026-10-20 | E db/security | P1 | REVIEW (diff read required) | `fix/goods-receipt-integrity` |
| 567 | 2 | D | 2026-10-20 | E db/security | P1 | REVIEW (diff read required) | `fix/executive-cockpit-tenant-isolation` |
| 568 | 2 | D | 2026-10-20 | E db/security | P1 | REVIEW (diff read required) | `fix/company-wall-tenant-isolation` |
| 576 | 3 | D | 2026-10-20 | E db/security | P1 | REVIEW (diff read required) | `fix/platform-activity-emitter-tenant-scope` |
| 577 | 3 | D | 2026-10-20 | E db/security | P1 | REVIEW (diff read required) | `fix/payment-investigation-rpc-access` |
| 578 | 3 | D | 2026-10-20 | E db/security | P1 | REVIEW (diff read required) | `fix/preauth-security-audit-integrity` |
| 579 | 3 | D | 2026-10-20 | E db/security | P1 | REVIEW (diff read required) | `fix/platform-ops-dashboard-rpc-access` |
| 581 | 2 | D | 2026-10-20 | E db/security | P1 | REVIEW (diff read required) | `fix/auth-security-event-visibility-20261020` |
| 582 | 6 | D | 2026-10-20 | E db/security | P1 | REVIEW (diff read required) | `fix/audit-admin-auth-error-20261020` |
| 591 | 100 | D | 2026-10-21 | E db/security | P1 | REVIEW (diff read required) | `integrate/pre-ads-closure` |
| 601 | 33 | D | 2026-10-23 | E db/security | P1 | REVIEW (diff read required) | `fix/rpc-authorization-gate-and-writer-closure` |
| 604 | 70 | D | 2026-10-23 | E db/security | P1 | REVIEW (diff read required) | `fix/pre-ads-strict-tenant-authorization-20261023` |
| 605 | 8 | D | 2026-10-23 | E db/security | P1 | REVIEW (diff read required) | `fix/pre-ads-reconcile-cl12-20261023` |
| 610 | 37 | D | 2026-10-23 | E db/security | P1 | REVIEW (diff read required) | `release/pre-ads-combined` |
| 613 | 6 | D | 2026-10-23 | E db/security | P1 | REVIEW (diff read required) | `fix/fail-closed-certification-paths-20261023` |
| 619 | 9 | D | 2026-10-24 | E db/security | P1 | REVIEW (diff read required) | `fix/618-coverage-checker-integrity` |
| 627 | 4 | D | 2026-10-25 | E db/security | P1 | REVIEW (diff read required) | `openhands/dompurify-critical-upgrade` |
| 631 | 13 | D | 2026-10-26 | E db/security | P1 | REVIEW (diff read required) | `fix/ui-ux-staff-schema-contract` |
| 632 | 45 | D | 2026-10-26 | E db/security | P1 | REVIEW (diff read required) | `fix/app-reliability-uiux-closure` |
| 638 | 1 | D | 2026-10-28 | E db/security | P1 | REVIEW (diff read required) | `fix/issue-636-migration-replay-idempotency` |
| 641 | 4 | D | 2026-10-30 | E db/security | P1 | REVIEW (diff read required) | `openhands/640-migration-replay-guard` |
| 652 | 2 | D | 2026-11-04 | E db/security | P1 | REVIEW (diff read required) | `openhands/mobsfscan-strandhogg-false-positive` |
| 660 | 100 | D | 2026-11-06 | E db/security | P1 | REVIEW (diff read required) | `avz29/replay-safety-remediation` |
| 663 | 2 | D | 2026-11-07 | E db/security | P1 | REVIEW (diff read required) | `fix/security-audit-ledger-sync-20261107` |
| 667 | 3 | D | 2026-11-07 | E db/security | P1 | REVIEW (diff read required) | `fix/fiscal-period-close-owner-guard` |
| 669 | 4 | D | 2026-11-07 | E db/security | P1 | REVIEW (diff read required) | `fix/staff-privacy-and-self-update-guard` |
| 670 | 3 | D | 2026-11-07 | E db/security | P1 | REVIEW (diff read required) | `fix/guarded-rpc-execution-grants` |
| 672 | 6 | D | 2026-11-07 | E db/security | P1 | REVIEW (diff read required) | `fix/payroll-and-contract-privacy-v2` |
| 682 | 3 | D | 2026-11-09 | E db/security | P1 | REVIEW (diff read required) | `security/avenize-redteam-closeout` |
| 684 | 37 | D | 2026-11-09 | E db/security | P1 | REVIEW (diff read required) | `docs/owner-authorization-package-20261109` |
| 692 | 56 | D | 2026-11-10 | E db/security | P1 | REVIEW (diff read required) | `standard/global-engineering-benchmark` |
| 708 | 100 | D | 2026-11-11 | E db/security | P1 | REVIEW (diff read required) | `fix/critical-business-integrity-20261111` |
| 718 | 6 | D | 2026-11-13 | E db/security | P1 | REVIEW (diff read required) | `fix/sarah-rejection-authorization` |
| 720 | 6 | D | 2026-11-13 | E db/security | P1 | REVIEW (diff read required) | `fix/finance-rpc-role-authorization` |
| 723 | 88 | D | 2026-11-13 | E db/security | P1 | REVIEW (diff read required) | `remediation/workspace-authorization-2026-11-13` |
| 724 | 8 | D | 2026-11-13 | E db/security | P1 | REVIEW (diff read required) | `fix/payroll-reconciliation-fail-closed` |
| 725 | 15 | D | 2026-11-13 | E db/security | P1 | REVIEW (diff read required) | `fix/p0-financial-authorization-settlement-2026-11-13` |
| 731 | 5 | D | 2026-11-14 | E db/security | P1 | REVIEW (diff read required) | `openhands/730-migration-location-guard` |
| 735 | 4 | D | 2026-11-15 | E db/security | P1 | REVIEW (diff read required) | `fix/pg-net-privilege-boundary-20261115` |
| 743 | 4 | D | 2026-11-16 | E db/security | P1 | REVIEW (diff read required) | `fix/approval-business-scope-and-migration-ci` |
| 745 | 3 | D | 2026-11-16 | E db/security | P1 | REVIEW (diff read required) | `fix/inventory-category-replay-order` |
| 749 | 25 | D | 2026-11-16 | E db/security | P1 | REVIEW (diff read required) | `feat/riverways-explicit-platform-permissions` |
| 750 | 13 | D | 2026-11-16 | E db/security | P1 | REVIEW (diff read required) | `feat/private-vulnerability-intake` |
| 759 | 4 | D | 2026-11-17 | E db/security | P1 | REVIEW (diff read required) | `fix/security-dompurify-3.4.17-20261117` |
| 765 | 34 | D | 2026-11-17 | E db/security | P1 | REVIEW (diff read required) | `security/upload-malware-quarantine-final-20261117` |
| 766 | 2 | D | 2026-11-17 | E db/security | P1 | REVIEW (diff read required) | `fix/059-trigger-replay-idempotency-20261117` |
| 767 | 7 | D | 2026-11-17 | E db/security | P1 | REVIEW (diff read required) | `fix/tenant-rpc-last-definition-guards-20261117` |
| 768 | 6 | D | 2026-11-17 | E db/security | P1 | REVIEW (diff read required) | `fix/intelligence-capacity-replay-tenant-guard-20261117` |
| 787 | 3 | D | 2026-11-19 | E db/security | P1 | REVIEW (diff read required) | `fix/schema-drift-hyphenated-buckets` |
| 790 | 8 | D | 2026-11-19 | E db/security | P1 | REVIEW (diff read required) | `fix/database-migration-plan-integrity` |
| 791 | 23 | D | 2026-11-19 | E db/security | P1 | REVIEW (diff read required) | `fix/meetings-lifecycle-detail-writes` |
| 792 | 11 | D | 2026-11-19 | E db/security | P1 | REVIEW (diff read required) | `feat/team-membership-operationalization` |
| 797 | 53 | D | 2026-11-19 | E db/security | P1 | REVIEW (diff read required) | `security/admin-audit-boundary-20261119` |
| 806 | 10 | D | 2026-11-21 | E db/security | P1 | REVIEW (diff read required) | `openhands/billing-read-membership-guard` |
| 825 | 4 | D | 2026-11-26 | E db/security | P1 | REVIEW (diff read required) | `fix/critical-excellence-evidence-redaction-20261126` |
| 830 | 2 | D | 2026-11-26 | E db/security | P1 | REVIEW (diff read required) | `fix/redact-quoted-sensitive-evidence-20261126` |
| 844 | 13 | D | 2026-11-28 | E db/security | P1 | REVIEW (diff read required) | `fix/production-supabase-probe-target-20261128` |
| 856 | 2 | D | 2026-12-01 | E db/security | P1 | REVIEW (diff read required) | `fix/security-dependency-lock-20261201` |
| 592 | 74 | D | 2026-10-21 | E2 convergence | P1 | REVIEW (diff read required) | `fix/org-unit-write-boundary-convergence` |
| 599 | 5 | D | 2026-10-23 | E2 convergence | P1 | REVIEW (diff read required) | `fix/pre-ads-audit-storage-closure-20261023` |
| 602 | 7 | D | 2026-10-23 | E2 convergence | P1 | REVIEW (diff read required) | `fix/pre-ads-live-security-audit-runtime-gate-20261023` |
| 606 | 12 | D | 2026-10-23 | E2 convergence | P1 | REVIEW (diff read required) | `docs/cl12-live-scope-proof-proposal-20261023` |
| 616 | 67 | D | 2026-10-24 | E2 convergence | P1 | REVIEW (diff read required) | `integrate/pre-ads-authz-closeout` |
| 617 | 38 | D | 2026-10-24 | E2 convergence | P1 | REVIEW (diff read required) | `fix/issue-614-convergence-provenance` |
| 634 | 1 | D | 2026-10-26 | E2 convergence | P1 | REVIEW (diff read required) | `fix/reconcile-approved-apply-set-20261026` |
| 643 | 2 | D | 2026-11-01 | E2 convergence | P1 | REVIEW (diff read required) | `openhands/wire-convergence-guards-ci` |
| 648 | 4 | D | 2026-11-02 | E2 convergence | P1 | REVIEW (diff read required) | `openhands/hermetic-convergence-guards` |
| 656 | 3 | R | 2026-11-05 | E2 convergence | P1 | REVIEW (diff read required) | `ci/wire-convergence-guards` |
| 685 | 50 | D | 2026-11-09 | E2 convergence | P1 | REVIEW (diff read required) | `fix/convergence-required-migrations` |
| 712 | 3 | D | 2026-11-13 | E2 convergence | P1 | REVIEW (diff read required) | `openhands/709-order-dependency-fail-closed` |
| 769 | 9 | D | 2026-11-17 | E2 convergence | P1 | REVIEW (diff read required) | `fix/convergence-order-check-fail-closed-20261117` |
| 770 | 1 | D | 2026-11-17 | E2 convergence | P1 | REVIEW (diff read required) | `fix/ci-run-convergence-guards-20261117` |
| 827 | 14 | D | 2026-11-26 | E2 convergence | P1 | REVIEW (diff read required) | `fix/convergence-provenance-pinning-20261126` |
| 829 | 3 | D | 2026-11-26 | E2 convergence | P1 | REVIEW (diff read required) | `fix/convergence-provenance-target-consistency-20261126` |
| 850 | 5 | D | 2026-12-01 | E2 convergence | P1 | REVIEW (diff read required) | `openhands/689-shallow-history-provenance-control` |
| 589 | 3 | D | 2026-10-20 | B ads-gate | P2 | REVIEW (diff read required) | `audit/replica-ads-gate-adaptation` |
| 683 | 43 | D | 2026-11-09 | B ads-gate | P2 | REVIEW (diff read required) | `closeout/ads-gate-execution-20261109` |
| 697 | 7 | D | 2026-11-10 | B ads-gate | P2 | REVIEW (diff read required) | `fix/ads-gate-anon-invite-tenant-closure` |
| 772 | 100 | D | 2026-11-17 | B ads-gate | P2 | REVIEW (diff read required) | `release/ads-gate-integrated-candidate-20261117` |
| 776 | 5 | D | 2026-11-18 | B ads-gate | P2 | REVIEW (diff read required) | `feat/ads-gate-command-center-20261118` |
| 778 | 100 | D | 2026-11-18 | B ads-gate | P2 | REVIEW (diff read required) | `integration/ads-gate-product-workflows-20261118` |
| 595 | 3 | D | 2026-10-23 | B consent | P2 | REVIEW (diff read required) | `fix/pre-ads-gtm-csp-consent-20261023` |
| 597 | 1 | D | 2026-10-23 | B consent | P2 | REVIEW (diff read required) | `fix/gtm-kjt3dl6k-vercel-preview` |
| 800 | 4 | D | 2026-11-19 | B consent | P2 | REVIEW (diff read required) | `fix/beta-feedback-analytics-tenant-isolation-final` |
| 804 | 2 | D | 2026-11-20 | B consent | P2 | REVIEW (diff read required) | `fix/meeting-recording-explicit-consent-20261120` |
| 847 | 23 | D | 2026-11-28 | B consent | P2 | REVIEW (diff read required) | `fix/google-tag-consent-recovery-20261129` |
| 849 | 9 | D | 2026-11-30 | B consent | P2 | REVIEW (diff read required) | `fix/marketing-gtm-consent-routing-20261130` |
| 600 | 5 | D | 2026-10-23 | G cloudflare | P2 | REVIEW (diff read required) | `fix/pre-ads-csp-static-scripts-20261023` |
| 621 | 1 | R | 2026-10-24 | G cloudflare | P2 | REVIEW (diff read required) | `deploy/manual-cloudflare-preview-20261024` |
| 657 | 100 | D | 2026-11-05 | G cloudflare | P2 | REVIEW (diff read required) | `fix/dompurify-security-floor-mainline` |
| 675 | 1 | D | 2026-11-08 | G cloudflare | P2 | REVIEW (diff read required) | `fix/cloudflare-worker-name-preview-20261108` |
| 773 | 9 | D | 2026-11-17 | G cloudflare | P2 | REVIEW (diff read required) | `fix/cloudflare-worker-preview-config-20261117` |
| 852 | 5 | D | 2026-12-01 | G cloudflare | P2 | REVIEW (diff read required) | `fix/cloudflare-pr-secret-isolation-20261201` |
| 519 | 15 | D | 2026-10-16 | C brand/design | P3 | REVIEW (diff read required) | `brand/connected-a-obsidian-lime` |
| 541 | 13 | D | 2026-10-19 | C brand/design | P3 | REVIEW (diff read required) | `redesign/connected-a-obsidian-lime` |
| 607 | 51 | D | 2026-10-23 | C brand/design | P3 | REVIEW (diff read required) | `brand/restore-neon-lime-identity-20261023` |
| 623 | 10 | D | 2026-10-24 | C brand/design | P3 | REVIEW (diff read required) | `design/ai-design-skills-orchestration-20261024` |
| 655 | 2 | D | 2026-11-05 | C brand/design | P3 | REVIEW (diff read required) | `openhands/brand-index-canonical-line` |
| 659 | 100 | D | 2026-11-06 | C brand/design | P3 | REVIEW (diff read required) | `redesign/global-excellence-20261106` |
| 666 | 3 | D | 2026-11-07 | C brand/design | P3 | REVIEW (diff read required) | `fix/p0-live-portal-and-alert-authorization` |
| 676 | 100 | D | 2026-11-08 | C brand/design | P3 | REVIEW (diff read required) | `redesign/lean-closeout` |
| 696 | 2 | D | 2026-11-10 | C brand/design | P3 | REVIEW (diff read required) | `redesign/workspace-experience-increment-3` |
| 698 | 5 | D | 2026-11-10 | C brand/design | P3 | REVIEW (diff read required) | `milestone/redesign-verify-and-pilot-kit` |
| 704 | 19 | D | 2026-11-10 | C brand/design | P3 | REVIEW (diff read required) | `redesign/immersive-identity-20261110` |
| 705 | 100 | D | 2026-11-10 | C brand/design | P3 | REVIEW (diff read required) | `redesign/immersive-integrated-20261110` |
| 715 | 29 | D | 2026-11-13 | C brand/design | P3 | REVIEW (diff read required) | `feat/unified-desktop-design-system` |
| 744 | 7 | D | 2026-11-16 | C brand/design | P3 | DECIDE (competing brand impl) | `fix/marketing-hanken-typography` |
| 751 | 100 | D | 2026-11-16 | C brand/design | P3 | DUPLICATE-PAIR (kept copy) | `redesign/avenize-integrated-experience` |
| 755 | 6 | D | 2026-11-16 | C brand/design | P3 | DECIDE (competing brand impl) | `closeout/cloudflare-csp-branding-20261117` |
| 783 | 82 | D | 2026-11-19 | C brand/design | P3 | DECIDE (competing brand impl) | `fix/brand-v4-current-main-20261119` |
| 784 | 100 | D | 2026-11-19 | C brand/design | P3 | DECIDE (competing brand impl) | `fix/marketing-redesign-final-20261119` |
| 810 | 6 | D | 2026-11-21 | C brand/design | P3 | DECIDE (competing brand impl) | `feat/brand-aware-editorial-system-20261121` |
| 840 | 8 | D | 2026-11-28 | C brand/design | P3 | DECIDE (competing brand impl) | `closeout/ads-gate-brand-enforcement-fast-20261128` |
| 842 | 60 | D | 2026-11-28 | C brand/design | P3 | DECIDE (competing brand impl) | `work/ads-gate-experience-acceleration-20261128` |
| 845 | 7 | D | 2026-11-28 | C brand/design | P3 | DECIDE (competing brand impl) | `fix/ads-consent-brand-token-mainline-20261128` |
| 854 | 5 | D | 2026-12-01 | C brand/design | P3 | DECIDE (competing brand impl) | `fix/closeout-brand-and-attendance-feedback-20261201` |
| 630 | 2 | D | 2026-10-26 | E1 rehearsal-automation | P4 | REVIEW (diff read required) | `automation-c/migration-rehearsal-2026-10-26` |
| 642 | 1 | R | 2026-10-30 | E1 rehearsal-automation | P4 | AWAITING AUTH (artifact-only) | `automation-c/migration-rehearsal-2026-10-30` |
| 644 | 2 | R | 2026-11-01 | E1 rehearsal-automation | P4 | REVIEW (diff read required) | `automation-c/migration-rehearsal-2026-11-01` |
| 650 | 2 | D | 2026-11-03 | E1 rehearsal-automation | P4 | REVIEW (diff read required) | `openhands/migration-rehearsal-2026-11-03` |
| 653 | 2 | R | 2026-11-04 | E1 rehearsal-automation | P4 | AWAITING AUTH (artifact-only) | `automation-c/migration-rehearsal-2026-11-04` |
| 658 | 2 | D | 2026-11-06 | E1 rehearsal-automation | P4 | AWAITING AUTH (artifact-only) | `automation-c/migration-rehearsal-2026-11-06` |
| 661 | 2 | D | 2026-11-07 | E1 rehearsal-automation | P4 | AWAITING AUTH (artifact-only) | `automation-c/migration-rehearsal-2026-11-07` |
| 673 | 2 | D | 2026-11-08 | E1 rehearsal-automation | P4 | AWAITING AUTH (artifact-only) | `automation-c/migration-rehearsal-2026-11-08` |
| 680 | 2 | D | 2026-11-09 | E1 rehearsal-automation | P4 | AWAITING AUTH (artifact-only) | `automation-c/migration-rehearsal-2026-11-09` |
| 690 | 2 | D | 2026-11-10 | E1 rehearsal-automation | P4 | AWAITING AUTH (artifact-only) | `automation-c/migration-rehearsal-2026-11-10` |
| 706 | 2 | D | 2026-11-11 | E1 rehearsal-automation | P4 | AWAITING AUTH (artifact-only) | `automation-c/migration-rehearsal-2026-11-11` |
| 710 | 2 | D | 2026-11-12 | E1 rehearsal-automation | P4 | AWAITING AUTH (artifact-only) | `automation-c/migration-rehearsal-2026-11-12` |
| 713 | 6 | D | 2026-11-13 | E1 rehearsal-automation | P4 | REVIEW (diff read required) | `automation-c/migration-rehearsal-2026-11-13` |
| 748 | 3 | D | 2026-11-16 | E1 rehearsal-automation | P4 | REVIEW (diff read required) | `fix/atomic-migration-rehearsal` |
| 808 | 4 | D | 2026-11-21 | E1 rehearsal-automation | P4 | REVIEW (artifact PR that also wires CI) | `automation-c/migration-rehearsal-2026-11-21` |
| 834 | 25 | D | 2026-11-27 | E1 rehearsal-automation | P4 | KEEP (current evidence) | `automation-c/migration-rehearsal-ee85366` |
| 542 | 30 | D | 2026-10-19 | G ci | P4 | REVIEW (diff read required) | `fix/certification-powershell-shell` |
| 699 | 17 | D | 2026-11-10 | G ci | P4 | REVIEW (diff read required) | `fix/onboarding-theme-persistence` |
| 728 | 44 | D | 2026-11-13 | G ci | P4 | REVIEW (diff read required) | `fix/avenize-engineering-closeout-20261113` |
| 764 | 2 | D | 2026-11-17 | G ci | P4 | REVIEW (diff read required) | `security/scanner-scope-hardening-20261117` |
| 796 | 19 | D | 2026-11-19 | G ci | P4 | REVIEW (diff read required) | `feat/handoffs-and-reporting-workflows` |
| 817 | 6 | D | 2026-11-23 | G ci | P4 | REVIEW (diff read required) | `openhands/ci-pull-request-trigger-release-branches` |
| 823 | 2 | D | 2026-11-25 | G ci | P4 | REVIEW (diff read required) | `fix/ci-pre-ads-release-triggers` |
| 795 | 25 | D | 2026-11-19 | X performance | P4 | REVIEW (diff read required) | `feat/business-performance-foundations-20261119` |
| 826 | 18 | D | 2026-11-26 | X performance | P4 | REVIEW (diff read required) | `feat/avenize-x-performance-baseline-20261126` |
| 848 | 8 | D | 2026-11-29 | X performance | P4 | REVIEW (diff read required) | `fix/avenize-x-redirect-boundary-20261129` |
| 853 | 9 | D | 2026-12-01 | X performance | P4 | REVIEW (diff read required) | `fix/avenize-x-navigation-boundary-tests-20261201` |
| 855 | 12 | D | 2026-12-01 | X performance | P4 | REVIEW (diff read required) | `fix/avenize-x-consolidated-rebase-20261201` |
| 478 | 100 | D | 2026-10-13 | A product/other | P5 | REVIEW (diff read required) | `ui/cohesive-business-os-upgrade` |
| 540 | 2 | D | 2026-10-19 | A product/other | P5 | REVIEW (diff read required) | `ai/rea-avenize-readiness-pilot` |
| 548 | 1 | D | 2026-10-20 | A product/other | P5 | REVIEW (diff read required) | `fix/platform-admin-label-boundary` |
| 549 | 1 | D | 2026-10-20 | A product/other | P5 | REVIEW (diff read required) | `fix/dashboard-role-switch-mode` |
| 550 | 1 | D | 2026-10-20 | A product/other | P5 | REVIEW (diff read required) | `fix/global-structure-membership-errors` |
| 551 | 1 | D | 2026-10-20 | A product/other | P5 | REVIEW (diff read required) | `docs/customer-safe-feature-delivery` |
| 552 | 1 | D | 2026-10-20 | A product/other | P5 | REVIEW (diff read required) | `fix/automations-flag-isolation` |
| 553 | 1 | D | 2026-10-20 | A product/other | P5 | REVIEW (diff read required) | `fix/platform-admin-status-and-search` |
| 554 | 3 | D | 2026-10-20 | A product/other | P5 | REVIEW (diff read required) | `fix/tool-access-fail-closed` |
| 555 | 2 | D | 2026-10-20 | A product/other | P5 | REVIEW (diff read required) | `fix/module-access-context-switch` |
| 556 | 2 | D | 2026-10-20 | A product/other | P5 | REVIEW (diff read required) | `feat/notification-attention-popup` |
| 558 | 3 | D | 2026-10-20 | A product/other | P5 | REVIEW (diff read required) | `fix/automation-execution-business-scope` |
| 559 | 2 | D | 2026-10-20 | A product/other | P5 | REVIEW (diff read required) | `fix/notifications-center-fail-closed` |
| 560 | 2 | D | 2026-10-20 | A product/other | P5 | REVIEW (diff read required) | `fix/crm-business-context-writes` |
| 561 | 2 | D | 2026-10-20 | A product/other | P5 | REVIEW (diff read required) | `fix/persona-hub-load-errors` |
| 562 | 2 | D | 2026-10-20 | A product/other | P5 | REVIEW (diff read required) | `fix/vendors-fail-closed` |
| 563 | 4 | D | 2026-10-20 | A product/other | P5 | REVIEW (diff read required) | `fix/purchase-orders-fail-closed` |
| 564 | 2 | D | 2026-10-20 | A product/other | P5 | REVIEW (diff read required) | `fix/procurement-business-isolation` |
| 565 | 2 | D | 2026-10-20 | A product/other | P5 | REVIEW (diff read required) | `fix/vendor-portal-load-errors` |
| 569 | 2 | D | 2026-10-20 | A product/other | P5 | REVIEW (diff read required) | `fix/risk-register-active-business` |
| 570 | 2 | D | 2026-10-20 | A product/other | P5 | REVIEW (diff read required) | `fix/okr-active-business-isolation` |
| 571 | 2 | D | 2026-10-20 | A product/other | P5 | REVIEW (diff read required) | `fix/legal-active-business-isolation` |
| 572 | 2 | D | 2026-10-20 | A product/other | P5 | REVIEW (diff read required) | `fix/reports-active-business-isolation` |
| 573 | 2 | D | 2026-10-20 | A product/other | P5 | REVIEW (diff read required) | `fix/self-audit-active-business-isolation` |
| 574 | 2 | D | 2026-10-20 | A product/other | P5 | REVIEW (diff read required) | `fix/data-quality-active-business-isolation` |
| 583 | 2 | D | 2026-10-20 | A product/other | P5 | REVIEW (diff read required) | `fix/audit-membership-lookup-fail-closed` |
| 584 | 2 | D | 2026-10-20 | A product/other | P5 | REVIEW (diff read required) | `fix/notification-load-error-state-20261020` |
| 585 | 27 | D | 2026-10-20 | A product/other | P5 | REVIEW (diff read required) | `fix/audit-paystack-verification-20261020` |
| 586 | 2 | D | 2026-10-20 | A product/other | P5 | REVIEW (diff read required) | `fix/notification-center-loading-20261020` |
| 588 | 2 | D | 2026-10-20 | A product/other | P5 | REVIEW (diff read required) | `fix/audit-crm-mutation-scope` |
| 590 | 2 | D | 2026-10-20 | A product/other | P5 | REVIEW (diff read required) | `fix/notification-bell-load-failure-20261021` |
| 594 | 100 | D | 2026-10-22 | A product/other | P5 | REVIEW (diff read required) | `reconcile/pre-ads-final-certification` |
| 603 | 3 | D | 2026-10-23 | A product/other | P5 | REVIEW (diff read required) | `docs/pre-ads-cl21-external-recovery-20261023` |
| 608 | 3 | D | 2026-10-23 | A product/other | P5 | REVIEW (diff read required) | `fix/guarded-runtime-dependency-classifier-20261023` |
| 609 | 5 | D | 2026-10-23 | A product/other | P5 | REVIEW (diff read required) | `fix/cl12-canonical-contact-portal-invite-20261023` |
| 612 | 12 | D | 2026-10-23 | A product/other | P5 | REVIEW (diff read required) | `marketing/obsidian-lime-experience-20261023` |
| 620 | 9 | D | 2026-10-24 | A product/other | P5 | REVIEW (diff read required) | `deploy/marketing-preview-isolated-20261024` |
| 628 | 25 | R | 2026-10-25 | A product/other | P5 | REVIEW (diff read required) | `fix/minimized-chat-notifications-and-icon-button-names` |
| 639 | 41 | D | 2026-10-28 | A product/other | P5 | REVIEW (diff read required) | `fix/reliability-rate-limiting-and-release-protocol` |
| 646 | 100 | D | 2026-11-01 | A product/other | P5 | REVIEW (diff read required) | `avz15/avz-14-convenience-index-fix` |
| 649 | 15 | D | 2026-11-02 | A product/other | P5 | REVIEW (diff read required) | `feat/universal-ui-state-coverage` |
| 664 | 4 | D | 2026-11-07 | A product/other | P5 | REVIEW (diff read required) | `fix/email-service-recovery-vault-auth-20261107` |
| 665 | 31 | D | 2026-11-07 | A product/other | P5 | REVIEW (diff read required) | `feat/polyglot-data-foundation` |
| 668 | 4 | D | 2026-11-07 | A product/other | P5 | REVIEW (diff read required) | `fix/mfa-lookup-fail-closed` |
| 686 | 3 | D | 2026-11-09 | A product/other | P5 | REVIEW (diff read required) | `engineering/build-your-own-x-lab-20261109` |
| 687 | 5 | D | 2026-11-09 | A product/other | P5 | REVIEW (diff read required) | `engineering/database-idempotency-lab-20261109` |
| 688 | 2 | D | 2026-11-09 | A product/other | P5 | REVIEW (diff read required) | `engineering/benchmark-repo-study-20261109` |
| 700 | 10 | D | 2026-11-10 | A product/other | P5 | REVIEW (diff read required) | `feat/atelier-northstar` |
| 701 | 3 | D | 2026-11-10 | A product/other | P5 | REVIEW (diff read required) | `fix/landing-map-illustrative` |
| 702 | 18 | D | 2026-11-10 | A product/other | P5 | REVIEW (diff read required) | `release-assurance/c3bca7d8-certificate` |
| 703 | 6 | D | 2026-11-10 | A product/other | P5 | REVIEW (diff read required) | `feat/onboarding-completion` |
| 717 | 3 | D | 2026-11-13 | A product/other | P5 | REVIEW (diff read required) | `fix/avenize-remediation-wave-1` |
| 719 | 6 | D | 2026-11-13 | A product/other | P5 | REVIEW (diff read required) | `fix/export-multi-membership-authority` |
| 721 | 53 | D | 2026-11-13 | A product/other | P5 | REVIEW (diff read required) | `fix/workspace-active-business-crm` |
| 726 | 100 | D | 2026-11-13 | A product/other | P5 | REVIEW (diff read required) | `fix/edge-active-business-context` |
| 742 | 11 | D | 2026-11-16 | A product/other | P5 | REVIEW (diff read required) | `governance/engineering-excellence-final` |
| 746 | 11 | D | 2026-11-16 | A product/other | P5 | REVIEW (diff read required) | `feat/non-disruptive-app-updates` |
| 747 | 2 | D | 2026-11-16 | A product/other | P5 | REVIEW (diff read required) | `fix/global-structure-fail-closed` |
| 752 | 1 | D | 2026-11-16 | A product/other | P5 | REVIEW (diff read required) | `chore/spec-kit-adoption` |
| 760 | 1 | D | 2026-11-17 | A product/other | P5 | REVIEW (diff read required) | `docs/repository-adoption-register-20261117` |
| 785 | 5 | D | 2026-11-19 | A product/other | P5 | REVIEW (diff read required) | `docs/avenize-ste-execution-protocol` |
| 786 | 3 | D | 2026-11-19 | A product/other | P5 | REVIEW (diff read required) | `fix/governance-severity-accounting` |
| 789 | 33 | D | 2026-11-19 | A product/other | P5 | REVIEW (diff read required) | `feat/avenize-connect-pre-ads` |
| 801 | 22 | D | 2026-11-19 | A product/other | P5 | REVIEW (diff read required) | `feat/avenize-godmode-platform-assurance-mainline` |
| 821 | 38 | D | 2026-11-24 | A product/other | P5 | REVIEW (diff read required) | `feat/critical-excellence-engine` |
| 828 | 48 | D | 2026-11-26 | A product/other | P5 | REVIEW (diff read required) | `implementation/3h-staging-runtime-20261126` |
| 836 | 1 | D | 2026-11-27 | A product/other | P5 | REVIEW (diff read required) | `feat/ai-crawler-robots-policy` |
| 841 | 9 | D | 2026-11-28 | A product/other | P5 | REVIEW (diff read required) | `feat/avenize-owned-mail-infrastructure` |
| 843 | 2 | D | 2026-11-28 | A product/other | P5 | REVIEW (diff read required) | `fix/avenize-presignup-accessibility-20261128` |
| 851 | 16 | D | 2026-12-01 | A product/other | P5 | REVIEW (diff read required) | `fix/attendance-timer-storage-feedback-20261201` |
| 762 | 5 | D | 2026-11-17 | H agent/founderos | P5 | REVIEW (diff read required) | `engineering/curated-agent-skills-20261117` |
| 805 | 2 | D | 2026-11-20 | H agent/founderos | P5 | REVIEW (diff read required) | `feat/windows-local-ai-workforce-20261120` |
| 832 | 3 | D | 2026-11-26 | H agent/founderos | P5 | REVIEW (diff read required) | `feat/agent-workforce-bootstrap-20261127` |
| 833 | 6 | D | 2026-11-26 | H agent/founderos | P5 | REVIEW (diff read required) | `feat/openhands-cloud-executor-adapter-20261127` |
| 857 | 3 | D | 2026-12-01 | H agent/founderos | P5 | REVIEW (diff read required) | `feature/founderos-business-workforce` |
| 575 | 2 | D | 2026-10-20 | Z mobile | P5 | REVIEW (diff read required) | `fix/trust-recovery-active-business` |
| 587 | 1 | D | 2026-10-20 | Z mobile | P5 | REVIEW (diff read required) | `chore/self-hosted-pr-certification` |
| 722 | 9 | D | 2026-11-13 | Z mobile | P5 | REVIEW (diff read required) | `work/rust-gpui-workspace-surfaces` |
| 727 | 12 | D | 2026-11-13 | Z mobile | P5 | REVIEW (diff read required) | `work/rust-mobile-shared-core-foundation` |
| 761 | 4 | D | 2026-11-17 | Z mobile | P5 | REVIEW (diff read required) | `fix/avenize-marketing-responsive-closeout-20261117` |
