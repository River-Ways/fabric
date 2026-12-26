# Ads Gate F-02 — Durable Conversion Identity

**Status: PREPARED, NOT APPLIED.**
**Migration:** `supabase/migrations_pending/20261225190000_conversion_identity.sql`
**Privilege closure:** `supabase/migrations_pending/zzzzzzzzzzzzzzzzzzzzzzzzz_conversion_claim_grants.sql`
**Database suite:** `tests/database/45_conversion_identity.sql` (written, not run, not wired)
**Baseline:** `abe74d4` plus the F-01 fix `8f40978`
**F-02 change set:** `73204fc54395b19d03fefa41c5f852cf2181eb8f`
**Decision:** Ads Gate remains **NO-GO**. F-02 is *implemented and locally
verified*, not independently certified, and cannot be certified until the
migration is reviewed, applied and the database suite runs.

---

## 1. What problem this removes

F-01 stopped a conversion being reported on payment truth alone. It did not stop
the *same* conversion being reported repeatedly. Before this change, duplicate
suppression was entirely client-local:

| Mechanism | Location | What defeats it |
| --- | --- | --- |
| `sessionStorage` key per reference | `src/lib/metaPixel.ts` | a second tab; cleared storage |
| in-memory `Set` | `src/lib/payments.ts` | a reload; a new tab; another browser |

So a real purchase observed twice produced two `Purchase` events. Advertising
revenue was over-counted, which misallocates spend against revenue that did not
happen. Over-counting is the failure this table exists to prevent.

---

## 2. The identity

```
(provider, reference)
```

- `reference` is the provider's own transaction reference — the only identifier
  both Avenize and the provider agree on.
- `provider` scopes it because two providers can issue the same string. Paystack
  `ref_123` and Paddle `ref_123` are different payments.
- `business_id` is **deliberately not** part of the key. If it were, the same
  reference could be claimed once per tenant, which is exactly the hole the key
  must close. The business is recorded on the row and returned with an
  `already_claimed` response so a cross-tenant reuse surfaces as
  `already_reported_other_business` rather than a silent success.

One purchase → one row → at most one report.

---

## 3. How blocking and retry stay safe

The claim is only attempted **after** eligibility passes:

```
evaluate payment + ledger + entitlement  →  ineligible? stop, no claim
                                         →  eligible? claim, then report only if claimed
```

Consequences, each covered by a test:

| Situation | Row created? | Reported? |
| --- | --- | --- |
| Payment succeeded, no entitlement | no | no — a later real activation can still claim |
| Entitlement active, different business | no | no |
| Eligible, first claim | **yes** | yes |
| Eligible, second tab / reload / concurrent call | no (identity spent) | no |
| Claim RPC unavailable (migration not applied) | no | no — fail closed |

**The claim is not released on failure.** If the browser claims and the
measurement request is then blocked by an ad blocker, that conversion is lost.
This is deliberate: under-reporting is recoverable from the payment ledger,
over-reporting spends real ad budget against revenue that did not happen. An
expiry window would reintroduce double-counting after expiry and was rejected.

---

## 4. Concurrency

`claim_purchase_conversion` performs a single statement:

```sql
insert into public.conversion_claims (...) values (...)
on conflict (provider, reference) do nothing
returning id
```

PostgreSQL serialises concurrent inserters on the unique index. The first
committed insert returns an id; every concurrent caller blocks until it can see
that commit, then inserts nothing and receives `already_claimed`. Exactly one
caller is ever told `claimed`, so exactly one report is emitted — no advisory
locks and no application-level check is involved.

A duplicate webhook does **not** participate: the webhook has no browser, so if
it claimed, the identity would be spent and the real browser could never report.
`tests/frontend/lib/conversionIdentity.test.ts` asserts the webhook path contains
no claim call.

---

## 5. Deploy order (matters)

The edge function now requires a successful claim before it will authorise a
report. That makes the order mandatory:

1. Apply the migration (and the privilege closure in the same transaction set).
2. Deploy `paystack-verify`.
3. Run `45_conversion_identity.sql` and wire it into `scripts/verify-local-ci.sh`.

Reversing 1 and 2 suppresses **every** conversion, because
`claim_purchase_conversion` does not exist and the gate fails closed. That is the
intended direction of failure but it is a silent commercial stop, so the order is
not optional. The server logs `[ads-gate] conversion claim failed` when it
happens, and the client logs
`[ads-gate] purchase conversion suppressed { claim: 'unavailable' }`.

---

## 6. Rollback

The migration is additive: one new table, two new functions, no change to any
existing object. Nothing reads it except `paystack-verify`.

**To roll back after application:**

```sql
begin;
drop function if exists public.list_business_conversions(uuid, integer);
drop function if exists public.claim_purchase_conversion(uuid, text, text, text, bigint, text, text);
drop table if exists public.conversion_claims;
commit;
```

Then revert the edge function to a build that does not claim. Order matters in
reverse: **revert the edge function first**, otherwise every conversion is
suppressed while the functions are gone.

**What rollback costs:**

- The conversion history is destroyed with the table. There is no other record of
  *which* conversions Avenize reported. Recoverable evidence is limited to
  `payment_transactions` (the payment definitely happened) — it cannot tell you
  whether a measurement event was emitted.
