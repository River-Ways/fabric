#!/usr/bin/env python3
"""Adversarial controls for the convergence provenance chain (issue #614).

A guard is only trustworthy if it fails when the thing it guards is broken. Each
control below mutates exactly one input in a throwaway copy of the tree and
asserts the chain refuses. If a control ever passes, the corresponding guard is
decorative.

Eight controls, one per closure criterion:

  1. tampered finding        -> artifact self-hash mismatch
  2. absent artifact         -> planner refuses (no circular fallback)
  3. swapped project         -> artifact rejected as a placeholder/other project
  4. stale candidate         -> candidate not in history
  5. dropped security repair -> approval refuses
  6. changed migration       -> approval hash binding refuses
  7. changed manifest        -> approval manifest binding refuses
  8. plan -> report -> plan  -> the retired reconstruction entrypoint refuses

Every mutation runs in a temporary copy. The real tree is never touched and no
database or credential is used.

    python3 scripts/test_convergence_provenance_controls.py
"""
from __future__ import annotations

import json
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ARTIFACT = ROOT / "supabase" / "contract" / "probe_artifact.json"
PLAN = ROOT / "supabase" / "contract" / "convergence_plan.json"
APPROVED = ROOT / "supabase" / "contract" / "convergence_plan.approved.json"
MANIFEST = ROOT / "supabase" / "contract" / "production_contract.json"

PASS = 0
FAIL = 0


def _report(label: str, ok: bool, detail: str) -> None:
    global PASS, FAIL
    if ok:
        PASS += 1
        print(f"ok    {label}")
    else:
        FAIL += 1
        print(f"FAIL  {label}: {detail}")


def _run(cmd: list[str], cwd: Path, env: dict) -> subprocess.CompletedProcess:
    return subprocess.run(cmd, cwd=cwd, env=env, capture_output=True, text=True, timeout=120)


def _fresh_tree() -> Path:
    """A copy of the tracked artifacts only, enough to run the chain."""
    tmp = Path(tempfile.mkdtemp(prefix="conv-prov-"))
    for rel in (
        "supabase/contract/probe_artifact.json",
        "supabase/contract/convergence_plan.json",
        "supabase/contract/convergence_plan.approved.json",
        "supabase/contract/production_contract.json",
        "supabase/contract/verification_report.json",
        "supabase/contract/column_drift_report.json",
    ):
        src = ROOT / rel
        dst = tmp / rel
        dst.parent.mkdir(parents=True, exist_ok=True)
        if src.exists():
            shutil.copy2(src, dst)
    # The planner and validator resolve migrations relative to ROOT, so a
    # symlink keeps them reading the real files without copying the chain.
    (tmp / "supabase" / "migrations").symlink_to(ROOT / "supabase" / "migrations")
    (tmp / "scripts").symlink_to(ROOT / "scripts")
    return tmp


def _env_for(tmp: Path) -> dict:
    return {
        **os.environ,
        "REPO_ROOT": str(tmp),
        "PROBE_ARTIFACT_FILE": str(tmp / "supabase/contract/probe_artifact.json"),
        "PLAN_FILE": str(tmp / "supabase/contract/convergence_plan.json"),
        "APPROVED_FILE": str(tmp / "supabase/contract/convergence_plan.approved.json"),
        "CONTRACT_MANIFEST_FILE": str(tmp / "supabase/contract/production_contract.json"),
    }


def _planner(tmp: Path, env: dict) -> subprocess.CompletedProcess:
    return _run(
        [sys.executable, str(ROOT / "scripts/plan_migration_convergence.py"), "--json"],
        tmp, env,
    )


def _validator(tmp: Path, env: dict) -> subprocess.CompletedProcess:
    return _run(
        [sys.executable, str(ROOT / "scripts/validate_convergence_plan.py"), "--quiet"],
        tmp, env,
    )


def _mutate_json(path: Path, fn) -> None:
    data = json.loads(path.read_text())
    fn(data)
    path.write_text(json.dumps(data, indent=2, sort_keys=True) + "\n")


def control_1_tampered_finding() -> None:
    tmp = _fresh_tree()
    env = _env_for(tmp)

    def tamper(a: dict) -> None:
        # A plausible-looking edit: claim a different object is missing. The
        # self-hash must notice even though the JSON stays valid.
        a["missing"] = a["missing"] + [{
            "kind": "table", "name": "injected_object",
            "defined_in": "20260101000001_fake.sql",
            "security_sensitive": False, "classification": "AUTO_REPAIR_SAFE",
        }]

    _mutate_json(tmp / "supabase/contract/probe_artifact.json", tamper)
    r = _planner(tmp, env)
    _report(
        "control 1: tampered finding is rejected",
        r.returncode != 0 and "self-hash" in (r.stderr + r.stdout),
        f"rc={r.returncode} stderr={r.stderr.strip()[:120]}",
    )


def control_2_absent_artifact() -> None:
    tmp = _fresh_tree()
    env = _env_for(tmp)
    (tmp / "supabase/contract/probe_artifact.json").unlink()
    r = _planner(tmp, env)
    # The key property: refusal, and specifically the artifact-missing code, not a
    # silent fallback to reconstructing evidence from the plan.
    _report(
        "control 2: absent artifact refuses (no circular fallback)",
        r.returncode == 11,
        f"rc={r.returncode} (want 11) stderr={r.stderr.strip()[:120]}",
    )


