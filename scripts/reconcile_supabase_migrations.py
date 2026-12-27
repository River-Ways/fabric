#!/usr/bin/env python3
"""Compare Supabase migration ledger payloads with repository SQL files.

The exact identity check uses Git's blob SHA-1 format over the UTF-8 SQL text.
Filename/version/name matching is retained only as a diagnostic hint; it is
never treated as proof that a migration was applied or is missing.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import re
from collections import Counter, defaultdict
from pathlib import Path
from typing import Any


def git_blob_sha(content: bytes) -> str:
    header = f"blob {len(content)}\\0".encode("ascii")
    return hashlib.sha1(header + content).hexdigest()


def normalize_name(value: str) -> str:
    name = Path(value).name
    if name.endswith(".sql"):
        name = name[:-4]
    name = re.sub(r"^\\d{14}_", "", name)
    name = re.sub(r"^m(?=\\d{3}_)", "", name, flags=re.IGNORECASE)
    name = re.sub(r"^\\d{3,4}_", "", name)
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


def reconcile(rows: list[dict[str, Any]], migrations_dir: Path) -> dict[str, Any]:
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
    by_sha: dict[str, list[dict[str, str]]] = defaultdict(list)
    by_name: dict[str, list[dict[str, str]]] = defaultdict(list)
    for item in file_records:
        by_sha[item["sha"]].append(item)
        by_name[item["normalized_name"]].append(item)

    exact_rows = []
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

    exact_file_names = {
        name for item in exact_rows for name in item["repo_files"]
    }
    name_counts = Counter(str(r.get("name") or "") for r in rows)
    duplicate_names = [
        {"name": name, "count": count}
        for name, count in sorted(name_counts.items()) if count > 1
    ]
    return {
        "summary": {
            "ledger_rows": len(rows),
            "repo_sql_files": len(file_records),
            "single_statement_ledger_rows": sum(
                1 for r in rows if int(r.get("statement_count") or 0) == 1
            ),
            "empty_statement_ledger_rows": len(empty_rows),
            "multi_statement_ledger_rows": len(multi_rows),
            "exact_content_match_ledger_rows": len(exact_rows),
            "unique_exact_repo_files": len(exact_file_names),
            "same_name_but_content_differs_rows": len(name_candidates),
            "no_name_candidate_rows": len(unmatched_rows),
            "repo_files_not_byte_identical_to_any_ledger_payload": len(files) - len(exact_file_names),
            "duplicate_ledger_names": len(duplicate_names),
        },
        "exact_content_matches": exact_rows,
        "same_name_content_mismatches": name_candidates,
        "ledger_rows_without_name_candidate": unmatched_rows,
        "empty_statement_rows": empty_rows,
        "multi_statement_rows": multi_rows,
        "duplicate_ledger_names": duplicate_names,
        "repo_files_without_exact_content_match": [
            item["name"] for item in file_records if item["name"] not in exact_file_names
        ],
        "interpretation": (
            "Only exact Git blob SHA matches prove byte-identical repository content. "
            "A same-name mismatch or a repository file without an exact match does not "
            "by itself prove a missing/unapplied migration; it may reflect edits, "
            "renames, out-of-band SQL, or a different historical source. Do not replay."
        ),
    }


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--ledger-json", required=True, type=Path)
    parser.add_argument("--migrations-dir", default=Path("supabase/migrations"), type=Path)
    parser.add_argument("--output", type=Path)
    args = parser.parse_args()
    report = reconcile(load_rows(args.ledger_json), args.migrations_dir)
    rendered = json.dumps(report, indent=2, sort_keys=True)
    if args.output:
        args.output.write_text(rendered + "\\n", encoding="utf-8")
    else:
        print(rendered)


if __name__ == "__main__":
    main()
