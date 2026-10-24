# CL-56 reconciliation — review packet (2026-10-23, corrected)

Branch `reconcile/pre-ads-final-fail-closed`, commits `61098556` + `81585c7f`.
**SUPERSEDED — do not merge this branch's plan. See section 1.**

## 1. DECISIVE FINDING: this branch's plan would FAIL to apply

After fetching the primary developer's branch
(`reconcile/pre-ads-final-certification`, head `a3632875`, 25 commits ahead of
the point this branch forked from), a direct comparison shows this branch is
superseded — and worse, its plan is harmful.

The primary branch's plan is a **strict superset** of this one:

| | this branch | primary branch |
|---|---|---|
| reviewed migrations | 29 | **30** |
| missing objects | 20 | **18** |
| in theirs, not mine | — | `zzzb_security_audit_log_bootstrap.sql` |
| in mine, not theirs | *(none)* | — |

That one addition is not cosmetic. `zzzc_my_security_events.sql` is in **both**
plans. It is a `language sql` function whose body reads
`public.security_audit_log`:

```sql
language sql security definer set search_path = '' stable
as $$ select e.id from public.security_audit_log e where ... $$;
```

Postgres validates a SQL-language function body at CREATE time. Production does
not have that table (the primary developer confirmed this by read-only metadata
inspection and REST probe). **Proven empirically on postgres:17**, not reasoned:

```
create function public.my_security_events(p_limit integer default 50) ...
ERROR:  relation "public.security_audit_log" does not exist
LINE 4: as $$ select e.id from public.security_audit_log e limit 1 $$
```

This branch's plan contains `zzzc_my_security_events.sql` but **no creator of
`security_audit_log`** — all three chain creators
(`999_security_fixes.sql`, `zzz_auth_protocol_repair.sql`,
`20260901000000_security_canonical_tables.sql`) are outside its reviewed set.

**Applying this branch's plan to production would abort.** Merging it would
reintroduce exactly the defect the primary developer fixed in `e0e3bf87`.

Re-runnable proof: `bash scripts/reproduce_convergence_prerequisite_defect.sh`
(postgres:17, with a control that shows the function creates once the table
exists). Verified locally: exit 0, both the failure and the control confirmed.

### Why the 71-assertion rehearsal did not catch it

The rehearsal recreates drift by *dropping* the objects the live report names
missing. `security_audit_log` is never named — it is not in the contract
(`production_contract.json` carries 0 tables under the probed key) and the
verifier never probes it, so it never enters the plan and is never dropped. The
rehearsal base was a full 493/493 chain, which **already contains the table**
via `zzz_auth_protocol_repair.sql`. So the rehearsal could not detect its
absence from the plan.

That is a base-fidelity gap, and it is the reason a green rehearsal did not
imply an appliable plan.

## 2. Disposition of the three rehearsal fixes

The primary branch did **not** modify `rehearse_convergence_from_live.sh`
(byte-identical to the fork point). So the three defects are still present
there — but all three are **latent**, not manifest, on its current data:

| # | Defect | Status on primary branch | Severity |
|---|---|---|---|
| 1 | rehearses `convergence_plan.json` while production applies `convergence_plan.approved.json` | **still real** | latent — the two files are currently identical (30 each), so it only bites when they diverge between regeneration and re-approval |
| 2 | zero-arg functions compared with bare `array_agg` (`NULL = NULL` is NULL) | still present, **latent** | all 18 missing objects have arguments, so it cannot fire today |
| 3 | `kind=bucket` falls through to the function path | still present, **latent** | no bucket in the current missing set |

**Only defect 1 is worth porting**, and as a small surgical change to the
primary branch's script — not as this branch's plan.

## 3. The guard fix is redundant

`scripts/test_convergence_guards.sh` on the primary branch (468 lines) already
solves the fixture problem with a `build_stale_plan()` helper that deletes a
present security repair from *both* plan files so only the omission is under
test. That is the same by-construction approach, implemented independently and
more thoroughly. No change needed from this branch.

## 4. Corrections to my earlier report

1. **"Plan regeneration is deterministic" was a false positive.** The planner
   was exiting **2 (REFUSED — placeholder reports)** and writing nothing; a
   refusal also produces no diff. Determinism was never demonstrated.
2. **"The plan's 6 added security repairs close the CL-56 gap" was incomplete.**
   The 6 repairs are correctly present and hash-pinned, but the plan is missing a
   *different* required migration, which is worse than the gap I reported.
3. **The 71-assertion rehearsal was not sufficient evidence**, for the
   base-fidelity reason in section 1.

## 5. Provenance defect (issue #614) — unaffected and still open

Independent of the above: the plan derives from
`supabase/contract/verification_report.json`, which is **gitignored**, and its
only in-repo regeneration path (`reconstruct_convergence_reports.py`) reads the
plan itself — plan -> report -> plan. The set cannot be re-derived from the
committed tree. This branch does not fix that, and its plan is a further
demonstration of why the defect matters: a non-reproducible plan drifted
silently and only a live re-probe plus an empirical apply test exposed it.

## 6. Recommended action

1. **Do not merge this branch.** Its plan is superseded and would abort.
2. Port only **defect 1** (the `PLAN=` line) to the primary branch, if wanted.
3. Close issue #614 by binding the plan to committed, candidate-bound probe
   evidence — the fix must make the plan reproducible without reading itself.
4. Re-probe read-only against the final integrated candidate, regenerate,
   re-approve, and re-run the rehearsal **on a production-shaped base that lacks
   `security_audit_log`**, so this class of defect is detectable.

No production writes were made. The live probe was read-only HTTP.

## 7. Follow-up: the dependency gap is already guarded on the primary branch

After the decisions were taken, I verified (rather than assumed) that
`scripts/check_reviewed_set_table_coverage.py` — added in `e0e3bf87`, registered
as blocking governance check `supabase.reviewed_set.table_coverage` — already
closes the defect class reported here. It inspects `language sql` bodies (the
only ones validated at CREATE time) and requires every table they read to be
created in the set or listed in a reviewed `PRESENT_EXTERNALLY` allowlist.

Confirmed by running it in a detached worktree against the primary branch's own
plan with `zzzb_security_audit_log_bootstrap.sql` removed:

```
UNRESOLVED READS (a SQL body is validated at CREATE time):
  zzzc_my_security_events.sql: function my_security_events() reads
  'security_audit_log', which the set does not create and which is not in
  PRESENT_EXTERNALLY
```

Restoring the migration returns `OK`. The gate fails closed on exactly this
omission. So the *dependency* half is closed; the *provenance* half (#614) is
not — the guard consumes a gitignored report that cannot be re-derived from the
committed tree.

This means recommendation 4 in section 6 (re-probe and re-derive) is the only
part still outstanding, and it is the part that matters for independent
verification.
