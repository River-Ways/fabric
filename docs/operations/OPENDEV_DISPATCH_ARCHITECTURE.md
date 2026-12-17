# OpenDev dispatch architecture

**Status: architecture only.** No task briefs exist yet, and no agent is
authorized to start. Two preconditions must be verified first (section 2).

This document defines *how* work would be distributed, not *what* each agent
does. Briefs are written only after the preconditions pass, because a brief
written against an unverified base is a collision waiting to happen.

---

## 1. Why this exists

This repository's history records repeated parallel-session collisions:

- two sessions built the same Design/Discovery layers simultaneously (Session 34/35);
- PRs #12/#13/#18 required consolidation because branches duplicated each other;
- five separate "a parallel commit landed mid-session" rebases;
- generated artifacts (`production_contract.json`, contract integrity seed,
  RPC/index manifests) conflicting because two agents regenerated them.

Adding seven concurrent agents without ownership rules repeats that at larger
scale. The rules below are derived from those incidents, not from theory.

## 2. Activation preconditions

### Precondition A — verified clean base

| Requirement | Current state |
| --- | --- |
| Working tree clean | **yes** (rewrite isolated on `wip/entitlement-policy-rewrite` @ `5caaeb1`) |
| Entitlement rewrite preserved, not discarded | **yes** — committed WIP branch, marked DO NOT MERGE / DO NOT APPLY |
| Frozen work not in any agent's base | required |
| Agents branch from `main`, never from a WIP or feature branch | required |

### Precondition B — OpenDev connection verified

Unconfirmed at time of writing. Each item must be answered before activation:

1. Does the instance have **write access** to `River-Ways/fabric`?
2. Can agents be **restricted from production operations** — deploy workflows,
   migrations against the live database, secret changes, Cloudflare/wrangler
   configuration?
3. Do agents **inherit the repository's review rules**, or only the prompt?
4. Is there an **audit trail** linking each PR to the agent and task that produced it?
5. Can branch protection be relied on to **block direct pushes to `main`**?
6. What is the agent's **default base branch**, and can it be forced to `main`?

If (2) cannot be answered yes, **do not activate**. An agent that can deploy
would breach every boundary held during this workstream.

## 3. File ownership

Ownership is by **path**, not by theme. A theme spanning two owners is split by
path, or one owner takes it and the other requests changes.

| Agent | Exclusive write scope | Explicitly out of scope |
| --- | --- | --- |
| 1 — Frontend quality, responsive UI | `src/styles/**`, `src/components/**`, `public/**` (except `robots.txt`, `sitemap.xml`, `llms.txt`, `_headers`) | any page logic, any migration |
| 2 — CRM and customer workflows | `src/pages/CRM.tsx`, `Leads.tsx`, `Quotes.tsx`, `Requests.tsx`, `Orders.tsx`, `src/lib/crm*`, `src/lib/demand*` | finance pages, migrations |
| 3 — Finance and operations | `src/pages/Finance*.tsx`, `Invoices.tsx`, `Payments.tsx`, `CashFlow.tsx`, `Budgets*`, `src/lib/payments*` | CRM pages, migrations |
| 4 — Onboarding and UX | `src/pages/Onboarding.tsx`, `Login.tsx`, `Signup.tsx`, `AuthCallback.tsx` | **`Join.tsx` — frozen (see section 4)** |
| 5 — Module integration and backend | `supabase/functions/**`, `src/lib/businessOS.ts` | **`supabase/migrations/**` — single owner, see section 6** |
| 6 — Security and authorization | **none — read-only** | writes nothing; produces findings |
| 7 — Independent QA and regression | `tests/**` (cross-cutting suites) | product code |

Agents 6 and 7 are deliberately read-only or test-only. A security reviewer that
edits the code it is reviewing is not a reviewer.

## 4. Frozen paths

No agent may modify these until the corresponding hold is lifted:

| Frozen | Reason |
| --- | --- |
| `accept_invite` function definition (in any migration) | independent review outstanding; `23505` error contract open |
| `invites` table shape; `invites.used_at` repair | same |
| `src/pages/Join.tsx` | invitation consumer; part of the same hold |
| notification creation path (`notifications`, `send_notification`, `create_notification`) | reachability investigation open |
| `supabase/migrations/**` touching any of the above | same |
| `wrangler.jsonc`, `cloudflare/**`, `vercel.json`, `.github/workflows/deploy*` | production configuration |
| `.env*`, secrets, provider settings | never agent-editable |

## 5. Shared generated artifacts — serialized, never concurrent

These files are **regenerated**, not edited. Two agents regenerating them
concurrently guarantees a conflict:

- `supabase/contract/production_contract.json`
- `supabase/migrations/*_contract_integrity_seed.sql`
- RPC / index / edge manifests
- `scripts/design_constitution_baseline.json`

**Rule:** only the integration step regenerates them, after merges are batched,
and only if regeneration is byte-identical on a second run. An agent that needs a
change in one of these files requests it; it does not run the generator.

## 6. Migration protocol

`supabase/migrations/**` has **one owner at a time**, assigned explicitly per
batch. Any other agent needing a migration submits a request with the intended
DDL, the target table, and evidence that it applies cleanly on a fresh chain.

Non-negotiable per migration:

- applies cleanly on a fresh `postgres:15` chain;
- idempotent on re-apply;
- no `CREATE TABLE IF NOT EXISTS` used to alter an existing table's shape —
  that is the exact silent no-op that produced the 14 column defects;
- production application is a separate, human-authorized step.

## 7. Agent contract

Every agent, for every task:

1. Branch from `main` only; name it `<agent>/<task-slug>`.
2. Verify the base and the staged file set **before** committing (section 9).
3. Stay inside its exclusive scope. A file outside scope is a request, not an edit.
4. Run the gates: typecheck, lint, unit tests, and any suite its change touches.
5. Open a PR with: what changed, why, the failing-before/passing-after evidence,
   the exact commands run, and known limitations.
6. Never merge. Never deploy. Never apply a migration. Never send an email or take
   a payment. Never alter a secret.
7. A skipped check is reported as skipped, never as passed.

## 8. Integration and review

- PRs are reviewed by a **different agent or a human** — never self-certified.
- Agent 7 (QA) verifies independently; its result is recorded separately from the
  author's claims.
- Merge order is serialized; the integration step regenerates shared artifacts
  after each batch and confirms determinism.

## 9. Commit safety (from a real failure)

A commit was once made on the wrong branch because a checkout was blocked by
uncommitted changes. Mandatory, before staging:

```bash
test "$(git branch --show-current)" = "<expected>" || echo "WRONG BRANCH"
git status --short        # staged set must be exactly what was intended
```

Also: do not end a shell command with a top-level `exit` in this environment; it
terminates the session.

## 10. Activation checklist

- [ ] Precondition A verified (clean base, rewrite preserved)
- [ ] Precondition B verified (write access, production restriction, review rules)
- [ ] Frozen paths communicated to every agent
- [ ] Ownership table acknowledged per agent
- [ ] Single migration owner named for the batch
- [ ] Artifact regeneration assigned to the integration step only
- [ ] Reviewer named, distinct from authors
