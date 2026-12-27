#!/usr/bin/env python3
"""Compare live Supabase migration payloads with runnable and archived SQL.

Exact identity uses Git blob SHA-1 over UTF-8 SQL bytes. Filename/version/name
matching is only a diagnostic hint, never proof that a migration was applied.
Archived .sql.txt files are compared after removing their standard archive
header; their payloads are never treated as runnable migrations.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import re
from collections import Counter, defaultdict
from pathlib import Path
from typing import Any

ARCHIVE_HEADER_END = (
    "-- Do not move into supabase/migrations or replay against any database.\n\n"
)


def git_blob_sha(content: bytes) -> str:
    header = f"blob {len(content)}\0".encode("ascii")
    return hashlib.sha1(header + content).hexdigest()


def normalize_name(value: str) -> str:
    name = Path(value).name
    if name.endswith(".sql"):
        name = name[:-4]
    if name.endswith(".sql.txt"):
        name = name[:-8]
    name = re.sub(r"^\d{14}_", "", name)
    name = re.sub(r"^m(?=\d{3}_)", "", name, flags=re.IGNORECASE)
    name = re.sub(r"^\d{3,4}_", "", name)
    return name.casefold()


def load_rows(path: Path) -> list[dict[str, Any]]:
    data = json.loads(path.read_text(encoding="utf-8"))
    if isinstance(data, dict) and "result" in data:
        data = data["result"]
    if isinstance(data, dict) and "rows" in data:
        data = data["rows"]
    if not isinstance(data, list):
        raise ValueError("Ledger export must be a JSON array of row objects")
    return data


def archive_payload(path: Path) -> bytes:
    content = path.read_text(encoding="utf-8")
    if ARCHIVE_HEADER_END not in content:
        raise ValueError(f"Missing archival-only header in {path}")
    return content.split(ARCHIVE_HEADER_END, 1)[1].encode("utf-8")


def reconcile(
    rows: list[dict[str, Any]],
    migrations_dir: Path,
    archive_dir: Path | None = None,
) -> dict[str, Any]:
    files = sorted(p for p in migrations_dir.glob("*.sql") if p.is_file())
    file_records = [
        {
            "path": str(p),
            "name": p.name,
            "sha": git_blob_sha(p.read_bytes()),
            "normalized_name": normalize_name(p.name),
        }
        for p in files
    ]
    archive_files = (
        sorted(p for p in archive_dir.glob("*.sql.txt") if p.is_file())
        if archive_dir and archive_dir.exists()
        else []
    )
    archive_records = [
        {
            "path": str(p),
            "name": p.name,
            "sha": git_blob_sha(archive_payload(p)),
        }
        for p in archive_files
    ]

    by_sha: dict[str, list[dict[str, str]]] = defaultdict(list)
    by_name: dict[str, list[dict[str, str]]] = defaultdict(list)
    by_archive_sha: dict[str, list[dict[str, str]]] = defaultdict(list)
    for item in file_records:
        by_sha[item["sha"]].append(item)
        by_name[item["normalized_name"]].append(item)
    for item in archive_records:
        by_archive_sha[item["sha"]].append(item)

    exact_rows = []
    archive_matches = []
    name_candidates = []
    empty_rows = []
    multi_rows = []
    unmatched_rows = []
    for row in rows:
        count = int(row.get("statement_count") or 0)
        if count == 0:
            empty_rows.append(row)
            continue
        if count != 1:
            multi_rows.append(row)
            continue
        sha = row.get("git_blob_sha")
        matches = by_sha.get(str(sha), []) if sha else []
        if matches:
            exact_rows.append({
                "version": row.get("version"),
                "ledger_name": row.get("name"),
                "git_blob_sha": sha,
                "repo_files": [m["name"] for m in matches],
            })
            continue
        archived = by_archive_sha.get(str(sha), []) if sha else []
        if archived:
            archive_matches.append({
                "version": row.get("version"),
                "ledger_name": row.get("name"),
                "git_blob_sha": sha,
                "archive_files": [m["name"] for m in archived],
            })
            continue
        candidates = by_name.get(normalize_name(str(row.get("name") or "")), [])
        if candidates:
            name_candidates.append({
                "version": row.get("version"),
                "ledger_name": row.get("name"),
                "ledger_git_blob_sha": sha,
                "candidate_files": [
                    {"name": c["name"], "git_blob_sha": c["sha"]} for c in candidates
                ],
            })
        else:
            unmatched_rows.append({
                "version": row.get("version"),
                "ledger_name": row.get("name"),
                "git_blob_sha": sha,
            })

    exact_file_names = {name for item in exact_rows for name in item["repo_files"]}
    archive_file_names = {name for item in archive_matches for name in item["archive_files"]}
    name_counts = Counter(str(r.get("name") or "") for r in rows)
    duplicate_names = [
        {"name": name, "count": count}
        for name, count in sorted(name_counts.items()) if count > 1
    ]
    return {
        "summary": {
            "ledger_rows": len(rows),
            "repo_sql_files": len(file_records),
            "archive_sql_files": len(archive_records),
            "single_statement_ledger_rows": sum(
                1 for r in rows if int(r.get("statement_count") or 0) == 1
            ),
            "empty_statement_ledger_rows": len(empty_rows),
            "multi_statement_ledger_rows": len(multi_rows),
            "exact_content_match_ledger_rows": len(exact_rows),
            "unique_exact_repo_files": len(exact_file_names),
            "archived_content_match_ledger_rows": len(archive_matches),
            "unique_exact_archive_files": len(archive_file_names),
            "same_name_but_content_differs_rows": len(name_candidates),
            "no_name_candidate_rows": len(unmatched_rows),
            "repo_files_not_byte_identical_to_any_ledger_payload": len(files) - len(exact_file_names),
            "duplicate_ledger_names": len(duplicate_names),
        },
        "exact_content_matches": exact_rows,
        "archived_content_matches": archive_matches,
        "same_name_content_mismatches": name_candidates,
        "ledger_rows_without_name_candidate": unmatched_rows,
        "empty_statement_rows": empty_rows,
        "multi_statement_rows": multi_rows,
        "duplicate_ledger_names": duplicate_names,
        "repo_files_without_exact_content_match": [
            item["name"] for item in file_records if item["name"] not in exact_file_names
        ],
        "interpretation": (
            "Only exact Git blob SHA matches prove byte-identical SQL payloads. "
            "Archived SQL is matched after removing its archival-only header and "
            "is not runnable. A same-name mismatch or repository file without an "
            "exact match does not prove a missing/unapplied migration. Do not replay."
        ),
    }


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--ledger-json", required=True, type=Path)
    parser.add_argument("--migrations-dir", default=Path("supabase/migrations"), type=Path)
    parser.add_argument(
        "--archive-dir",
        default=Path("docs/security/migration-ledger-archive"),
        type=Path,
    )
    parser.add_argument("--output", type=Path)
    args = parser.parse_args()
    report = reconcile(load_rows(args.ledger_json), args.migrations_dir, args.archive_dir)
    rendered = json.dumps(report, indent=2, sort_keys=True)
    if args.output:
        args.output.write_text(rendered + "\n", encoding="utf-8")
    else:
        print(rendered)


if __name__ == "__main__":
    main()
