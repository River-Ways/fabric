# PR TRIAGE LEDGER — 2026-12-02

**Status:** first pass. Read-only. No PR was closed, merged, rebased or edited to
produce this document.
**Scope:** 100 open pull requests, of which 97 are non-Dependabot.
**Baseline:** `main` @ `ee85366`.

This is the queue for the merge-capacity work described in
`docs/architecture/FILE_OWNERSHIP_AND_BLAST_RADIUS.md` §6. It is a triage *queue*,
not a set of verdicts: most rows still require a diff read before anyone closes or
merges them.

---

## 1. Method, and what it can and cannot prove

For every open non-Dependabot PR:

1. Fetched the PR's changed-file list (GitHub `pulls/{n}/files`).
2. Fetched the full blob tree of the PR head (`git/trees/{sha}?recursive=1`) and of
   `main`.
3. Compared blob SHAs per changed file.

**What this proves:** if every changed file's blob equals `main`'s, the PR carries
nothing to land — it is content-superseded, definitively.

**What it does NOT prove:** blob *inequality* only means the PR's version is not
byte-identical to `main`'s. It says nothing about whether the PR's *intent* is
already satisfied; `main` may implement the same outcome differently. This
distinction decides §3.5.

**Known limits:**
- The files endpoint caps at 100 entries. Ten PRs show exactly 100 and are
  undercounted; their true size is unknown without pagination.
- No diff was read for 71 PRs. Their verdict is `REVIEW`, not a judgement.

---

## 2. Headline: the measurement disproved part of my own earlier framing

I previously described the backlog as "97 drafts, largely duplicates". The blob
comparison does not support "duplicates":