def control_3_swapped_project() -> None:
    tmp = _fresh_tree()
    env = _env_for(tmp)

    def swap(a: dict) -> None:
        a["target"] = "https://example.supabase.co"
        a["project_ref"] = "example"

    _mutate_json(tmp / "supabase/contract/probe_artifact.json", swap)
    r = _planner(tmp, env)
    _report(
        "control 3: swapped/placeholder project is rejected",
        r.returncode != 0,
        f"rc={r.returncode} stderr={r.stderr.strip()[:120]}",
    )


def control_4_stale_candidate() -> None:
    tmp = _fresh_tree()
    env = _env_for(tmp)

    def stale(a: dict) -> None:
        a["candidate_sha"] = "0" * 40

    _mutate_json(tmp / "supabase/contract/probe_artifact.json", stale)
    r = _planner(tmp, env)
    # Either the self-hash or the history check must catch it; both are correct.
    _report(
        "control 4: candidate not in history is rejected",
        r.returncode != 0,
        f"rc={r.returncode} stderr={r.stderr.strip()[:120]}",
    )


def control_5_dropped_repair() -> None:
    tmp = _fresh_tree()
    env = _env_for(tmp)
    # Remove a security-critical repair from the approved set. The set still hashes
    # consistently, so only a by-name assertion catches this.
    from provenance_artifacts import SECURITY_CRITICAL_REPAIRS

    dropped = SECURITY_CRITICAL_REPAIRS[0]

    def drop(a: dict) -> None:
        a["reviewed_apply_set"] = [m for m in a["reviewed_apply_set"] if m != dropped]
        a["migration_sha256"].pop(dropped, None)

    _mutate_json(tmp / "supabase/contract/convergence_plan.approved.json", drop)
    r = _validator(tmp, env)
    _report(
        "control 5: dropped security repair is rejected",
        r.returncode != 0,
        f"rc={r.returncode} stderr={r.stderr.strip()[:140]}",
    )


def control_6_changed_migration() -> None:
    tmp = _fresh_tree()
    env = _env_for(tmp)

    def bump(a: dict) -> None:
        first = a["reviewed_apply_set"][0]
        a["migration_sha256"][first] = "f" * 64

    _mutate_json(tmp / "supabase/contract/convergence_plan.approved.json", bump)
    r = _validator(tmp, env)
    _report(
        "control 6: changed migration hash is rejected",
        r.returncode != 0,
        f"rc={r.returncode} stderr={r.stderr.strip()[:140]}",
    )


def control_7_changed_manifest() -> None:
    tmp = _fresh_tree()
    env = _env_for(tmp)
    # Move the manifest; the approval bound its hash, so this must fail even
    # though the apply set is untouched.
    with (tmp / "supabase/contract/production_contract.json").open("a") as fh:
        fh.write("\n")
    r = _validator(tmp, env)
    _report(
        "control 7: changed contract manifest is rejected",
        r.returncode != 0,
        f"rc={r.returncode} stderr={r.stderr.strip()[:140]}",
    )


def control_8_plan_to_report_to_plan() -> None:
    """Criterion 5: attempting the plan -> report -> plan reconstruction must fail.

    The retired entrypoint is the only thing between a caller and the circular
    derivation, so its refusal is asserted instead of assumed: re-implementing
    the reconstruction (exit 0, report written) has to break this control.
    Neither the report nor the plan may be rewritten on the refusal path.
    """
    tmp = _fresh_tree()
    env = _env_for(tmp)
    report = tmp / "supabase/contract/verification_report.json"
    plan = tmp / "supabase/contract/convergence_plan.json"
    if not report.exists():
        report.write_text(json.dumps({"sentinel": "hand-carried report"}) + "\n")
    report_before = report.read_bytes()
    plan_before = plan.read_bytes()

    r = _run(
        [
            sys.executable,
            str(ROOT / "scripts/reconstruct_convergence_reports.py"),
            "--plan",
            str(plan),
            "--out",
            str(report),
        ],
        tmp,
        env,
    )
    refused = r.returncode == 20 and "retired" in (r.stdout + r.stderr).lower()
    report_rewritten = report.read_bytes() != report_before
    plan_rewritten = plan.read_bytes() != plan_before
    _report(
        "control 8: plan->report->plan reconstruction is refused and writes nothing",
        refused and not report_rewritten and not plan_rewritten,
        f"rc={r.returncode} (want 20) report_rewritten={report_rewritten} plan_rewritten={plan_rewritten}",
    )


def control_positive() -> None:
    """The unmutated chain must pass, or the controls above prove nothing."""
    tmp = _fresh_tree()
    env = _env_for(tmp)
    r = _validator(tmp, env)
    _report(
        "control 0 (positive): unmutated chain validates",
        r.returncode == 0,
        f"rc={r.returncode} stderr={r.stderr.strip()[:140]}",
    )


def main() -> int:
    print("convergence provenance adversarial controls")
    print("=" * 60)
    control_positive()
    control_1_tampered_finding()
    control_2_absent_artifact()
    control_3_swapped_project()
    control_4_stale_candidate()
    control_5_dropped_repair()
    control_6_changed_migration()
    control_7_changed_manifest()
    control_8_plan_to_report_to_plan()
    print("=" * 60)
    print(f"PASS={PASS} FAIL={FAIL}")
    return 0 if FAIL == 0 else 1


if __name__ == "__main__":
    raise SystemExit(main())
