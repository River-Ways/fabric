# Populated-Data Convergence Certification

Date: 2026-10-23
Status: **rehearsal complete; NOT AUTHORIZED for production**
Release decision: **NO-GO**
Production freeze: **active** (480 applied migrations, no writes, no deployment)

## What the schema-only rehearsal could not see

The previous rehearsal restored a schema with no rows. Two drift classes are
invisible in that condition and both are material.

### Class 1 — `NOT NULL` columns without a default

59 columns across 30 existing tables are `NOT NULL` with no default. Adding such
a column to a table that already holds rows fails outright. The generator
previously handled this by *dropping the constraint*, which made the plan apply
cleanly while leaving the column nullable where the contract says it is not.

Measured on populated data:

| | Before fix | After fix |
| --- | --- | --- |
| Columns `NOT NULL` in the contract but nullable after converge | 114 | **0** |

The fix applies the constraint in three phases per column:

```sql
ALTER TABLE public.t ADD COLUMN IF NOT EXISTS c <type>;
UPDATE public.t SET c = <placeholder> WHERE c IS NULL;
ALTER TABLE public.t ALTER COLUMN c SET NOT NULL;
```

The placeholder is type-appropriate but **not business-correct**. All 59 are
listed in `plan/01_backfill_review.txt` and each needs a reviewed value before a
production apply.

### Class 2 — columns that exist in both states but disagree

259 columns exist in production *and* in the intended state with different
definitions. The plan adds absent objects and does not alter existing columns, so
these remain:

| Drift | Count |
| --- | --- |
| nullability differs | 169 |
| default differs | 80 |
| data type differs | 35 |

The 35 type changes include genuinely lossy ones:

| Column | Production | Intended | Risk |
| --- | --- | --- | --- |
| `creditors.created_at` | `timestamptz` | `timestamp` | discards timezone |
| `tasks.due_date` | `timestamptz` | `date` | discards time of day |
| `lease_agreements.advance_months` | `numeric` | `int4` | truncates fractional months |
| `sales_orders.order_number` | `int8` | `int4` | narrows range |
| `businesses.billing_cycle` | enum | `text` | loses type constraint |

These are **not** addressed by the current plan and are reported as residual
drift, not as defects. Each needs its own reviewed decision.

## Populated rehearsal results

Fixture data is generated, not taken from production. It reproduces
multi-tenancy, real foreign-key relationships and non-null values in existing
columns; it does not reproduce production value distributions.

| Check | Result |
| --- | --- |
| Contract objects satisfied | **1214 / 1214** |
| Columns converged (added) | 1399 |
| Columns regressed (were correct, plan changed them) | **0** |
| Tables with row loss | **0** of 177 |
| Staff rows orphaned from their business | **0** |
| Tables with RLS enabled | **580 / 580** |
| Residual pre-existing drift | 259 (listed above) |
| Residual errors on apply | **0** |

Fixture coverage was partial: 177 tables populated, 15 of the 30 hazard tables
seeded. The other 15 could not be populated by the generator, so the three-phase
backfill path is untested on them.

## Backup and restore evidence

| Measure | Value |
| --- | --- |
| Backup format | `pg_dump -Fc` (custom, compressed) |
| Dump size | 4,327,128 bytes |
| Dump SHA256 | `126d0393768b942b3969b2beea6722f6975b4f193246cf6b82c0543a02fda034` |
| Backup duration | < 1 s |
| Restore duration | **6 s** |
| Restore errors | **0** |
| Object counts matched | relations, functions, policies, triggers, columns — all OK |
| Row counts matched | 580 / 580 tables |
| Schema fingerprint | `61ee585d26633e80dd6feffe51aa1509` — identical source and restored |

### Rollback limitations

This is a **forward-only** plan. `DROP COLUMN` reverses a column addition, but
not:

- The backfilled values in the 59 placeholder columns. Once written, the
  original `NULL` state is not recoverable from the database.
- Any type change that truncates data (`numeric` → `int4`,
  `timestamptz` → `date`).