| Claim | Measured result |
|---|---|
| Content-superseded PRs (nothing left to land) | **0 of 97** |
| Partially landed (some files already identical on main) | 3 (#784, #756, #723) |
| Branches with any unique content | **97 of 97** |

These are **divergent competing implementations**, not copies. That is a harder
problem than deduplication: each contains work that exists nowhere else, so mass
closure would destroy real effort. The triage has to choose, not delete.

The merge-capacity conclusion stands unchanged — 280 files are still contended —
but the remedy is selection and harvesting, not cleanup.

---

## 3. Proven findings

### 3.1 One duplicate PR pair — #751 and #756 are the same branch

Both have head branch `redesign/avenize-integrated-experience` and head SHA
`6c25ad4a06`. Two PRs, one commit.

**Action:** close one (#751, the older record), keep the other. No work is lost.
This is the only proven-duplicate case in the backlog.

### 3.2 Eleven rehearsal PRs are policy-superseded, two are not

`automation-c/migration-rehearsal-*` branches each commit a generated artifact
(`.artifacts/migration-rehearsal.json` + a claim file) produced against whatever
`main` was on that date. Repository policy is that generated artifacts are
regenerated, never merged — otherwise every rebase conflicts on a file whose
content is a timestamp.

| PR | Date | Status |
|---|---|---|
| #834 | 2026-11-27, against `ee85366` | **KEEP** — the only rehearsal whose evidence matches current `main` |
| #732, #736, #739, #757, #774, #779, #802, #811, #818, #820, #822 | 2026-11-14 → 11-25 | **POLICY-SUPERSEDED** — evidence for a `main` that no longer exists |

Two PRs in this cluster are **not** pure evidence and must not be closed with the rest:

- **#808** also changes `.github/workflows/ci.yml`,
  `scripts/test_convergence_guards.sh` and `scripts/validate_convergence_plan.py`.
  That is CI wiring, not an artifact. It is a `REVIEW` item, and it is one of the
  more valuable ones — it is the change that makes the convergence guards block a
  merge instead of merely reporting.
- **#748** (`fix/atomic-migration-rehearsal`) changes the harness itself.

This correction matters: the first draft of this ledger listed #808 as
policy-superseded on the strength of its branch name. Checking the file list
disproved that. Classify by content, never by branch name.

### 3.3 The brand PRs are genuinely competing, not nested

#845 touches 7 files, all of which #842 also touches — which looks like
containment. It is not: **all 7 blobs differ between the two branches.**

| Shared file | #842 vs #845 |
|---|---|
| `AVENIZE-BRAND-CONSTITUTION.md` | differs |
| `scripts/check_brand_constitution.py` | differs |
| `src/components/CookieConsent.tsx` | differs |
| `src/lib/BrandingContext.tsx` | differs |
| `src/styles/app-brand-overrides.css` | differs |
| `src/styles/avenize-brand-final.css` | differs |
| `tests/frontend/lib/cloudflareConsentContract.test.ts` | differs |

Neither contains the other. Closing either discards a distinct implementation.
This is a **product decision** — which visual language ships — and it cannot be
resolved by an agent reading diffs.

### 3.4 #855 "consolidated-rebase" does not consolidate

`fix/avenize-x-consolidated-rebase-20261201` names itself as the consolidation of
the `avenize-x` work. Measured against the two branches it would consolidate:

| Compared with | Shared paths | Identical | Differ |
|---|---|---|---|
| #848 | 5 | 1 | 4 (`cloudflare-preview.yml`, `package.json`, 2 perf scripts) |
| #853 | 6 | 3 | 3 (evidence ledger, `package.json`, `performance-baseline.mjs`) |

It is a third variant, not a superset. Treating it as authoritative would silently
drop changes from the other two.

### 3.5 #846 — the only ready-for-review PR — is partly stale

`closeout/ads-gate-ui-fix-20261128`, 9 files, +19/−28. Read in full, it splits:

**Still needed** (verified against current `main`):
- `scripts/ensure-social-metadata.mjs` — `main` still does `root.pathname`; breaks on Windows.
- `scripts/normalize-production-domain.mjs` — same.
- `scripts/approve_convergence_plan.py`, `scripts/validate_convergence_plan.py`,
  `scripts/verify-deploy-env.mjs` — same class of path handling.
- `tests/frontend/lib/accessibleButtonNames.test.ts` — `rm -rf` via `execFileSync`
  replaced with `rmSync` (Windows-portable).

**Already landed, differently:**
- `src/pages/LandingCanonical.tsx` — the PR removes `av-home-category` from the
  kicker paragraph. On `main` that class is **already gone**; the line has been
  rewritten to `av-home-kicker` with different copy. Merging this hunk would
  conflict or revert.

**Verdict: HARVEST.** Extract the five script fixes plus the test fix onto a fresh
branch off `main`; drop the `LandingCanonical.tsx` hunk; close #846 with a link to
the replacement. This is the smallest high-confidence merge available and it
unblocks Windows local certification.

---

## 4. Queue

| Queue | Contents | Count |
|---|---|---|
| **P1** | Database, security, tenant isolation, RLS, payroll/billing correctness, convergence guards | 29 |
| **P2** | Ads Gate: release blockers, consent, analytics, Cloudflare | 10 |
| **P3** | Brand and appearance (blocked on the §3.3 decision) | 11 |
| **P4** | CI, platform, rehearsal automation, performance harness | 24 |
| **P5** | Product features, docs, mobile, agent workforce | 23 |

**Recommended order: P4 → P1 → P2 → P3 (after the brand decision) → P5.**

P4 first is deliberate: closing 13 policy-superseded PRs and one duplicate takes
the count from 97 to 83 with no engineering judgement and no risk, and shrinks the
surface every later queue has to reason about.

---

## 5. Immediate actions

1. **Close #756 or #751** — same branch, same head SHA. Keep one.
2. **Close the 11 stale rehearsal PRs** (#732, #736, #739, #757, #774, #779, #802,
   #811, #818, #820, #822), citing §3.2. Keep #834 and #808.
3. **Harvest #846** — branch from `main`, apply the 5 script fixes + the test fix,
   verify on Linux and Windows, close #846.
4. **Decide the brand language** — one named decision selecting between the
   #842 / #845 / #840 / #810 / #783 / #784 mechanisms. Until it is made, P3 cannot
   start and the token consolidation has no target value.
5. **Review P1 in descending risk**: #723 (88 files, workspace authorization),
   #725 (financial authorization/settlement), #724 (payroll reconciliation),
   #790 / #767 / #768 / #769 (tenant RPC guards and replay).

After 1–3 the count is 84 and the queue is small enough to review one PR at a time.

---

## 6. What this ledger does not authorise

- Closing a PR without reading its diff. `REVIEW` means "not yet judged".
- Merging anything. No PR here has been verified against the full local gate on
  its own head.
- Rebasing `redesign/avenize-integrated-experience` or any long-lived branch. The
  directive requires inspection before transplanting, never automatic rebase or
  discard.
- Treating #855 as authoritative because of its name (§3.4).

---

## 7. Full table

`D` = draft, `R` = ready for review. `POLICY-SUPERSEDED` and `DUPLICATE-PR` are
proven; `HARVEST` and `DECIDE` are scoped in §3; `REVIEW` is unjudged.

| # | files | state | opened | cluster | queue | verdict | branch |
|---|---|---|---|---|---|---|---|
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
| 769 | 9 | D | 2026-11-17 | E2 convergence | P1 | REVIEW (diff read required) | `fix/convergence-order-check-fail-closed-20261117` |
| 770 | 1 | D | 2026-11-17 | E2 convergence | P1 | REVIEW (diff read required) | `fix/ci-run-convergence-guards-20261117` |
| 827 | 14 | D | 2026-11-26 | E2 convergence | P1 | REVIEW (diff read required) | `fix/convergence-provenance-pinning-20261126` |
| 829 | 3 | D | 2026-11-26 | E2 convergence | P1 | REVIEW (diff read required) | `fix/convergence-provenance-target-consistency-20261126` |
| 850 | 5 | D | 2026-12-01 | E2 convergence | P1 | REVIEW (diff read required) | `openhands/689-shallow-history-provenance-control` |
| 772 | 100 | D | 2026-11-17 | B ads-gate | P2 | REVIEW (diff read required) | `release/ads-gate-integrated-candidate-20261117` |
| 776 | 5 | D | 2026-11-18 | B ads-gate | P2 | REVIEW (diff read required) | `feat/ads-gate-command-center-20261118` |
| 778 | 100 | D | 2026-11-18 | B ads-gate | P2 | REVIEW (diff read required) | `integration/ads-gate-product-workflows-20261118` |
| 846 | 9 | R | 2026-11-28 | B ads-gate | P2 | HARVEST (partly stale, partly still needed) | `closeout/ads-gate-ui-fix-20261128` |
| 800 | 4 | D | 2026-11-19 | B consent | P2 | REVIEW (diff read required) | `fix/beta-feedback-analytics-tenant-isolation-final` |
| 804 | 2 | D | 2026-11-20 | B consent | P2 | REVIEW (diff read required) | `fix/meeting-recording-explicit-consent-20261120` |
| 847 | 23 | D | 2026-11-28 | B consent | P2 | REVIEW (diff read required) | `fix/google-tag-consent-recovery-20261129` |
| 849 | 9 | D | 2026-11-30 | B consent | P2 | REVIEW (diff read required) | `fix/marketing-gtm-consent-routing-20261130` |
| 773 | 9 | D | 2026-11-17 | G cloudflare | P2 | REVIEW (diff read required) | `fix/cloudflare-worker-preview-config-20261117` |
| 852 | 5 | D | 2026-12-01 | G cloudflare | P2 | REVIEW (diff read required) | `fix/cloudflare-pr-secret-isolation-20261201` |
| 744 | 7 | D | 2026-11-16 | C brand/design | P3 | DECIDE (competing brand impl) | `fix/marketing-hanken-typography` |
| 751 | 100 | D | 2026-11-16 | C brand/design | P3 | DUPLICATE-PR (same head SHA) | `redesign/avenize-integrated-experience` |
| 755 | 6 | D | 2026-11-16 | C brand/design | P3 | DECIDE (competing brand impl) | `closeout/cloudflare-csp-branding-20261117` |
| 756 | 77 | D | 2026-11-16 | C brand/design | P3 | DUPLICATE-PR (same head SHA) | `redesign/avenize-integrated-experience` |
| 783 | 82 | D | 2026-11-19 | C brand/design | P3 | DECIDE (competing brand impl) | `fix/brand-v4-current-main-20261119` |
| 784 | 100 | D | 2026-11-19 | C brand/design | P3 | DECIDE (competing brand impl) | `fix/marketing-redesign-final-20261119` |
| 810 | 6 | D | 2026-11-21 | C brand/design | P3 | DECIDE (competing brand impl) | `feat/brand-aware-editorial-system-20261121` |
| 840 | 8 | D | 2026-11-28 | C brand/design | P3 | DECIDE (competing brand impl) | `closeout/ads-gate-brand-enforcement-fast-20261128` |
| 842 | 60 | D | 2026-11-28 | C brand/design | P3 | DECIDE (competing brand impl) | `work/ads-gate-experience-acceleration-20261128` |
| 845 | 7 | D | 2026-11-28 | C brand/design | P3 | DECIDE (competing brand impl) | `fix/ads-consent-brand-token-mainline-20261128` |
| 854 | 5 | D | 2026-12-01 | C brand/design | P3 | DECIDE (competing brand impl) | `fix/closeout-brand-and-attendance-feedback-20261201` |
| 732 | 2 | D | 2026-11-14 | E1 rehearsal-automation | P4 | POLICY-SUPERSEDED | `automation-c/migration-rehearsal-2026-11-14` |
| 736 | 2 | D | 2026-11-15 | E1 rehearsal-automation | P4 | POLICY-SUPERSEDED | `automation-c/migration-rehearsal-2026-11-15` |
| 739 | 2 | D | 2026-11-16 | E1 rehearsal-automation | P4 | POLICY-SUPERSEDED | `automation-c/migration-rehearsal-2026-11-16` |
| 748 | 3 | D | 2026-11-16 | E1 rehearsal-automation | P4 | REVIEW (diff read required) | `fix/atomic-migration-rehearsal` |
| 757 | 2 | D | 2026-11-17 | E1 rehearsal-automation | P4 | POLICY-SUPERSEDED | `automation-c/migration-rehearsal-2026-11-17` |
| 774 | 2 | D | 2026-11-18 | E1 rehearsal-automation | P4 | POLICY-SUPERSEDED | `automation-c/migration-rehearsal-2026-11-18` |
| 779 | 2 | D | 2026-11-19 | E1 rehearsal-automation | P4 | POLICY-SUPERSEDED | `automation-c/migration-rehearsal-2026-11-19` |
| 802 | 2 | D | 2026-11-20 | E1 rehearsal-automation | P4 | POLICY-SUPERSEDED | `automation-c/migration-rehearsal-2026-11-20` |
| 808 | 4 | D | 2026-11-21 | E1 rehearsal-automation | P4 | REVIEW (artifact PR that also wires CI) | `automation-c/migration-rehearsal-2026-11-21` |
| 811 | 2 | D | 2026-11-22 | E1 rehearsal-automation | P4 | POLICY-SUPERSEDED | `automation-c/migration-rehearsal-2026-11-22` |
| 818 | 2 | D | 2026-11-23 | E1 rehearsal-automation | P4 | POLICY-SUPERSEDED | `automation-c/migration-rehearsal-2026-11-23` |
| 820 | 2 | D | 2026-11-24 | E1 rehearsal-automation | P4 | POLICY-SUPERSEDED | `automation-c/migration-rehearsal-2026-11-24` |
| 822 | 4 | D | 2026-11-25 | E1 rehearsal-automation | P4 | POLICY-SUPERSEDED | `automation-c/migration-rehearsal-4c2f856` |
| 834 | 25 | D | 2026-11-27 | E1 rehearsal-automation | P4 | KEEP (current evidence) | `automation-c/migration-rehearsal-ee85366` |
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
| 727 | 12 | D | 2026-11-13 | Z mobile | P5 | REVIEW (diff read required) | `work/rust-mobile-shared-core-foundation` |
| 761 | 4 | D | 2026-11-17 | Z mobile | P5 | REVIEW (diff read required) | `fix/avenize-marketing-responsive-closeout-20261117` |
