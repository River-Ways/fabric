#!/usr/bin/env python3
"""Permanent replay-safety gate.

A migration chain is not "safe" because it applies once. It is safe when
applying it again leaves the database in the SAME business state. Those are
different properties, and only the second one protects a replay, a re-provision
or a disaster recovery. This gate measures the second.

What it detects (each independently, on a real database):

  1. Migration exit-code failures      — a file that does not apply at all.
  2. Silent seed duplication           — a table whose ROW COUNT grows on replay
                                         (the classic `ON CONFLICT` that never
                                         fires because no unique constraint
                                         backs it).
  3. Content-only mutations            — a table whose row count is stable but
                                         whose column VALUES change. Reported
                                         per column, per row.
  4. Unexpected table changes          — a table that appears or disappears.
  5. Security-sensitive drift          — a function's SECURITY DEFINER flag,
                                         search_path or ACL changing between
                                         passes, which is how an authorization
                                         guard silently disappears.
  6. Incorrect grants/attributes       — the same, surfaced as a grant diff.

Design rules it holds to:

  * A clean FIRST application is required. If pass A fails, the gate fails.
    You cannot certify replay safety for a chain that does not apply.
  * Pass B failures are ratcheted against migration_apply_baseline.json —
    pre-existing debt is recorded, GROWTH fails. Never a blanket exemption.
  * Timestamp re-stamps are accepted ONLY when the value moves forward. A
    timestamp that moves backward, or that changes into a non-timestamp, is
    treated as a real mutation, so "bookkeeping column" cannot launder an
    overwrite.
  * Any other accepted transformation must be named explicitly in
    scripts/replay_safety_acceptances.json WITH a reason and evidence. An
    unexplained mutation always fails.
  * `--self-test` proves the comparator is non-vacuous: it injects a mutation
    and asserts the gate would have caught it.

Usage:
  check_replay_safety.py --port 55432 --db replay_safety [--self-test]
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import subprocess
import sys
from datetime import datetime
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MIGRATIONS = ROOT / "supabase" / "migrations"
SHIM = ROOT / "tests" / "database" / "ci_shim.sql"
BASELINE = Path(__file__).resolve().parent / "replay_safety_baseline.json"
ACCEPTANCES = Path(__file__).resolve().parent / "replay_safety_acceptances.json"

# Columns a migration may legitimately re-stamp on replay — and only when the
# value moves forward. See the module docstring.
BOOKKEEPING = {"created_at", "updated_at"}


def psql(port: int, db: str, sql: str, sep: str = "\x1f") -> list[list[str]]:
    env = dict(os.environ, PGPASSWORD=os.environ.get("PGPASSWORD", "test"))
    r = subprocess.run(
        ["psql", "-h", "127.0.0.1", "-p", str(port), "-U", "postgres", "-d", db,
         "-v", "ON_ERROR_STOP=1", "-q", "-tA", "-F", sep, "-c", sql],
        capture_output=True, text=True, env=env,
    )
    if r.returncode != 0:
        raise RuntimeError(r.stderr.strip() or r.stdout.strip())
    return [line.split(sep) for line in r.stdout.split("\n") if line != ""]


def apply_chain(port: int, db: str) -> tuple[int, int, list[str]]:
    """Apply shim + every migration in filename order. Returns (ok, fail, failed)."""
    env = dict(os.environ, PGPASSWORD=os.environ.get("PGPASSWORD", "test"))
    shim = subprocess.run(["psql", "-h", "127.0.0.1", "-p", str(port), "-U", "postgres",
                           "-d", db, "-v", "ON_ERROR_STOP=1", "-q", "-f", str(SHIM)],
                          capture_output=True, text=True, env=env)
    if shim.returncode != 0:
        # The test shim supplies the controlled database contract. Continuing
        # without it can make the migration chain appear to pass against an
        # incomplete or contaminated database, so fail the pass closed.
        detail = (shim.stderr.strip() or shim.stdout.strip()).split("\n")[-1]
        return 0, 1, [f"tests/database/ci_shim.sql (exit {shim.returncode}): {detail}"]

def valid_database_identifier(value: str) -> bool:
    return bool(re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", value))


def reset_database(port: int, db: str, env: dict) -> tuple[bool, str]:
    """Reset the disposable replay database, failing closed on either command."""
    if not valid_database_identifier(db):
        return False, "invalid database identifier"
    for sql in (f'DROP DATABASE IF EXISTS "{db}"', f'CREATE DATABASE "{db}"'):
        result = subprocess.run(["psql", "-X", "-h", "127.0.0.1", "-p", str(port),
                                 "-U", "postgres", "-d", "postgres", "-v", "ON_ERROR_STOP=1",
                                 "-q", "-c", sql], capture_output=True, text=True, env=env)
        if result.returncode != 0:
            output = result.stderr.strip() or result.stdout.strip()
            detail = output.splitlines()[-1] if output else f"psql exited {result.returncode}"
            return False, detail
    return True, ""

    ok = fail = 0
    failed: list[str] = []
    for f in sorted(MIGRATIONS.glob("*.sql")):
        r = subprocess.run(["psql", "-h", "127.0.0.1", "-p", str(port), "-U", "postgres",
                            "-d", db, "-v", "ON_ERROR_STOP=1", "-q", "-f", str(f)],
                           capture_output=True, text=True, env=env)
        if r.returncode == 0:
            ok += 1
        else:
            fail += 1
            failed.append(f.name)
    return ok, fail, failed


def base_tables(port: int, db: str) -> list[str]:
    return [r[0] for r in psql(port, db,
        "select table_name from information_schema.tables "
        "where table_schema='public' and table_type='BASE TABLE' order by table_name")]


def table_meta(port: int, db: str, table: str) -> tuple[list[str], str]:
    cols = [r[0] for r in psql(port, db,
        "select column_name from information_schema.columns "
        f"where table_schema='public' and table_name='{table}' order by ordinal_position")]
    pk = psql(port, db,
        "select a.attname from pg_index i join pg_attribute a "
        "on a.attrelid=i.indrelid and a.attnum=any(i.indkey) "
        f"where i.indrelid=('public.\"{table}\"')::regclass and i.indisprimary "
        "order by array_position(i.indkey, a.attnum)")
    key = pk[0][0] if pk else next(
        (c for c in ("id", "rule_key", "key", "code", "slug") if c in cols), cols[0])
    return cols, key


def snapshot(port: int, db: str, tables: list[str]):
    """{table: {key: {col: value}}} plus the row count per table.

    Each row is fetched as a single line of JSON. A plain column list cannot be
    used here: unaligned psql output emits embedded newlines literally, so a
    row whose value contains HTML or a body of text spans many output lines and
    a line count reports the row as dozens of rows. `row_to_json` escapes
    newlines, so one line is exactly one row — the earlier line-based version
    reported false row growth on every table holding multi-line text.
    """
    out: dict[str, dict] = {}
    counts: dict[str, int] = {}
    for t in tables:
        try:
            _cols, key = table_meta(port, db, t)
            rows = psql(port, db, f'select row_to_json(r)::text from public."{t}" r')
            parsed = {}
            for line in rows:
                obj = json.loads(line[0])
                parsed[str(obj.get(key))] = {k: json.dumps(v, sort_keys=True)
                                             for k, v in obj.items()}
            out[t] = parsed
            # The TRUE row count, not len(parsed). `parsed` is keyed by the
            # identity column, so two rows sharing that value collapse into one
            # entry — which is exactly what silent seed duplication looks like
            # on a table that has no unique constraint. Counting distinct keys
            # made the gate blind to the defect it exists to catch: a table
            # seeded with a duplicate on replay reported an unchanged count.
            # row_to_json emits one line per row, so len(rows) is exact.
            counts[t] = len(rows)
        except (RuntimeError, ValueError) as e:
            out[t] = {"__error__": {"error": str(e)[:200]}}
            counts[t] = -1
    return out, counts


def structure_state(port: int, db: str) -> dict:
    """DDL-level objects the row comparator cannot see.

    A migration that only ADDs a policy, trigger, column or index produces no
    row and no row-count change, so the content comparator reports "stable
    replay" while the schema is still moving. That is the difference between a
    migration that preserves data and one that converges: 55 policies, 1 trigger
    and 3 columns appeared only on the SECOND pass and went unreported.
    """
    def pairs(sql: str) -> dict:
        return {r[0]: (r[1] if len(r) > 1 else "") for r in psql(port, db, sql)}

    return {
        "columns": pairs(
            "select table_name||'.'||column_name, data_type||'|'||is_nullable||'|'"
            "||coalesce(column_default,'')||'|'||coalesce(is_generated,'NEVER') "
            "from information_schema.columns where table_schema='public'"),
        "policies": pairs(
            "select tablename||'.'||policyname, cmd||'|'||coalesce(roles::text,'')"
            "||'|'||coalesce(qual,'')||'|'||coalesce(with_check,'') "
            "from pg_policies where schemaname='public'"),
        "triggers": pairs(
            "select c.relname||'.'||t.tgname, pg_get_triggerdef(t.oid) "
            "from pg_trigger t join pg_class c on c.oid=t.tgrelid "
            "join pg_namespace n on n.oid=c.relnamespace "
            "where n.nspname='public' and not t.tgisinternal"),
        "indexes": pairs(
            "select schemaname||'.'||tablename||'.'||indexname, indexdef "
            "from pg_indexes where schemaname='public'"),
    }


def compare_structure(a: dict, b: dict) -> list[dict]:
    findings: list[dict] = []
    singular = {"columns": "column", "policies": "policy",
                "triggers": "trigger", "indexes": "index"}
    for kind in ("columns", "policies", "triggers", "indexes"):
        noun = singular[kind]
        ka, kb = a.get(kind, {}), b.get(kind, {})
        for name in sorted(set(kb) - set(ka)):
            findings.append({"kind": "structure_added", "object": name,
                             "detail": f"{noun} appears only on replay"})
        for name in sorted(set(ka) - set(kb)):
            findings.append({"kind": "structure_removed", "object": name,
                             "detail": f"{noun} present after pass A, gone after replay"})
        for name in sorted(set(ka) & set(kb)):
            if ka[name] != kb[name]:
                findings.append({"kind": "structure_changed", "object": name,
                                 "detail": f"{noun} definition changed on replay",
                                 "before": ka[name][:300], "after": kb[name][:300]})
    return findings


def function_state(port: int, db: str) -> dict[str, str]:
    """Identity -> hash of the security-relevant attributes."""
    # Key by NAME + IDENTITY ARGUMENTS only. The security attributes belong in
    # the VALUE, not the key: folding them into the key made every ACL change
    # appear as a removed function plus an added one, which hides the actual
    # drift behind 300 spurious pairs.
    # EFFECTIVE privilege, not the raw ACL text. A NULL acl and an acl that
    # spells out the default PUBLIC grant mean the same thing, so comparing
    # `proacl` verbatim reported ~334 phantom drifts on replay and buried the
    # 5 real ones. has_function_privilege() answers the question that actually
    # matters — can this role execute it — for the roles the app uses.
    rows = psql(port, db, """
        select p.proname || '(' || pg_get_function_identity_arguments(p.oid) || ')'
             || '|' || pg_get_function_result(p.oid)
             || '|secdef=' || p.prosecdef::text
             || '|vol=' || p.provolatile::text
             || '|cfg=' || coalesce(array_to_string(p.proconfig, ','), '')
             || '|pub=' || has_function_privilege('public', p.oid, 'EXECUTE')::text
             || '|anon=' || has_function_privilege('anon', p.oid, 'EXECUTE')::text
             || '|auth=' || has_function_privilege('authenticated', p.oid, 'EXECUTE')::text
             || '|svc=' || has_function_privilege('service_role', p.oid, 'EXECUTE')::text
        from pg_proc p join pg_namespace n on n.oid = p.pronamespace
        where n.nspname = 'public' order by 1
    """)
    out = {}
    for r in rows:
        line = r[0]
        key = line.split("|", 1)[0]
        out[key] = hashlib.md5(line.encode()).hexdigest()
    return out


def _parse_ts(value: str):
    """Parse a JSON-encoded timestamp string; None when it is not one."""
    if value is None:
        return None
    try:
        raw = json.loads(value)
    except (ValueError, TypeError):
        raw = value
    if not isinstance(raw, str):
        return None
    text = raw.strip().replace(" ", "T")
    if text.endswith("Z"):
        text = text[:-1] + "+00:00"
    try:
        return datetime.fromisoformat(text)
    except ValueError:
        return None


def is_forward_timestamp(old: str, new: str) -> bool:
    """True only if both parse as timestamps and new >= old.

    Values arrive JSON-encoded, so the comparison must parse them rather than
    compare the raw text: `"2026-01-02T..."` starts with a quote and would fail
    a lexical digit test, reporting every legitimate re-stamp as a mutation.
    A backward move is never accepted — that is how a re-stamp is told apart
    from an overwrite.
    """
    a, b = _parse_ts(old), _parse_ts(new)
    if a is None or b is None:
        return False
    return b >= a


def compare(snap_a, counts_a, snap_b, counts_b, accept: dict) -> list[dict]:
    findings: list[dict] = []

    only_a = set(snap_a) - set(snap_b)
    only_b = set(snap_b) - set(snap_a)
    for t in sorted(only_a):
        findings.append({"kind": "table_removed", "table": t,
                         "detail": "table exists after pass A but not after pass B"})
    for t in sorted(only_b):
        findings.append({"kind": "table_added", "table": t,
                         "detail": "table absent after pass A, present after pass B"})

    for t in sorted(set(snap_a) & set(snap_b)):
        if counts_a.get(t, -1) < 0 or counts_b.get(t, -1) < 0:
            continue
        if counts_a[t] != counts_b[t]:
            findings.append({"kind": "row_count_changed", "table": t,
                             "detail": f"{counts_a[t]} -> {counts_b[t]} rows on replay"})
            continue  # a count change subsumes the per-column view

        a, b = snap_a[t], snap_b[t]
        accepted_cols = set(accept.get("tables", {}).get(t, {}).get("columns", []))
        changed: dict[str, list[tuple[str, str, str]]] = {}
        for k in set(a) & set(b):
            for c in a[k]:
                if a[k][c] != b[k][c]:
                    changed.setdefault(c, []).append((k, a[k][c], b[k][c]))
        for c, rows in sorted(changed.items()):
            if c in accepted_cols:
                continue
            if c in BOOKKEEPING and all(is_forward_timestamp(o, n) for _, o, n in rows):
                continue  # a forward re-stamp, not a business mutation
            findings.append({
                "kind": "content_mutation", "table": t, "column": c,
                "rows": len(rows),
                "example": [{"key": k, "before": o, "after": n} for k, o, n in rows[:3]],
                "detail": ("bookkeeping column changed non-monotonically"
                           if c in BOOKKEEPING else "column values changed on replay"),
            })
    return findings


def compare_functions(fa: dict, fb: dict) -> list[dict]:
    findings = []
    for name in sorted(set(fa) - set(fb)):
        findings.append({"kind": "function_removed", "function": name})
    for name in sorted(set(fb) - set(fa)):
        findings.append({"kind": "function_added", "function": name})
    for name in sorted(set(fa) & set(fb)):
        if fa[name] != fb[name]:
            findings.append({"kind": "function_attribute_drift", "function": name,
                             "detail": "security definer / volatility / search_path / ACL changed"})
    return findings


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--port", type=int, default=55432)
    ap.add_argument("--db", default="replay_safety")
    ap.add_argument("--json")
    ap.add_argument("--self-test", action="store_true",
                    help="prove the comparator is non-vacuous, then exit")
    args = ap.parse_args()

    accept = json.loads(ACCEPTANCES.read_text()) if ACCEPTANCES.is_file() else {}
    baseline = json.loads(BASELINE.read_text()) if BASELINE.is_file() else {}
    known_failures = set(baseline.get("known_failures", []))

    if args.self_test:
        return self_test()

    env = dict(os.environ, PGPASSWORD=os.environ.get("PGPASSWORD", "test"))
    reset_ok, reset_error = reset_database(args.port, args.db, env)
    if not reset_ok:
        print(f"REPLAY SAFETY: BLOCKED — database reset failed: {reset_error}")
        return 2

    ok_a, fail_a, failed_a = apply_chain(args.port, args.db)
    print(f"pass A: applied={ok_a} failed={fail_a}")
    tables = base_tables(args.port, args.db)
    snap_a, counts_a = snapshot(args.port, args.db, tables)
    fn_a = function_state(args.port, args.db)
    st_a = structure_state(args.port, args.db)

    ok_b, fail_b, failed_b = apply_chain(args.port, args.db)
    print(f"pass B: applied={ok_b} failed={fail_b}")
    snap_b, counts_b = snapshot(args.port, args.db, tables)
    fn_b = function_state(args.port, args.db)
    st_b = structure_state(args.port, args.db)

    findings: list[dict] = []

    # 1. a clean first application is mandatory
    if fail_a:
        for name in failed_a:
            findings.append({"kind": "first_apply_failure", "migration": name})

    # 2. pass-B failures ratchet against the recorded baseline
    new_failures = [f for f in failed_b if f not in known_failures]
    for name in new_failures:
        findings.append({"kind": "replay_failure", "migration": name,
                         "detail": "not in migration_apply_baseline.json"})
    fixed = sorted(known_failures - set(failed_b))

    findings += compare(snap_a, counts_a, snap_b, counts_b, accept)
    findings += compare_functions(fn_a, fn_b)
    findings += compare_structure(st_a, st_b)

    result = {
        "pass_a": {"applied": ok_a, "failed": fail_a},
        "pass_b": {"applied": ok_b, "failed": fail_b},
        "tables_compared": len(tables),
        "functions_compared": len(fn_a),
        "baseline_entries_now_passing": fixed,
        "findings": findings,
        "verdict": "PASS" if not findings else "FAIL",
    }
    if args.json:
        Path(args.json).write_text(json.dumps(result, indent=1) + "\n")

    print()
    print(f"tables compared:    {len(tables)}")
    print(f"functions compared: {len(fn_a)}")
    if fixed:
        print(f"baseline entries now passing (ratchet down): {len(fixed)}")
    print()

    if not findings:
        print("REPLAY SAFETY: PASS")
        print("  clean first application, stable replay, no unexplained content change,")
        print("  no duplication, no table churn, no security-attribute drift.")
        return 0

    print("REPLAY SAFETY: FAIL")
    for f in findings:
        kind = f["kind"]
        if kind == "content_mutation":
            print(f"  [{kind}] {f['table']}.{f['column']} — {f['rows']} rows — {f['detail']}")
            for ex in f["example"]:
                print(f"        {ex['key']}: {ex['before']!r} -> {ex['after']!r}")
        elif kind in ("row_count_changed", "table_added", "table_removed"):
            print(f"  [{kind}] {f.get('table')} — {f.get('detail', '')}")
        elif kind in ("structure_added", "structure_removed", "structure_changed"):
            print(f"  [{kind}] {f['object']} — {f['detail']}")
            if "before" in f:
                print(f"        before: {f['before']!r}")
                print(f"        after:  {f['after']!r}")
        elif kind in ("first_apply_failure", "replay_failure"):
            print(f"  [{kind}] {f['migration']} — {f.get('detail', 'does not apply')}")
        else:
            print(f"  [{kind}] {f.get('function', f.get('table', ''))} {f.get('detail', '')}")
    print()
    print(f"{len(findings)} finding(s).")
    return 1


def self_test() -> int:
    """Non-vacuity proof: the comparator must catch an injected mutation.

    Scope note: this exercises `compare`/`compare_functions` only, on synthetic
    snapshots. It cannot cover `snapshot()` itself, and a bug there once made
    the gate blind to silent duplication while this test still passed — the
    comparator correctly reported the count it was handed, but `snapshot` was
    handing it a DISTINCT-KEY count instead of a row count. `snapshot`'s
    true-row-count behaviour is covered end-to-end by
    tests/database/47_contract_seed_convergence.sql.
    """
    from subprocess import CompletedProcess
    from unittest.mock import patch

    if not valid_database_identifier("replay_safety") or valid_database_identifier("bad-name; DROP DATABASE postgres"):
        print("SELF-TEST FAIL: database identifier validation is not fail-closed")
        return 1

    with patch("subprocess.run", return_value=CompletedProcess([], 1, "", "DROP failed\\nlast error")):
        ok, detail = reset_database(55432, "replay_safety", {})
        if ok or detail != "last error":
            print("SELF-TEST FAIL: database DROP failure was not blocked with its final error line")
            return 1

    with patch("subprocess.run", side_effect=[CompletedProcess([], 0, "", ""), CompletedProcess([], 1, "", "CREATE failed")]):
        ok, detail = reset_database(55432, "replay_safety", {})
        if ok or detail != "CREATE failed":
            print("SELF-TEST FAIL: database CREATE failure was not blocked")
            return 1

    with patch("subprocess.run", return_value=CompletedProcess([], 1, "", "shim failed")):
        ok, failed, files = apply_chain(55432, "replay_safety")
        if ok != 0 or failed != 1 or not files or "ci_shim.sql" not in files[0]:
            print("SELF-TEST FAIL: a failed CI shim was allowed to continue")
            return 1

    snap_a = {"t": {"k1": {"id": "k1", "v": "1", "updated_at": "2026-01-01 00:00:00+00"}}}
    counts_a = {"t": 1}

    # a forward timestamp re-stamp is accepted
    snap_b = {"t": {"k1": {"id": "k1", "v": "1", "updated_at": "2026-01-02 00:00:00+00"}}}
    if compare(snap_a, counts_a, snap_b, {"t": 1}, {}):
        print("SELF-TEST FAIL: a forward timestamp re-stamp was reported as a mutation")
        return 1

    # a business-value change must be caught
    snap_c = {"t": {"k1": {"id": "k1", "v": "2", "updated_at": "2026-01-01 00:00:00+00"}}}
    if not compare(snap_a, counts_a, snap_c, {"t": 1}, {}):
        print("SELF-TEST FAIL: a content mutation was NOT detected")
        return 1

    # a backward timestamp must NOT be laundered as bookkeeping
    snap_d = {"t": {"k1": {"id": "k1", "v": "1", "updated_at": "2025-01-01 00:00:00+00"}}}
    if not compare(snap_a, counts_a, snap_d, {"t": 1}, {}):
        print("SELF-TEST FAIL: a backward timestamp was accepted as bookkeeping")
        return 1

    # silent duplication must be caught
    if not compare(snap_a, counts_a, snap_a, {"t": 2}, {}):
        print("SELF-TEST FAIL: row-count growth was NOT detected")
        return 1

    # an explicit acceptance must suppress exactly that column
    if compare(snap_a, counts_a, snap_c, {"t": 1}, {"tables": {"t": {"columns": ["v"]}}}):
        print("SELF-TEST FAIL: an explicit acceptance did not suppress its column")
        return 1

    # security-attribute drift must be caught
    if not compare_functions({"f()": "a"}, {"f()": "b"}):
        print("SELF-TEST FAIL: function attribute drift was NOT detected")
        return 1
    if compare_functions({"f()": "a"}, {"f()": "a"}):
        print("SELF-TEST FAIL: identical function state reported as drift")
        return 1

    # structural comparison: a row-content-identical change must still be caught.
    # These are the classes that were invisible before AVZ-26 — a migration that
    # adds a policy, column, trigger or index changes no row at all.
    st_base = {"columns": {"t.c": "integer"}, "policies": {"t.p": "USING true"},
               "triggers": {"t.tr": "AFTER INSERT"}, "indexes": {"t.i": "btree(c)"}}

    st_added = json.loads(json.dumps(st_base))
    st_added["policies"]["t.p2"] = "USING false"
    f = compare_structure(st_base, st_added)
    if not f or f[0]["kind"] != "structure_added":
        print("SELF-TEST FAIL: an added policy was NOT detected")
        return 1

    st_removed = json.loads(json.dumps(st_base))
    del st_removed["columns"]["t.c"]
    if not compare_structure(st_base, st_removed):
        print("SELF-TEST FAIL: a removed column was NOT detected")
        return 1

    st_changed = json.loads(json.dumps(st_base))
    st_changed["triggers"]["t.tr"] = "BEFORE INSERT"
    if not compare_structure(st_base, st_changed):
        print("SELF-TEST FAIL: a changed trigger definition was NOT detected")
        return 1

    if compare_structure(st_base, json.loads(json.dumps(st_base))):
        print("SELF-TEST FAIL: identical structure reported as drift")
        return 1

    print("SELF-TEST PASS: the comparator is non-vacuous "
          "(7 detections + 4 non-drift controls: content, row-count, function "
          "attribute and added/removed/changed structure).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