- Data written by the application between apply and rollback.

Restoring the dump returns the database to its pre-apply state but discards
anything written after the backup was taken. The measured restore window is 6
seconds for this dataset; production volume would be larger.

## Release-candidate reconciliation

The convergence work is on `docs/production-readonly-reconnaissance`, which
already contains every commit from `release/pre-ads-final-certification`
(verified by ancestry: 0 commits missing).

All 60 `zz*` closure migrations are present, and their effects are confirmed in
the converged database:

| Closure | Function or object | Present |
| --- | --- | --- |
| RPC role authorization | `assert_business_access` | yes |
| Privileged function exposure | `user_is_admin` | yes |
| Tenant RPC authorization | `user_in_business` | yes |
| Payment settlement | `settle_verified_paystack_payment` | yes |
| Security events | `my_security_events` | yes |
| Platform admin | `is_riverways_admin` | yes |
| Audit integrity | `security_audit_log` table | yes |

`20260914190000_harden_mass_assignment_column_privileges.sql` is present.

## Retired artifacts

The earlier convergence approach — replaying the 13 reviewed migrations, or the
23-migration variant — is **withdrawn from release consideration**. Its premise
is invalid: production's 480-row ledger shares only 20 filenames with the 490
repository files, so replaying files cannot reproduce recorded history. The
migrations themselves and the rehearsal document are retained for audit.

## Deployment approval package

| Item | Value |
| --- | --- |
| Candidate branch | `docs/production-readonly-reconnaissance` |
| Candidate SHA | `8ad6a4b` (superseded by this commit) |
| Plan manifest | `.artifacts/convergence-recovery/convergence_manifest.json` |
| Baseline dump SHA256 | `1738fc470c8966f83411df686cdbf3ab80360768f4669b2513db5783d0d79d5a` |
| Contract SHA256 | recorded in the manifest |
| Stage checksums | recorded per stage in the manifest |
| Execution estimate | see below |

### Execution estimate

| Stage | Statements | Estimate |
| --- | --- | --- |
| 00 prerequisites | 1 | instant |
| 01 columns | 1060 | scales with table size; 59 backfill `UPDATE`s scan whole tables |
| 02 tables and views | 1607 | mostly instant; index creation dominates |
| 03 functions | 2784 | instant |
| Repeat passes | up to 4 | converges when a pass changes nothing |

The backfill `UPDATE`s are the only statements whose cost grows with production
data volume. They could not be timed against production-scale data because no
production data copy was available.

### Recovery procedure

1. Take a `pg_dump -Fc` backup; record its SHA256.
2. Verify a restore into an isolated database and compare the fingerprint.
3. Apply stages in order, repeating until a pass changes nothing.
4. Verify with `scripts/check_contract_against_db.py`.
5. If the apply fails or verification does not pass, restore from the backup.
6. Rollback is forward-only; see the limitations above.

## Explicit unresolved risks

1. **No production data copy was available.** All populated testing used
   generated fixtures. Production value distributions, row volumes and real
   referential patterns remain untested.
2. **59 placeholder backfills are not business-correct.** Each needs a reviewed
   value.
3. **259 columns carry pre-existing drift the plan does not address**, including
   35 type changes, some lossy.
4. **15 of 30 hazard tables were not populated**, so the backfill path is
   untested on them.
5. **Backup evidence is from a fixture database, not production.** Production
   backup and restore has not been demonstrated.
6. **The migration lineage history is inferred, not proven.** The schema
   measurements are decisive; the account of *how* each historical migration ran
   would require production execution records, which are not available.

## What would close the remaining gaps

The single highest-value action is a sanitized, isolated copy of production
data, which would convert items 1, 4 and 5 from untested to tested. Per the
reviewer's conditions: encrypted backup, restored into an isolated environment,
sensitive records masked, realistic relationships and row counts preserved,
outbound email, webhooks, payments and scheduled jobs disabled, least-privilege
access, short retention and documented cleanup.

**No production writes, deployments, billing changes or security-rule changes
were made in producing this report.**
