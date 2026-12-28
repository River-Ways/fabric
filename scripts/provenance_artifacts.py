#!/usr/bin/env python3
"""provenance_artifacts.py - bind convergence evidence to exact, hash-pinned inputs.

Why this exists (issue #614): the convergence plan's primary input,
`verification_report.json`, is gitignored, so the approved apply set could not be
independently re-derived from the committed tree. The only fallback,
`reconstruct_convergence_reports.py`, reads the plan to rebuild a report that is
then used to regenerate the plan (plan -> report -> plan). A result derived from
its own output is not evidence of anything, and a passing check on a hand-carried
artifact does not prove the approved scope came from trustworthy evidence.

This module makes the chain verifiable end to end:

  live probe -> committed probe artifact (self-hashed) -> plan -> approval

Two artifacts are involved, and the distinction matters:

  * The PROBE ARTIFACT (`supabase/contract/probe_artifact.json`) is the evidence.
    It is committed, and it carries the SHA-256 of its own canonical payload, so
    it is tamper-evident: edit any finding and the self-hash no longer matches.
  * The APPROVAL (`convergence_plan.approved.json`) binds that artifact's hash
    together with the candidate tree, the contract manifest and every migration
    in the reviewed set.

Planning reads the artifact and NEVER the plan. Rebuilding evidence from the plan
it is meant to justify is the defect this file exists to remove.
"""
from __future__ import annotations

import hashlib
import json
import os
import subprocess
from pathlib import Path

ROOT = Path(
    os.environ.get("REPO_ROOT", str(Path(__file__).resolve().parent.parent))
).resolve()
CONTRACT = ROOT / "supabase" / "contract"

# Path overrides follow the existing *_FILE convention so hermetic suites can
# point at disposable fixtures without touching the real artifacts.
PROBE_ARTIFACT = Path(
    os.environ.get("PROBE_ARTIFACT_FILE", str(CONTRACT / "probe_artifact.json"))
)
VERIFICATION_REPORT = CONTRACT / "verification_report.json"
COLUMN_DRIFT_REPORT = CONTRACT / "column_drift_report.json"
PRODUCTION_CONTRACT = Path(
    os.environ.get("CONTRACT_MANIFEST_FILE", str(CONTRACT / "production_contract.json"))
)
APPROVED = Path(
    os.environ.get("APPROVED_FILE", str(CONTRACT / "convergence_plan.approved.json"))
)
PLAN = Path(os.environ.get("PLAN_FILE", str(CONTRACT / "convergence_plan.json")))

PROBE_VERSION = "1"

# Placeholder targets the committed verifier reports ship with. A probe that
# resolved one of these reached nothing; it is not a probe of production.
PLACEHOLDER_TARGETS = {"", "example.supabase.co", "https://example.supabase.co"}

# Distinct nonzero exits so a caller can tell *why* provenance failed. Exit 3 is
# already used elsewhere for "rolled back", so provenance uses its own band.
EXIT_ARTIFACT_MISSING = 11
EXIT_ARTIFACT_INVALID = 12
EXIT_ARTIFACT_STALE = 13
EXIT_TREE_MISMATCH = 14
EXIT_BINDING_MISMATCH = 15

# The six security-critical repairs. The plan cannot justify these from drift
# (they close holes no probe can see), so approval must confirm each is present
# in the reviewed set by name. Dropping one must fail loudly, not silently shrink
# the set.
SECURITY_CRITICAL_REPAIRS = (
    "zzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_function_privilege_closure.sql",
    "zzzzzzzzzzzzzzzzzzzzzzzzzzzzz_payment_entitlement_schema_closure.sql",
    "zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_financial_audit_sink_definition.sql",
    "zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_create_audit_event_not_null_closure.sql",
    "zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_public_booking_tenant_isolation.sql",
    "zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_account_deletion_cron_auth_rpc_closure.sql",
)


class ProvenanceError(Exception):
    """A provenance failure carrying the exit code the caller should return."""

    def __init__(self, code: int, message: str):
        super().__init__(message)
        self.code = code


