#!/usr/bin/env python3
"""Reconcile the repository's declared schema against the live production catalog.

Issue #974 asks whether the repository faithfully describes production. The
migration ledger cannot answer that on its own: its ``version`` column is an
apply-time timestamp, its ``name`` column does not consistently match repository
filenames, and some objects were applied out of band. So this tool does not
trust the ledger as the accounting device. It measures the two things that can
be observed:

  1. PRESENCE - every object the repository declares (after resolving DROPs and
                later-file-wins) must exist in the live catalog.
  2. DRIFT    - a function can exist under the right name and signature while
                its body was changed out of band. That is how the entitlement
                gate silently became fail-open, so bodies are fingerprinted and
                compared.

Objects are attributed to the migration that declares them, so a gap names the
file that would close it. Read-only: issues SELECTs only.

Usage:
    python3 scripts/reconcile_unrecorded_migrations.py --md out.md --json out.json
Requires SUPABASE_DB_URL.
"""

from __future__ import annotations

import argparse
import hashlib
import importlib.util
import json
import os
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MIGRATIONS = ROOT / "supabase" / "migrations"

RE_COMMENT = re.compile(r"--[^\n]*")
RE_BLOCK_COMMENT = re.compile(r"/\*.*?\*/", re.DOTALL)
RE_DOLLAR_OPEN = re.compile(r"\$([A-Za-z0-9_]*)\$")


def load_generator():
    """Reuse the contract generator's SQL parser instead of writing a second one."""
    path = ROOT / "scripts" / "generate_contract_manifest.py"
    spec = importlib.util.spec_from_file_location("contract_generator", path)
    module = importlib.util.module_from_spec(spec)
    assert spec.loader is not None
    spec.loader.exec_module(module)
    return module


def normalize(text: str) -> str:
    text = RE_BLOCK_COMMENT.sub(" ", text)
    text = RE_COMMENT.sub(" ", text)
    text = text.replace("public.", "")
    return re.sub(r"\s+", " ", text).strip().strip(";").strip().lower()


def fingerprint(text: str) -> str:
    return hashlib.sha256(normalize(text).encode("utf-8")).hexdigest()[:16]


def psql(sql: str) -> str:
    url = os.environ.get("SUPABASE_DB_URL")
    if not url:
        sys.exit("SUPABASE_DB_URL is not set")
    # Field separator 0x01, record separator 0x02. `prosrc` is multi-line, so a
    # line-based reader silently keeps only the first line of every function
    # body - which reports every multi-line function as drifted. Records must be
    # delimited explicitly.
    result = subprocess.run(
        ["psql", url, "-tA", "-F", "\x01", "-R", "\x02", "-v", "ON_ERROR_STOP=1", "-c", sql],
        capture_output=True,
        text=True,
    )
    if result.returncode != 0:
        sys.exit(f"psql failed: {result.stderr.strip()}")
    return result.stdout


def live_catalog() -> dict:
    relations = {
        value.strip()
        for value in psql(
            "select c.relname from pg_class c join pg_namespace n on n.oid = c.relnamespace "
            "where n.nspname = 'public' and c.relkind in ('r','p','v','m','f')"
        ).split("\x02")
        if value.strip()
    }

    functions: dict[str, set[str]] = {}
    for record in psql(
        "select p.proname, coalesce(p.prosrc, '') from pg_proc p "
        "join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public'"
    ).split("\x02"):
        if not record.strip():
            continue
        name, _, src = record.partition("\x01")
        functions.setdefault(name.strip(), set()).add(fingerprint(src))

    buckets = {
        value.strip() for value in psql("select id from storage.buckets").split("\x02") if value.strip()
    }
    return {"relations": relations, "functions": functions, "buckets": buckets}


def file_function_bodies(generator, path: Path) -> dict[str, set[str]]:
    """Fingerprints of each function body declared in one file, keyed by name."""
    text = generator.strip_sql_comments(path.read_text(encoding="utf-8", errors="replace"))
    heads = list(generator.RE_FUNCTION_HEAD.finditer(text))
    bodies: dict[str, set[str]] = {}
    for index, head in enumerate(heads):
        name = head.group(1)
        args = generator.extract_balanced_args(text, head.end())
        # Bound to this statement: the next function head is the boundary, so a
        # function without a dollar-quoted body cannot borrow its neighbour's.
        statement_end = heads[index + 1].start() if index + 1 < len(heads) else len(text)
        close = head.end() + len(args)
        opener = RE_DOLLAR_OPEN.search(text[close:statement_end])
        if not opener:
            continue
        tag = opener.group(1)
        body_start = close + opener.end()
        body_end = text.find(f"${tag}$", body_start)
        if body_end == -1 or body_end > statement_end:
            continue
        bodies.setdefault(name, set()).add(fingerprint(text[body_start:body_end]))
    return bodies


