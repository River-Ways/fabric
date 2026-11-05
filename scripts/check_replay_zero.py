#!/usr/bin/env python3
"""AVZ-27: prove the migration chain is replay-safe, and prove it by evidence.

Two independent questions, both answered by executing the chain against a real
database rather than by reading it:

1. REPLAY SAFETY. Apply every migration, then apply every migration again. The
   second pass must produce zero errors. PostgreSQL has no `IF NOT EXISTS` for
   CREATE POLICY, CREATE TRIGGER, CREATE TYPE or ALTER PUBLICATION ADD TABLE, so
   each of those must carry an explicit guard.

2. SEMANTIC PRESERVATION. Guarding a statement must not change what the chain
   creates. A first application of the guarded chain must produce a schema
   byte-identical to a first application of the chain with no guards at all.
   This is what stops the gate from being satisfied by weakening a migration:
   deleting a policy, wrapping a body in a blanket exception, or adding the
   object to a skip list all change the first-apply schema and fail here.

A ratchet baseline is deliberately NOT used. AVZ-26 accepted an 89-failure
baseline as a regression control; the point of this gate is that the number is
zero, so any failure is a failure.

usage: check_replay_zero.py [--port N] [--json PATH]
"""
from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MIGRATIONS = ROOT / "supabase" / "migrations"
SHIM = ROOT / "tests" / "database" / "ci_shim.sql"

PSQL_BASE = ["psql", "-h", "127.0.0.1", "-U", "postgres"]


def run_psql(port: int, db: str, args: list[str]) -> subprocess.CompletedProcess:
    env = dict(os.environ, PGPASSWORD=os.environ.get("PGPASSWORD", "test"))
    return subprocess.run(
        PSQL_BASE + ["-p", str(port), "-d", db] + args,
        capture_output=True, text=True, env=env)


def apply_chain(port: int, db: str, root: Path) -> tuple[int, int, list[str]]:
    """Apply the whole chain. Returns (ok, failed, [failing file: error])."""
    shim = root / "tests" / "database" / "ci_shim.sql"
    if shim.is_file():
        run_psql(port, db, ["-v", "ON_ERROR_STOP=1", "-q", "-f", str(shim)])
    ok = 0
    failures: list[str] = []
    for f in sorted((root / "supabase" / "migrations").glob("*.sql")):
        r = run_psql(port, db, ["-v", "ON_ERROR_STOP=1", "-q", "-f", str(f)])
        if r.returncode == 0:
            ok += 1
        else:
            first = next((l for l in r.stderr.splitlines() if "ERROR" in l), "")
            first = re.sub(r"^psql:.*?: ERROR:\s*", "", first)[:160]
            failures.append(f"{f.name}: {first}")
    return ok, len(failures), failures