def sha256_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def sha256_file(path: Path) -> str:
    return sha256_bytes(path.read_bytes())


def canonical_json(obj: object) -> str:
    """The exact byte form hashed: sorted keys, compact separators, no trailing
    newline. Deterministic across platforms and Python versions."""
    return json.dumps(obj, sort_keys=True, separators=(",", ":"))


def git(*args: str) -> str:
    proc = subprocess.run(
        ["git", *args], cwd=ROOT, capture_output=True, text=True
    )
    if proc.returncode != 0:
        raise ProvenanceError(EXIT_TREE_MISMATCH, f"git {' '.join(args)}: {proc.stderr.strip()}")
    return proc.stdout.strip()


def candidate_sha() -> str:
    return git("rev-parse", "HEAD")


def tree_sha() -> str:
    """The tree object of the candidate commit. Two commits with identical
    content share a tree, so this is the right unit for binding evidence."""
    return git("rev-parse", "HEAD^{tree}")


def is_clean_checkout() -> bool:
    """True when the tracked tree has no uncommitted modifications. Evidence
    gathered against a dirty tree does not correspond to any commit."""
    return not git("status", "--porcelain", "--untracked-files=no")


def is_shallow_checkout() -> bool:
    """True when this clone was fetched with a depth limit.

    A depth-limited checkout carries only the commits it fetched, so a commit it
    cannot see may still exist. That distinction has to survive into the refusal
    message: "not in this repository's history" accuses the evidence, and the
    remedy it implies (re-probe the candidate) is the wrong action for a clone
    that simply lacks the history.
    """
    try:
        return git("rev-parse", "--is-shallow-repository") == "true"
    except ProvenanceError:
        return False


def _payload(artifact: dict) -> dict:
    """The hashable core: everything except the self-hash field itself."""
    return {k: v for k, v in artifact.items() if k != "artifact_sha256"}


def compute_artifact_sha256(artifact: dict) -> str:
    return sha256_bytes(canonical_json(_payload(artifact)).encode())


def verify_self_hash(artifact: dict) -> None:
    recorded = artifact.get("artifact_sha256")
    if not recorded:
        raise ProvenanceError(EXIT_ARTIFACT_INVALID, "probe artifact has no artifact_sha256")
    actual = compute_artifact_sha256(artifact)
    if recorded != actual:
        raise ProvenanceError(
            EXIT_ARTIFACT_INVALID,
            "probe artifact self-hash does not match its contents - the evidence "
            f"was modified after capture (recorded {recorded[:16]}..., computed {actual[:16]}...)",
        )


def build_artifact(report: dict, columns: dict) -> dict:
    """Assemble the probe artifact from a fresh live probe's two reports.

    Every field the closure criteria name is captured explicitly: project
    ref/host, candidate SHA, probe version, timestamp, the complete typed
    results, and a SHA-256 over the canonical payload.
    """
    target = str(report.get("target", ""))
    if target in PLACEHOLDER_TARGETS:
        raise ProvenanceError(
            EXIT_ARTIFACT_INVALID,
            f"probe reached no database (target={target or '(empty)'}) - run the "
            "live verifiers against the production project first",
        )
    col_target = str(columns.get("target", ""))
    if col_target and col_target != target:
        raise ProvenanceError(
            EXIT_ARTIFACT_INVALID,
            f"probe reports disagree on the project: {target} vs {col_target}",
        )
    if not is_clean_checkout():
        raise ProvenanceError(
            EXIT_TREE_MISMATCH,
            "working tree has uncommitted changes - capture the probe against a "
            "committed candidate so the evidence binds to a real tree",
        )

    summary = report.get("summary", {})
    artifact = {
        "schema": "avenize.convergence.probe_artifact",
        "probe_version": PROBE_VERSION,
        "candidate_sha": candidate_sha(),
        "candidate_tree_sha": tree_sha(),
        "project_ref": target.rstrip("/").rsplit("//", 1)[-1].split(".")[0],
        "target": target,
        "captured_at": subprocess.run(
            ["date", "-u", "+%Y-%m-%dT%H:%M:%SZ"], capture_output=True, text=True
        ).stdout.strip(),
        # Complete typed results. Keeping the entries whole (rather than counts)
        # is what lets a reviewer verify the plan's items are a pure function of
        # this evidence, and what makes the adversarial controls meaningful.
        "missing": report.get("missing", []),
        "signature_drift": report.get("drift", []),
        "unknown": report.get("unknown", []),
        "edge_functions": report.get("edge_functions", []),
        "column_drift": columns.get("column_drift", []),
        # The column probe's own verdict counts, kept whole. With only the
        # publishable key, columns the caller cannot read report as `unknown`
        # (42501) while genuinely missing columns report `42703` - PostgREST
        # resolves the select list against the schema before RLS. So the drift
        # list is definitive even though `ok` is not, and the counts say which.
        "column_probe_summary": columns.get("summary", {}),
        "summary": {
            "missing": summary.get("missing", len(report.get("missing", []))),
            "signature_drift": summary.get("drift", len(report.get("drift", []))),
            "unknown": summary.get("unknown", len(report.get("unknown", []))),
            "column_drift_tables": len(columns.get("column_drift", [])),
            "edge_functions_missing": summary.get("edge_functions_missing", []),
            "edge_functions_preflight_failed": summary.get("edge_functions_preflight_failed", []),
        },
    }
    artifact["artifact_sha256"] = compute_artifact_sha256(artifact)
    return artifact


