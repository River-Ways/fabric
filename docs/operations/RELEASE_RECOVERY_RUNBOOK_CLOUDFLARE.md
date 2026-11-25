# Avenize Release Recovery Runbook (Cloudflare Workers)

Status: **UNREHEARSED.** Every command below is written against the repository's
actual configuration, but no step has been executed against production. Read the
"Rehearsal prerequisites" section before relying on this under pressure.

## 1. Which path is authoritative

Cloudflare Workers is the production serving path. Vercel production deployments
are disabled (`vercel.json` sets `git.deploymentEnabled: false`, `DEPLOY.md`
records "Vercel — disabled for production deployments").

Consequence: **Vercel's instant-rollback affordance is not available to this
application.** Any recovery plan that assumes it is invalid. The supported
mechanisms are the ones in this document.

## 2. What "a release" actually is

There are two independently-versioned things, and confusing them is the main
recovery hazard:

| Component | What it is | How it is released | Can it be reverted alone? |
|---|---|---|---|
| Frontend + Worker | `dist/` uploaded as a Worker version | `npm run deploy:cloudflare` | Yes — Cloudflare keeps prior versions |
| Database schema | `supabase/migrations/*.sql` | applied out of band | **No** — forward repair only |

A frontend rollback does not undo a migration. A migration rollback is not
automatic and must never be attempted blindly (section 6).

## 3. Before any promotion: capture the identity of the previous version

The single most important preparatory step. Without the previous version ID,
"roll back" has no target.

**This is now automated (gap R1 closed).** `cloudflare-production.yml` runs
`Capture rollback target` **before** `Build and deploy to Cloudflare` — the only
moment the previous version is still the current one — and appends the result to
`docs/operations/RELEASE_ROLLBACK_TARGETS.json`. The step is
`continue-on-error: true` on purpose: a missing target degrades recovery, it does
not justify blocking an otherwise-ready deploy. The run summary shows the target
at promotion time.

```bash
# The most recent captured target.
python3 -c "import json;d=json.load(open('docs/operations/RELEASE_ROLLBACK_TARGETS.json'));\
e=[x for x in d['entries'] if x.get('previous_version_id')];print(e[-1] if e else 'NONE CAPTURED')"
```

The capture reads `deployments status`, which reports what is **currently
serving**. This matters: `versions list` lists the ten most recent versions,
which is not the same question — the newest version is not necessarily the one
deployed. Use `versions list` only when resolving a target by hand.

### If no target was captured

An entry can exist with `previous_version_id: null`; its `note` field says why.
A failed capture also carries `last_known_good_version_id` from an earlier
successful promotion — prefer that over guessing. Resolve by hand:

```bash
npx --yes wrangler@4.133.0 deployments list --config wrangler.jsonc
npx --yes wrangler@4.133.0 versions list --config wrangler.jsonc
```

Tie the version back to a reviewed commit before trusting it: the promotion
records the source SHA and the bundle carries `VITE_GIT_SHA`.

## 4. Health checks after promotion

`cloudflare-production.yml` runs `verify-production is live (fails if
unverified)` → `VERIFY_CLOUDFLARE_LIVE=1 node scripts/verify-cloudflare-production.mjs`.

What that verifier does and does not cover:

- It asserts **configuration**: `wrangler.jsonc` shape, Worker asset handling,
  cache headers, and that the workflows still run their artifact checks.
- It asserts **live HTTP**: status codes and selected security headers on
  specific URLs.
- It does **not** pin which artifact is live. It cannot detect "the new version
  deployed but is the wrong build". Bundle identity must be checked separately
  by comparing the live `/assets/index-*.js` name against a local build
  (the repository already uses this technique elsewhere).

## 4a. Confirming WHICH build is live (gap R4)

Status and header checks cannot tell "the deploy published the artifact we
built" from "the deploy published something else and the site still answers
200". The live verifier now reads the **commit identity** out of the served
bundle and compares it with the commit under test.

**A content-hash comparison does not work here.** The bundle embeds
`VITE_GIT_SHA` (rendered as "App version"), so the same source produces
different bytes — and therefore a different chunk name — for every commit.
Measured: one unchanged tree built with two different `VITE_GIT_SHA` values
produced `index-UbsF6iFk.js` and `index-BCzHtqUd.js`, and 322 of 196 chunk names
differed across the two builds. Comparing hashes would report a mismatch on
every correct deploy.

```bash
VERIFY_CLOUDFLARE_LIVE=1 EXPECTED_DEPLOY_SHA=$(git rev-parse HEAD) \
  node scripts/verify-cloudflare-production.mjs
```

### Finding: production carries no commit identity (2026-10-28)

The live bundle reports `App version: development`, i.e. it was built **without**
`VITE_GIT_SHA`. Combined with the promotion workflow's history — **all 40 runs
failed**, each in 6–10 seconds (the Actions runner outage), so it has never
successfully deployed — the live artifact was produced by some other path.

Consequences for recovery:

