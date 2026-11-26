"""Fail-closed provenance checks for an approved production convergence set."""
from __future__ import annotations

import hashlib
import json
from pathlib import Path
from urllib.parse import urlparse

REQUIRED_REPORTS = ("verification_report", "column_drift_report")
PLACEHOLDER_HOSTS = {"example.supabase.co", "supabase.co", "localhost", "127.0.0.1"}


class ProvenanceError(ValueError):
    pass


def _safe_report_path(root: Path, relative: object, label: str) -> Path:
    if not isinstance(relative, str) or not relative:
        raise ProvenanceError(f"generated_from.{label} must be a non-empty relative path")
    rel = Path(relative)
    if rel.is_absolute() or ".." in rel.parts:
        raise ProvenanceError(f"generated_from.{label} must stay inside the repository")
    resolved_root = root.resolve()
    resolved = (resolved_root / rel).resolve()
    if not resolved.is_relative_to(resolved_root):
        raise ProvenanceError(f"generated_from.{label} escapes the repository")
    if not resolved.is_file():
        raise ProvenanceError(f"source report missing: {relative}")
    return resolved


def _read_report(raw: bytes, label: str) -> dict:
    try:
        data = json.loads(raw.decode("utf-8"))
    except (UnicodeDecodeError, json.JSONDecodeError) as exc:
        raise ProvenanceError(f"{label} is unreadable or invalid JSON") from exc
    if not isinstance(data, dict):
        raise ProvenanceError(f"{label} must be a JSON object")
    target = data.get("target")
    parsed = urlparse(target if isinstance(target, str) else "")
    if parsed.scheme != "https" or not parsed.hostname or parsed.hostname.lower() in PLACEHOLDER_HOSTS or parsed.username or parsed.password or parsed.query or parsed.fragment:
        raise ProvenanceError(f"{label} target is missing or placeholder; live probe provenance required")
    return data


def source_report_hashes(generated_from: object, root: Path) -> tuple[dict[str, str], dict[str, dict]]:
    if not isinstance(generated_from, dict):
        raise ProvenanceError("approved snapshot requires generated_from report paths")
    hashes: dict[str, str] = {}
    reports: dict[str, dict] = {}
    for label in REQUIRED_REPORTS:
        path = _safe_report_path(root, generated_from.get(label), label)
        try:
            raw = path.read_bytes()
        except OSError as exc:
            raise ProvenanceError(f"{label} is unreadable or missing") from exc
        hashes[label] = hashlib.sha256(raw).hexdigest()
        # Parse the exact bytes that were hashed; do not reopen the path and
        # create a hash/parse time-of-check-to-time-of-use gap.
        reports[label] = _read_report(raw, label)

    # Both reports must describe the same database target. Otherwise a valid
    # report from one project could be paired with a valid report from another,
    # producing a misleading but hash-pinned approval record.
    verification_target = urlparse(reports["verification_report"]["target"])
    column_target = urlparse(reports["column_drift_report"]["target"])
    if (verification_target.scheme, verification_target.netloc.lower(), verification_target.path.rstrip("/")) != (
        column_target.scheme, column_target.netloc.lower(), column_target.path.rstrip("/")
    ):
        raise ProvenanceError("source reports target different database projects; re-probe both reports against one target")

    columns = reports["column_drift_report"].get("summary")
    if not isinstance(columns, dict):
        raise ProvenanceError("column_drift_report.summary missing")
    counts = [columns.get(k) for k in ("probed", "ok", "drift", "unknown")]
    if any(not isinstance(v, int) or isinstance(v, bool) or v < 0 for v in counts):
        raise ProvenanceError("column-drift probe counts must be non-negative integers")
    probed, ok, drift, unknown = counts
    if probed <= 0 or ok + drift + unknown != probed:
        raise ProvenanceError("column-drift probe counts are incomplete or inconsistent")
    if unknown != 0:
        raise ProvenanceError(f"column-drift report has {unknown} unknown probes; cannot approve a bounded apply set")
    verification = reports["verification_report"].get("summary")
    if not isinstance(verification, dict):
        raise ProvenanceError("verification_report.summary missing")
    unknown_contract = verification.get("unknown")
    if not isinstance(unknown_contract, int) or isinstance(unknown_contract, bool) or unknown_contract < 0:
        raise ProvenanceError("verification_report unknown count is missing or invalid")
    if unknown_contract != 0:
        raise ProvenanceError(f"verification report has {unknown_contract} unknown objects; cannot approve a bounded apply set")
    return hashes, reports


def validate_approved_provenance(approved: dict, root: Path) -> None:
    expected = approved.get("generated_from_sha256")
    if not isinstance(expected, dict) or any(label not in expected for label in REQUIRED_REPORTS):
        raise ProvenanceError("approved snapshot lacks generated_from_sha256; source reports were not pinned at review")
    actual, _ = source_report_hashes(approved.get("generated_from"), root)
    for label in REQUIRED_REPORTS:
        value = expected.get(label)
        if not isinstance(value, str) or value != actual[label]:
            raise ProvenanceError(f"{label} changed after approval or its sha256 is absent; re-probe and re-review")