def artifact_label(path: Path | None = None) -> str:
    """A display label for the artifact path, safe when it lies outside ROOT.

    `relative_to(ROOT)` raises ValueError for a path outside the repository
    (tests and operators legitimately point PROBE_ARTIFACT_FILE at a scratch
    directory), and an unhandled ValueError reads as a crash rather than a
    refusal. Fall back to the absolute path.
    """
    p = (path or PROBE_ARTIFACT).resolve()
    try:
        return str(p.relative_to(ROOT))
    except ValueError:
        return str(p)


def load_artifact(path: Path | None = None) -> dict:
    """Load and integrity-check the committed probe artifact. Fails closed."""
    p = path or PROBE_ARTIFACT
    if not p.exists():
        raise ProvenanceError(
            EXIT_ARTIFACT_MISSING,
            f"probe artifact not found: {artifact_label(p)}. Planning refuses to "
            "run without committed, independently reproducible evidence. Capture it "
            "with scripts/capture_probe_artifact.py against the live project.",
        )
    try:
        artifact = json.loads(p.read_text())
    except Exception as exc:  # noqa: BLE001
        raise ProvenanceError(EXIT_ARTIFACT_INVALID, f"probe artifact is not valid JSON: {exc}")
    verify_self_hash(artifact)
    if str(artifact.get("target", "")) in PLACEHOLDER_TARGETS:
        raise ProvenanceError(
            EXIT_ARTIFACT_INVALID,
            f"probe artifact target is a placeholder ({artifact.get('target')!r})",
        )
    if not artifact.get("candidate_sha") or not artifact.get("candidate_tree_sha"):
        raise ProvenanceError(
            EXIT_ARTIFACT_INVALID, "probe artifact is not bound to a candidate tree"
        )
    return artifact


