# Replay source-guard closeout — 2026-11-19

## Candidate identity

- Branch: `release/ads-gate-integrated-candidate-20261117`
- Implementation commit before this note: `f8347412c0a906c8633457cb8f9d2527ece56ffd`
- Implementation tree: `508a8f5bc0fe85646ea324ab6e2672a74cca70ac`
- Source-guard blob: `41f11726f815585adfc21bbc398734d4030df334`
- Migration 059 blob: `8407ea202da00c74472d9031785ab11c91cd8713`
- Migration 074 blob: `1f87e72df27034edb5976d1fe7619f03b8a3dcee`

## Defect guarded

The 19 November rehearsal on main candidate `36f0c4a9c70c779da32d0b8562c86971a23501c7` reported a replay abort in migration 074 when policy `businesses_own_select` already existed. Because the migration stopped at that point, its later user_xp lockdown statements did not execute. The ADS candidate already carries the corrective DROP-before-CREATE statements in 074 and the trigger guards in 059; this change makes those source-level invariants explicit and blocking through the existing replay source-safety script.

The checker now requires:
- Exactly 7 trigger creations in 059, each preceded by a matching DROP TRIGGER IF EXISTS after any earlier creation of that same trigger.
- Exactly 12 policy creations in 074, each preceded by a matching DROP POLICY IF EXISTS after any earlier creation of that same policy.

The checks are added to `scripts/check_replay_source_safety.py`, which is already invoked by the candidate's PostgreSQL CI workflow. No workflow was weakened and no database was contacted.

## Verification actually performed

Read-only scan of the exact GitHub source blobs:
- 059: 7/7 trigger creations had matching preceding drops.
- 074: 12/12 policy creations had matching preceding drops.

The Python regex logic was separately exercised against equivalent synthetic statements: 7/7 triggers and 12/12 policies were recognized and guarded. This is a source-level regression check, not a PostgreSQL replay or full execution of the complete source-safety script.

## Remaining certification

The independent main rehearsal remains **NOT CERTIFIED**: 92/468 second-pass migration failures were reported on main candidate `36f0c4a9c70c779da32d0b8562c86971a23501c7`. This source guard does not claim to eliminate the other replay failures or prove the ADS candidate's full chain idempotent.

GitHub Actions on implementation head `f8347412c0a906c8633457cb8f9d2527ece56ffd` is infrastructure-blocked. Run `44523786702` (Avenize Chain Verification), `44523787102` (CI), `44523786678` (Schema Drift Check), and `44523786998` (Avenize Mobile Native Build) each reported `runner_id=0` and zero steps for every allocated job; CI build/E2E were skipped. The evidence-note commit `fd41ade88ee6694cf7b6d93e2ad590da2352591c` had no associated run in the sampled branch run list at 13:13 WAT. No production write, migration, deployment, merge, billing change, or payment action was performed.
