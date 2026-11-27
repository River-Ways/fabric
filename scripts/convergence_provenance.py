"""Fail-closed provenance checks for an approved production convergence set."""
from __future__ import annotations

import hashlib
import json
import re
from pathlib import Path
from urllib.parse import urlparse

REQUIRED_REPORTS = ("verification_report", "column_drift_report")
SUPABASE_PROJECT_HOST = re.compile(r"^[a-z0-9]{20}\.supabase\.co$")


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


def _read_report(path: Path, label: str) -> dict:
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        raise ProvenanceError(f"{label} is unreadable or invalid JSON") from exc
    if not isinstance(data, dict):
        raise ProvenanceError(f"{label} must be a JSON object")
    target = data.get("target")
    parsed = urlparse(target if isinstance(target, str) else "")
    try:
        port = parsed.port
    except ValueError as exc:
        raise ProvenanceError(f"{label} target is malformed; live Supabase probe provenance required") from exc
    host = (parsed.hostname or "").lower()
    if (
        parsed.scheme != "https"
        or not SUPABASE_PROJECT_HOST.fullmatch(host)
        or parsed.username
        or parsed.password
        or parsed.path not in ("", "/")
        or parsed.query
        or parsed.fragment
        or port not in (None, 443)
    ):
        raise ProvenanceError(f"{label} target is placeholder or not a canonical Supabase project URL")
    return data


def _strict_count(value: object, label: str) -> int:
    # bool is a subclass of int in Python; JSON true/false must not pass as 1/0.
    if type(value) is not int or value < 0:
        raise ProvenanceError(f"{label} must be a non-negative integer")
    return value


def _require_bucket_counts(report: dict, buckets: tuple[str, ...], label: str) -> dict[str, int]:
    summary = report.get("summary")
    if not isinstance(summary, dict):
        raise ProvenanceError(f"{label}.summary missing")
    counts: dict[str, int] = {}
    for bucket in buckets:
        count = _strict_count(summary.get(bucket), f"{label}.summary.{bucket}")
        rows = report.get(bucket)
        if not isinstance(rows, list) or len(rows) != count:
            raise ProvenanceError(f"{label}.{bucket} rows do not match summary count")
        counts[bucket] = count
    return counts


def source_report_hashes(generated_from: object, root: Path) -> tuple[dict[str, str], dict[str, dict]]:
    if not isinstance(generated_from, dict):
        raise ProvenanceError("approved snapshot requires generated_from report paths")
    hashes: dict[str, str] = {}
    reports: dict[str, dict] = {}
    for label in REQUIRED_REPORTS:
        path = _safe_report_path(root, generated_from.get(label), label)
        raw = path.read_bytes()
        hashes[label] = hashlib.sha256(raw).hexdigest()
        reports[label] = _read_report(path, label)

    verification = reports["verification_report"]
    columns_report = reports["column_drift_report"]
    verify_host = urlparse(verification["target"]).hostname
    columns_host = urlparse(columns_report["target"]).hostname
    if verify_host != columns_host:
        raise ProvenanceError("source reports target different Supabase projects")

    if verification.get("frontend_only") is not False:
        raise ProvenanceError("verification_report must be a complete non-frontend-only contract probe")
    verification_counts = _require_bucket_counts(
        verification, ("ok", "missing", "drift", "unknown"), "verification_report"
    )
    if verification_counts["unknown"] != 0:
        raise ProvenanceError(f"verification report has {verification_counts['unknown']} unknown objects; cannot approve a bounded apply set")

    # The producer emits these edge-function summary arrays and the source rows.
    # Pin their consistency so a truncated or hand-edited report cannot silently
    # omit a missing/preflight-failed function from its summary.
    edge_functions = verification.get("edge_functions")
    if not isinstance(edge_functions, list):
        raise ProvenanceError("verification_report.edge_functions missing or invalid")
    for entry in edge_functions:
        if (
            not isinstance(entry, dict)
            or not isinstance(entry.get("name"), str)
            or not entry["name"]
            or type(entry.get("browser_referenced")) is not bool
        ):
            raise ProvenanceError("verification_report contains an invalid edge-function entry")
        deployed = entry.get("deployed")
        preflight = entry.get("browser_preflight")
        if deployed is None:
            raise ProvenanceError(f"edge function {entry['name']} deployment status is unknown")
        if type(deployed) is not bool or (preflight is not None and type(preflight) is not bool):
            raise ProvenanceError("verification_report contains invalid edge-function status values")
        if entry["browser_referenced"] and deployed is True and preflight is None:
            raise ProvenanceError(f"edge function {entry['name']} browser preflight is unknown")
        if not entry["browser_referenced"] and preflight is not None:
            raise ProvenanceError(f"edge function {entry['name']} has an unexpected browser preflight result")
        if deployed is False and preflight is not None:
            raise ProvenanceError(f"missing edge function {entry['name']} cannot have a browser preflight result")
    summary = verification["summary"]
    missing_edges = summary.get("edge_functions_missing")
    unknown_edges = summary.get("edge_functions_unknown")
    failed_preflights = summary.get("edge_functions_preflight_failed")
    if not all(isinstance(value, list) for value in (missing_edges, unknown_edges, failed_preflights)):
        raise ProvenanceError("verification_report edge-function summary lists missing or invalid")
    actual_missing = [entry["name"] for entry in edge_functions if entry["deployed"] is False]
    actual_unknown = [entry["name"] for entry in edge_functions if entry["deployed"] is None]
    actual_preflight_failed = [entry["name"] for entry in edge_functions if entry.get("browser_preflight") is False]
    if missing_edges != actual_missing or unknown_edges != actual_unknown or failed_preflights != actual_preflight_failed:
        raise ProvenanceError("verification_report edge-function summary does not match its evidence rows")

    columns = columns_report.get("summary")
    if not isinstance(columns, dict):
        raise ProvenanceError("column_drift_report.summary missing")
    probed = _strict_count(columns.get("probed"), "column_drift_report.summary.probed")
    ok = _strict_count(columns.get("ok"), "column_drift_report.summary.ok")
    drift = _strict_count(columns.get("drift"), "column_drift_report.summary.drift")
    unknown = _strict_count(columns.get("unknown"), "column_drift_report.summary.unknown")
    if probed <= 0 or ok + drift + unknown != probed:
        raise ProvenanceError("column-drift probe counts are incomplete or inconsistent")
    column_rows = columns_report.get("column_drift")
    if not isinstance(column_rows, list) or len(column_rows) != drift:
        raise ProvenanceError("column_drift_report rows do not match summary drift count")
    if unknown != 0:
        raise ProvenanceError(f"column-drift report has {unknown} unknown probes; cannot approve a bounded apply set")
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