def assert_candidate_in_history(artifact: dict, *, allow_older: bool = False) -> None:
    """The evidence must have been captured at a real commit in this history.

    Binding to `tree(HEAD)` directly is self-defeating: committing the artifact
    changes the tree, so the artifact could never describe the commit that
    contains it. What actually matters is weaker and checkable:

      * the artifact names a commit that exists in this repository's history
        (so the evidence is not fabricated against an invented state), and
      * the reviewed set still hashes to what was approved (checked separately),
        so nothing that determines the apply set moved since the probe.

    `allow_older` exists for the read-only reproducibility check, which replays an
    older artifact on purpose.
    """
    if allow_older:
        return
    candidate = str(artifact.get("candidate_sha", ""))
    if not candidate:
        raise ProvenanceError(EXIT_ARTIFACT_INVALID, "probe artifact names no candidate commit")
    try:
        head = candidate_sha()
    except ProvenanceError:
        # No git available (e.g. an exported tarball). Fall back to the tree check
        # so the gate still fails closed rather than silently passing.
        if artifact.get("candidate_tree_sha") != tree_sha():
            raise
        return
    if candidate == head:
        return
    proc = subprocess.run(
        ["git", "merge-base", "--is-ancestor", candidate, head],
        cwd=ROOT, capture_output=True, text=True,
    )
    if proc.returncode != 0:
        if is_shallow_checkout():
            raise ProvenanceError(
                EXIT_ARTIFACT_STALE,
                f"probe artifact names commit {candidate[:12]}..., which this checkout "
                "cannot see because its history is shallow (depth-limited clone). "
                "Fetch the full history (git fetch --unshallow, or actions/checkout with "
                "fetch-depth: 0) and re-run. This is a checkout limitation, not stale "
                "evidence: nothing here says the probe is wrong.",
            )
        raise ProvenanceError(
            EXIT_ARTIFACT_STALE,
            f"probe artifact names commit {candidate[:12]}..., which is not in this "
            "repository's history. Re-probe the candidate before approving.",
        )


def migration_hashes(reviewed: list[str]) -> dict[str, str]:
    hashes: dict[str, str] = {}
    absent: list[str] = []
    for name in reviewed:
        p = ROOT / "supabase" / "migrations" / name
        if p.exists():
            hashes[name] = sha256_file(p)
        else:
            absent.append(name)
    if absent:
        raise ProvenanceError(
            EXIT_BINDING_MISMATCH, f"reviewed set names migrations absent from the tree: {absent}"
        )
    return hashes


def manifest_sha256() -> str:
    if not PRODUCTION_CONTRACT.exists():
        raise ProvenanceError(EXIT_BINDING_MISMATCH, "contract manifest is missing")
    return sha256_file(PRODUCTION_CONTRACT)


def assert_security_repairs_present(reviewed: list[str]) -> None:
    """Every security-critical repair must be in the reviewed set by name.

    These close holes no drift report can observe, so they are never *derived* -
    they are unioned in. If one is dropped, the set still looks internally
    consistent and hash-verified, which is precisely why this is asserted rather
    than assumed.
    """
    missing = [m for m in SECURITY_CRITICAL_REPAIRS if m not in reviewed]
    if missing:
        raise ProvenanceError(
            EXIT_BINDING_MISMATCH,
            "reviewed set is missing security-critical repair(s): " + ", ".join(missing),
        )


def build_approval(plan: dict, artifact: dict) -> dict:
    """The approval record: every input that determined the set, hash-pinned."""
    reviewed = plan["reviewed_apply_set"]
    assert_security_repairs_present(reviewed)
    return {
        "schema": "avenize.convergence.approval",
        "candidate_sha": artifact["candidate_sha"],
        "candidate_tree_sha": artifact["candidate_tree_sha"],
        "probe_artifact_sha256": artifact["artifact_sha256"],
        "probe_captured_at": artifact.get("captured_at"),
        "project_ref": artifact.get("project_ref"),
        "contract_manifest_sha256": manifest_sha256(),
        "reviewed_apply_set": reviewed,
        "migration_sha256": migration_hashes(reviewed),
        "summary": plan.get("summary", {}),
    }


def assert_approval_current(approved: dict, plan: dict, artifact: dict) -> None:
    """Fail closed if any bound input moved since approval."""
    if approved.get("schema") != "avenize.convergence.approval":
        raise ProvenanceError(
            EXIT_BINDING_MISMATCH,
            "approval predates input binding and carries no provenance - re-approve",
        )
    expected = build_approval(plan, artifact)
    for field in (
        "candidate_sha",
        "candidate_tree_sha",
        "probe_artifact_sha256",
        "contract_manifest_sha256",
        "reviewed_apply_set",
        "migration_sha256",
    ):
        if approved.get(field) != expected.get(field):
            raise ProvenanceError(
                EXIT_BINDING_MISMATCH,
                f"approval is stale: {field} changed since it was granted. Re-review "
                "the plan and re-approve.",
            )