- The live build cannot be tied to a reviewed commit from the artifact alone.
- Do not assume production matches `main`. A comparison of shared lazy-chunk
  names found only 22 of 188 in common, which is consistent with either an older
  build or a differently-configured one; it is **not** proof of staleness, because
  build-environment differences also change every chunk name.
- Before any rollback, establish what is actually live by other means
  (Cloudflare deployment history, the release ticket, or the operator who
  promoted it).

**Owner action:** make the promotion path the only way production is built, and
ensure `VITE_GIT_SHA` is set, so identity is verifiable. Until then the honest
statement is: production's provenance is unverifiable from the artifact.

## 5. Rolling back the frontend

Cloudflare Workers keeps previous versions, so recovery is a redeploy of a known
good version rather than a rebuild.

```bash
# 1. List versions and identify the last known-good id (from section 3).
npx --yes wrangler@4.133.0 versions list --config wrangler.jsonc

# 2. Re-point production at it.
npx --yes wrangler@4.133.0 rollback <VERSION_ID> --config wrangler.jsonc

# 3. Re-run the live verifier against the restored version.
VERIFY_CLOUDFLARE_LIVE=1 node scripts/verify-cloudflare-production.mjs
```

If `rollback` is unavailable in the installed wrangler version, the equivalent is
to check out the known-good commit and re-run `npm run deploy:cloudflare` — that
rebuilds and redeploys, which is slower but deterministic.

## 6. Database recovery: forward repair, not reversal

Do **not** attempt to reverse a migration that has run in production. An applied
migration may already have backfilled or deleted data; reversing the DDL does not
restore it and can destroy the only copy.

The supported shape is a reviewed **forward** migration:

1. Write a new migration that corrects the state.
2. Rehearse it against a disposable postgres:15 built from the real chain
   (`scripts/check_migration_apply.py` refuses a dirty database — start empty).
3. Verify it is idempotent by applying it twice.
4. Apply it through the same path as any other migration.

Expansion-phase changes (added columns, added nullable tables, added indexes) are
safe to leave in place during a frontend rollback: old code ignores them. This is
the reason schema changes must ship in expand→migrate→contract order — a
destructive change in the same release as the feature removes the rollback option
entirely.

## 7. Pausing background work without losing jobs

Recurring work runs through pg_cron. To stop it without discarding queued work:

```sql
-- Inspect first.
select jobid, jobname, schedule, active from cron.job;

-- Pause a job by name rather than unscheduling it, so the definition survives.
select cron.alter_job((select jobid from cron.job where jobname = '<name>'), active => false);
```

Automation work is durable in `automation_runs` with a dead-letter path, so
pausing the executor does not lose in-flight jobs; they resume when the executor
is re-enabled. Do not delete rows from `automation_runs` to "clear" a problem.

## 8. Payment and webhook reconciliation

A rollback does not un-send a provider callback. After any release recovery:

1. Confirm the webhook still answers correctly (an unsigned POST must be
   rejected with 401 — that is the signature gate working).
2. Compare `payment_transactions` against the Paystack dashboard for the window.
3. A ledger row stuck in `processing` means the provider never confirmed
   settlement; re-verification against the provider is the source of truth, not
   the local row.
4. The transition trigger makes `success -> pending` impossible, so a
   double-credit cannot be manufactured by replaying a webhook. Replays are
   absorbed by the `(provider, event_id)` uniqueness constraint.

## 9. Who authorizes recovery, and what evidence is kept

- Frontend rollback: release operator, recorded in the release ticket with the
  version id restored from and to.
- Forward migration: requires review before application; it is a schema change
  and follows the normal migration path.
- Evidence to retain: the promotion commit SHA, the previous and restored Worker
  version ids, the verifier output, and the bundle name observed live.

## 10. Rehearsal prerequisites (must be satisfied before this is trusted)

| # | Prerequisite | Why |
|---|---|---|
| R1 | ~~Record the previous Worker version id during promotion~~ **CLOSED** — automated by `Capture rollback target` + `RELEASE_ROLLBACK_TARGETS.json` | Otherwise rollback has no target |
| R2 | Rehearse `wrangler rollback` against a non-production Worker | Untested recovery is a plan, not a capability |
| R3 | Confirm `CLOUDFLARE_API_TOKEN` scope permits `versions`/`rollback` | A token that can deploy may not be able to roll back |
| R4 | ~~Add a bundle-identity assertion to the live verifier~~ **CLOSED (as commit identity)** — see section 4a | Detects "deployed the wrong build" |
| R5 | Document the migration set currently applied in production | Defines what a forward repair starts from |

Until R2–R5 are done, the honest statement is: **the frontend can be rolled back
with a supported mechanism, the target is now recorded automatically, and the
rollback itself has never been exercised here.**

## 11. What this runbook does not claim

- It does not claim zero downtime. A Worker redeploy is a new version swap and
  normally needs no maintenance window, but that has not been measured.
- It does not claim the database can be rolled back. It cannot.
- It does not claim a recovery time objective. No timed rehearsal has been run,
  so any RTO figure would be invented.