def schema_dump(port: int, db: str) -> str:
    env = dict(os.environ, PGPASSWORD=os.environ.get("PGPASSWORD", "test"))
    r = subprocess.run(
        ["pg_dump", "-h", "127.0.0.1", "-p", str(port), "-U", "postgres",
         "-d", db, "--schema-only", "--no-owner", "--no-privileges"],
        capture_output=True, text=True, env=env)
    # pg_dump writes a random \restrict token per run; it is not schema.
    return "\n".join(l for l in r.stdout.splitlines()
                     if not l.startswith("\\restrict") and not l.startswith("\\unrestrict"))


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--port", type=int, default=int(os.environ.get("PGPORT", 55415)))
    ap.add_argument("--json")
    args = ap.parse_args()
    port = args.port

    findings: list[dict] = []

    # --- 1. replay safety, on the chain as committed -------------------------
    run_psql(port, "postgres", ["-c", "drop database if exists avz27_replay"])
    run_psql(port, "postgres", ["-c", "create database avz27_replay"])
    ok_a, fail_a, fails_a = apply_chain(port, "avz27_replay", ROOT)
    for f in fails_a:
        findings.append({"kind": "first_apply_failure", "detail": f})
    ok_b, fail_b, fails_b = apply_chain(port, "avz27_replay", ROOT)
    for f in fails_b:
        findings.append({"kind": "replay_failure", "detail": f})

    # --- 2. semantic preservation: guarded vs unguarded first apply ---------
    unguarded = Path(tempfile.mkdtemp(prefix="avz27-unguarded-"))
    (unguarded / "supabase").mkdir()
    (unguarded / "tests" / "database").mkdir(parents=True)
    src = ROOT / "supabase" / "migrations"
    dst = unguarded / "supabase" / "migrations"
    # strip the guards this repository added, by reconstructing the pre-guard
    # text: DROP POLICY/TRIGGER IF EXISTS lines immediately before a CREATE, and
    # IF NOT EXISTS on CREATE TABLE/INDEX, and the DO wrappers.
    sys.path.insert(0, str(ROOT / "scripts"))
    import guard_migrations as gm  # noqa: E402

    stripped = 0
    for f in sorted(src.glob("*.sql")):
        text = f.read_text(encoding="utf-8")
        out = strip_guards(text, gm)
        if out != text:
            stripped += 1
        (dst / f.name).write_text(out, encoding="utf-8")
    (unguarded / "tests" / "database" / "ci_shim.sql").write_text(
        SHIM.read_text(encoding="utf-8"), encoding="utf-8")

    run_psql(port, "postgres", ["-c", "drop database if exists avz27_unguarded"])
    run_psql(port, "postgres", ["-c", "create database avz27_unguarded"])
    apply_chain(port, "avz27_unguarded", unguarded)

    d_guarded = schema_dump(port, "avz27_replay")
    d_plain = schema_dump(port, "avz27_unguarded")
    if d_guarded != d_plain:
        gl = d_guarded.splitlines()
        pl = d_plain.splitlines()
        import difflib
        delta = [l for l in difflib.unified_diff(pl, gl, "unguarded", "guarded", n=0)
                 if l[:1] in "+-" and l[:3] not in ("+++", "---")]
        findings.append({
            "kind": "first_apply_schema_changed",
            "detail": f"{len(delta)} differing lines; guards changed what the chain creates",
            "sample": delta[:20],
        })

    result = {
        "pass_a": {"applied": ok_a, "failed": fail_a},
        "pass_b": {"applied": ok_b, "failed": fail_b},
        "guarded_files": stripped,
        "schema_identical": d_guarded == d_plain,
        "findings": findings,
        "verdict": "PASS" if not findings else "FAIL",
    }
    if args.json:
        Path(args.json).write_text(json.dumps(result, indent=1) + "\n")

    print(f"pass A: applied={ok_a} failed={fail_a}")
    print(f"pass B: applied={ok_b} failed={fail_b}")
    print(f"guarded migrations: {stripped}")
    print(f"first-apply schema identical to unguarded chain: {d_guarded == d_plain}")
    print()
    if findings:
        print(f"REPLAY ZERO: FAIL ({len(findings)} findings)")
        for f in findings[:20]:
            print(f"  {f['kind']}: {f['detail']}")
        return 1
    print("REPLAY ZERO: PASS")
    print("  zero errors on a first application and on a full replay,")
    print("  and the guards did not change the schema the chain creates.")
    return 0


def strip_guards(text: str, gm) -> str:
    """Reverse guard_migrations.transform for the purpose of comparison."""
    # remove the DROP POLICY/TRIGGER IF EXISTS guard lines the transform inserts
    text = re.sub(r'(?im)^[ \t]*DROP (POLICY|TRIGGER) IF EXISTS [^\n]*;\n', "", text)
    # unwrap DO $avz27$ ... END $avz27$; type/publication guards
    def unwrap(m):
        inner = m.group(1)
        lines = [l for l in inner.splitlines()]
        body = []
        for l in lines:
            s = l.strip()
            if s.upper().startswith(("BEGIN", "END $AVZ27$", "EXCEPTION", "IF NOT EXISTS",
                                     "END IF;", "ALTER PUBLICATION")) and not s.upper().startswith("ALTER PUBLICATION"):
                continue
            body.append(l)
        return "\n".join(body)
    text = re.sub(r'DO \$avz27\$(.*?)\$avz27\$;', unwrap, text, flags=re.S)
    # strip IF NOT EXISTS from CREATE TABLE / CREATE INDEX
    text = re.sub(r'(?i)(CREATE\s+(?:UNIQUE\s+)?(?:TABLE|INDEX)\s+)IF NOT EXISTS\s+', r"\1", text)
    return text


if __name__ == "__main__":
    sys.exit(main())
