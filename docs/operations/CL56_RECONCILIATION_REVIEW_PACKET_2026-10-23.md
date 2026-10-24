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

## 8. Classification of the runtime reproducer (regression evidence, not a gate)

`scripts/reproduce_convergence_prerequisite_defect.sh` is retained and classified
as a **regression reproducer**. It is deliberately NOT wired as a release gate.

The two mechanisms establish different things and neither replaces the other:

| Mechanism | What it proves |
|---|---|
| `check_reviewed_set_table_coverage.py` (blocking, `supabase.reviewed_set.table_coverage`) | the reviewed set CONTAINS the prerequisite that SQL bodies need at creation time |
| `reproduce_convergence_prerequisite_defect.sh` (this branch) | PostgreSQL actually REJECTS the migration when the prerequisite is absent, and ACCEPTS it when present |

A static check asserts; it cannot demonstrate engine behaviour. The static
checker is the correct blocking control. The runtime script is regression
evidence for one specific failure mode.

### No existing test provides equivalent runtime evidence

Checked, rather than assumed. `tests/test_convergence_set_table_self_sufficiency.py`
invokes the static checker through `subprocess.run` — it never starts
PostgreSQL. `tests/frontend/lib/convergenceGuards.test.ts` asserts against
migration SOURCE TEXT with regexes (`expect(src).toMatch(/psql .../)`); it
inspects strings, not behaviour. No test on the primary branch starts a
database for this defect class, so the runtime fact was previously unproven.

### Isolation

The script only creates and removes its own disposable container. It never reads
`SUPABASE_DB_URL`, never contacts production, and never applies the convergence
plan. It requires no credentials.

### Audit against the four required properties

| Property | Status |
|---|---|
| Deterministic | **Verified** — two consecutive runs produced byte-identical output, both exit 0 |
| Cleans up its disposable database | **Verified** — `trap cleanup EXIT`; 0 matching containers after each run |
| PostgreSQL version pinned or explicitly resolved | **Fixed** — was the floating `postgres:17`; now pinned to `postgres:17.6`, the exact patch production reports, and the version under test is printed in the output |
| Nonzero if either expected outcome is missing | **Fixed** — was exit 0 on a missing control; now both branches set `rc=1` |

Two defects were found by auditing rather than assuming, and both were
negative-tested:

- breaking the expected error string -> exit 1 with
  `FAIL expected 'relation "public.security_audit_log" does not exist'`
- breaking the control's table creation -> exit 1 with
  `FAIL the control did not create cleanly`

The readiness loop was also fixed: it previously fell through silently, so a
container that never became ready produced confusing downstream errors instead
of an environment failure (`exit 2`).

## 9. Handoff: the checker's default input — tracked as #618

Split out as a separate actionable finding (**#618**) rather than left inside
#614, because it is a different defect:

| Issue | Question |
|---|---|
| #614 | Can an independent reviewer regenerate the exact approved set from retained, trustworthy evidence? |
| #618 | Does the blocking dependency checker inspect the exact set production is authorized to apply? |

#618 matters even while the two plan files are identical, because if they diverge
the gate can validate the wrong set and still return a passing result.

`scripts/check_reviewed_set_table_coverage.py` line 52 defaults to
`supabase/contract/convergence_plan.json`, the **unapproved** sibling. A
governance check should not silently inspect an input production does not apply.
This file exists only on the primary branch, so the fix is handed over rather
than applied here.

Proposed one-line change, validated in a disposable worktree at `a3632875`:

```python
-PLAN = ROOT / "supabase" / "contract" / "convergence_plan.json"
+PLAN = ROOT / "supabase" / "contract" / "convergence_plan.approved.json"
```

Verified to matter. With the two plan files forced to diverge (approved 30, unapproved 29):

- **without** the change the checker reads the unapproved set and reports on a set
  production never applies;
- **with** the change it reads the approved set.

The `validate_convergence_plan.py` equality gate (exit 5 on divergence) is a real
safeguard, but it is a separate control running at a different time. It does not
make it safe for a blocking check to default to the wrong file, because the two
gates can disagree at the moment the checker runs. The rehearsal script had the
identical shape and was fixed the same way.

### Measured exit codes (true codes, captured without a pipeline)

With the approved set made to differ from the unapproved one (approved 29,
unapproved 30):

| Invocation | Exit | Verdict |
|---|---|---|
| governance's invocation (no `--plan`, reads unapproved) | **0** | `OK` — misses it |
| same checker with `--plan .../convergence_plan.approved.json` | **1** | names the unresolved read |
| `validate_convergence_plan.py` (plan vs approved) | **5** | `reviewed set differs from the approved snapshot` |

The checker is capable of catching the defect and does catch it when pointed at
the approved plan. The default defeats it.

### Second defect in the same script: it fails open on an ambiguous input

`main()` does `json.loads(Path(args.plan).read_text())` with no validation, and
`check()` returns no problems for an empty list:

| Input | Exit | Verdict |
|---|---|---|
| missing file | 1 | `FileNotFoundError` (closed, but a traceback) |
| JSON without `reviewed_apply_set` | 1 | `KeyError` (closed, but a traceback) |
| `{"reviewed_apply_set": []}` | **0** | `reviewed set: 0 migrations` / `OK` — **fails open** |

`validate_convergence_plan.py` already models the correct behaviour for this
exact ambiguity (exit 10: `cannot distinguish 'converged' from 'plan failed to
build'`), so the checker is inconsistent with an established precedent in the
same subsystem.

### Severity, stated precisely

This is a **gate-integrity issue, not a live exposure**:
`apply_convergence_plan.sh` line 57 runs
`validate_convergence_plan.py --verify-live` before applying, which exits 5 on
divergence and 10 on an empty set, so the apply path is protected. The defect is
that a blocking pre-flight gate can report PASS while evaluating an input
production is not authorized to apply — the same shape as the rehearsal-script
defect, which makes it a recurring pattern rather than a one-off.

## 10. Scope of the upstream fix — what it does NOT establish

Confirmed: the upstream checker catches the demonstrated missing-table
dependency, and it is correctly registered as blocking. That does **not**
establish that every dependency class is covered. Specifically unverified:

- functions and views written in `plpgsql` (names resolve at execution, so the
  CREATE-time rule does not apply — a different failure mode at first call);
- column-level prerequisites inside SQL bodies (the existing
  `check_convergence_order_dependencies.py` covers columns WITHIN the set, but
  the interaction with externally-present tables is not demonstrated);
- types, extensions and operators read by SQL bodies;
- trigger and policy bodies, which are validated at a different time.

The demonstrated class is closed. The adjacent classes are not shown to be, and
should not be assumed closed on the strength of this one example.