def ledger_accounting() -> dict:
    names = {
        value.strip()
        for value in psql("select name from supabase_migrations.schema_migrations").split("\x02")
        if value.strip()
    }
    max_version = (
        psql("select coalesce(max(version), '') from supabase_migrations.schema_migrations")
        .strip()
        .strip("\x02")
    )
    files = sorted(MIGRATIONS.glob("*.sql"))

    numeric_newer, unmatched = [], []
    for path in files:
        match = re.match(r"(\d{14})", path.name)
        if match and max_version and match.group(1) > max_version:
            numeric_newer.append(path.name)
        if path.stem not in names:
            unmatched.append(path.name)

    return {
        "ledger_rows": len(names),
        "max_recorded_version": max_version,
        "repo_migrations": len(files),
        "numeric_prefix_newer_than_max": len(numeric_newer),
        "repo_files_not_matched_by_name": len(unmatched),
        "sample_numeric_newer": numeric_newer[:10],
        "sample_unmatched": unmatched[:10],
    }


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--md", dest="md_out")
    parser.add_argument("--json", dest="json_out")
    args = parser.parse_args()

    generator = load_generator()
    tables, views, functions, buckets = generator.parse_migrations()
    live = live_catalog()

    # A function defined by more than one file cannot be attributed to a single
    # body with confidence: a later file may redefine it, or declare only an
    # additional overload. Comparing those produces false drift (measured: 549
    # of 645 names), so drift is only asserted where exactly one file declares
    # the name.
    defining_files: dict[str, set[str]] = {}
    for path in sorted(MIGRATIONS.glob("*.sql")):
        text = generator.strip_sql_comments(path.read_text(encoding="utf-8", errors="replace"))
        for head in generator.RE_FUNCTION_HEAD.finditer(text):
            defining_files.setdefault(head.group(1), set()).add(path.name)

    body_cache: dict[str, dict[str, set[str]]] = {}

    def bodies_for(migration: str) -> dict[str, set[str]]:
        if migration not in body_cache:
            path = MIGRATIONS / migration
            body_cache[migration] = file_function_bodies(generator, path) if path.exists() else {}
        return body_cache[migration]

    gaps: dict[str, list[str]] = {}
    drifted: dict[str, list[str]] = {}

    for name, migration in sorted(tables.items()):
        if name not in live["relations"]:
            gaps.setdefault(migration, []).append(f"table {name}")
    for name, migration in sorted(views.items()):
        if name not in live["relations"]:
            gaps.setdefault(migration, []).append(f"view {name}")
    for name, migration in sorted(buckets.items()):
        if name not in live["buckets"]:
            gaps.setdefault(migration, []).append(f"bucket {name}")
    for name, entry in sorted(functions.items()):
        migration = entry["defined_in"]
        if name not in live["functions"]:
            gaps.setdefault(migration, []).append(f"function {name}")
            continue
        if len(defining_files.get(name, ())) != 1:
            continue
        declared = bodies_for(migration).get(name)
        if declared and not (declared & live["functions"][name]):
            drifted.setdefault(migration, []).append(f"function {name}")

    affected = sorted(set(gaps) | set(drifted))
    rows = [
        {
            "migration": migration,
            "missing": sorted(gaps.get(migration, [])),
            "drifted": sorted(drifted.get(migration, [])),
        }
        for migration in affected
    ]

    payload = {
        "ledger": ledger_accounting(),
        "declared_objects": {
            "tables": len(tables),
            "views": len(views),
            "functions": len(functions),
            "buckets": len(buckets),
        },
        "missing_object_count": sum(len(r["missing"]) for r in rows),
        "drifted_function_count": sum(len(r["drifted"]) for r in rows),
        "affected_migrations": len(rows),
        "rows": rows,
    }

    if args.json_out:
        Path(args.json_out).write_text(json.dumps(payload, indent=2) + "\n", encoding="utf-8")

    if args.md_out:
        ledger = payload["ledger"]
        lines = [
            "# Repository to production schema reconciliation",
            "",
            "Read-only. Objects are attributed to the migration that declares them,",
            "after resolving DROPs and later-file-wins.",
            "",
            "## Ledger accounting",
            "",
            f"- ledger rows: **{ledger['ledger_rows']}**",
            f"- highest recorded version: `{ledger['max_recorded_version']}`",
            f"- repository migrations: **{ledger['repo_migrations']}**",
            f"- numeric-prefixed files newer than the highest recorded version: **{ledger['numeric_prefix_newer_than_max']}**",
            f"- repository files whose name is absent from the ledger: **{ledger['repo_files_not_matched_by_name']}**",
            "",
            "The ledger `version` is an apply-time timestamp and its `name` does not",
            "consistently match repository filenames, so the ledger is reported but not",
            "used to decide what is applied.",
            "",
            "## Declared schema against live catalog",
            "",
            f"- declared: {payload['declared_objects']['tables']} tables, "
            f"{payload['declared_objects']['views']} views, "
            f"{payload['declared_objects']['functions']} functions, "
            f"{payload['declared_objects']['buckets']} buckets",
            f"- missing objects: **{payload['missing_object_count']}**",
            f"- functions whose live body differs from the declaring migration: **{payload['drifted_function_count']}**",
            f"- migrations affected: **{payload['affected_migrations']}**",
            "",
        ]
        if rows:
            lines += ["| Migration | Missing | Drifted |", "|---|---|---|"]
            for row in rows:
                missing = ", ".join(row["missing"]) or "-"
                drift = ", ".join(row["drifted"]) or "-"
                lines.append(f"| `{row['migration']}` | {missing} | {drift} |")
        Path(args.md_out).write_text("\n".join(lines) + "\n", encoding="utf-8")

    print(json.dumps({k: v for k, v in payload.items() if k != "rows"}, indent=2))
    for row in rows:
        print(f"  {row['migration']}")
        for item in row["missing"]:
            print(f"     MISSING  {item}")
        for item in row["drifted"]:
            print(f"     DRIFTED  {item}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