- If you need to keep the history, archive first:
  `create table conversion_claims_archive as select * from public.conversion_claims;`
  before dropping.
- After rollback the duplicate-reporting defect returns immediately, because
  nothing else enforces the identity.

**What rollback does *not* break:** F-01. Eligibility, entitlement matching and
the fail-closed client gate are independent of this migration; the code still
refuses to report without a server verdict.

---

## 7. Historical duplicate-data risk

There is no retroactive fix, and this must be stated plainly:

- The table starts empty. It cannot know about conversions reported before it
  existed, so **past duplicates remain duplicated in Meta and GA4**.
- Avenize has no record of how many times a given reference was reported. The
  only measurable trace is provider-side: compare the reported purchase count for
  a period against `payment_transactions` settled subscription checkouts for the
  same period. That comparison is the reconciliation step in
  `docs/operations/ADS_GATE_REQUIREMENTS_MATRIX.md` (OPS-02) and has not been run.
- The over-count is bounded by how many times each return URL was opened. Visits
  that never returned from Paystack produced no report at all, so the aggregate
  error direction is unknown — it may be over-counted *and* under-counted in
  different periods.
- Any revenue figure quoted from ad-platform reporting before this change should
  be treated as unverified. Do not reconcile historical spend against it.

---

## 8. Test coverage

### Browser / application (run, green)

`tests/frontend/lib/conversionIdentity.test.ts` — 13 tests:

| Spec scenario | Test |
| --- | --- |
| same reference, same provider | reports once across repeated verify |
| second browser tab | fresh module, `already_claimed` → silent |
| reload with cleared storage | asserts no `sessionStorage`/`localStorage` use, then silent |
| concurrent requests | `Promise.all`, server returns claimed then already_claimed → one report |
| duplicate webhook delivery | webhook source contains no claim call; duplicate verify silent |
| different references | two references → two reports |
| different providers | same string, two providers → not collapsed |
| failed conversion then legitimate retry | blocked attempt emits nothing, retry converts |
| fail-closed claim states | `unavailable`, `not_attempted`, absent claim → silent |

`tests/frontend/lib/conversionEligibility.test.ts` — 6 further tests fold the
claim into the verdict (claimed / already_claimed / cross-tenant / unavailable /
ambiguous / eligible-false-never-claims).

**Negative control (executed):** with the `claim === 'claimed'` condition removed
from `src/lib/payments.ts`, 2 of the 13 identity tests fail. That is a narrower
control than F-01's, and the reason is worth recording: most scenarios are caught
by the server returning `eligible: false` with `already_claimed`, so the client
check is defence-in-depth for an inconsistent server response rather than the
primary control. **The primary control is the unique index.**

### Database (written, NOT run)

`tests/database/45_conversion_identity.sql` — 5 groups, 15 assertions:
identity is enforced by a unique index on `(provider, reference)`; claim is
idempotent and preserves the original row; a rejected claim does not consume the
identity; distinct references and distinct providers claim independently; no
browser session can claim, insert or read, and the reconciliation read is
tenant-scoped.

It is **not wired** into `scripts/verify-local-ci.sh`. Reason: the migration is
unapplied, so the suite would fail, and making it self-skip would produce a
PASS that means nothing — the dormant-gate defect recorded as F-05. Not-run is
visible; false-pass is not. Wiring is a required step of promotion (§9).

**Not tested anywhere yet:** true two-connection concurrency. The unique index is
the mechanism and is asserted, but a real race has not been executed. That must
be closed at promotion, not assumed.

---

## 9. Promotion checklist (for the reviewer)

1. Read both migration files. Confirm the identity choice in §2 and the
   no-release trade-off in §3.
2. `git mv supabase/migrations_pending/*.sql supabase/migrations/`
3. Apply to an isolated database and run
   `psql -v ON_ERROR_STOP=1 -f tests/database/45_conversion_identity.sql`.
4. Add `45_conversion_identity` to the `db_specs` array in
   `scripts/verify-local-ci.sh` (next to `44_offboard_actor_business_scope`).
5. Run a genuine two-connection concurrency check (two `psql` sessions racing the
   same reference) and record the result.
6. Regenerate the contract manifest (`python3 scripts/generate_contract_manifest.py`)
   — the promotion changes it, and the gate diffs it against git.
7. Apply to the live database, then deploy `paystack-verify`, in that order (§5).
8. Update `docs/operations/ADS_GATE_REQUIREMENTS_MATRIX.md` with the new evidence
   and the exact SHAs.

---

## 10. Why the files are held in `supabase/migrations_pending/`

`scripts/check_migration_apply.py` and `scripts/verify-local-ci.sh --with-db`
apply **every** file in `supabase/migrations/` in filename order. Holding the
migration there would mean the next routine local run applies it — including a
run intended only to check something else. A review gate that depends on
remembering not to run a command is not a gate.

Verified with the files held out: `check_schema_drift.py` reports
`OK: 261 tables, 26 RPCs, 5 storage buckets`, and
`generate_contract_manifest.py` reports `1205 objects` and
`OK: every frontend reference has a canonical definition`. Neither gate needs the
migration, because nothing in `src/` references the new objects — only the edge
function does.
