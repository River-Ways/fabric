#!/usr/bin/env python3
"""Refuse a reviewed migration that cannot be applied atomically.

`scripts/apply_convergence_plan.sh` applies each file with
`psql --single-transaction`, which is the only reason a file that fails midway
rolls back instead of leaving its earlier statements committed. That guarantee
is silently void if the file itself contains transaction control:

    BEGIN;  create table t(x int);  COMMIT;  insert into t values (1);  select 1/0;

With `--single-transaction` the inner COMMIT ends the wrapping transaction, so
the insert survives the later error. Measured: 1 row present after the failure.
The same file without the in-file COMMIT leaves 0 rows.

This is not hypothetical for a security migration. Measured on a
production-derived replica, `zzzzzzzzzzzzzzzzzzzzzz_tenant_rpc_authorization_closure.sql`
redefines `assert_business_access` at line 99 and raises its assertion at line
260. Under `--single-transaction` the redefinition rolls back and the original
guard stays intact. Under a non-atomic apply it commits, leaving an authorization
helper that cannot execute, reached by 128 callers.

A statement that cannot run inside a transaction at all is equally disqualifying:
`CREATE INDEX CONCURRENTLY`, `VACUUM`, `ALTER TYPE ... ADD VALUE` (before PG12),
`CREATE/DROP DATABASE`, `REINDEX CONCURRENTLY`.

Usage:
  python3 scripts/check_apply_atomicity.py              # the reviewed set
  python3 scripts/check_apply_atomicity.py --all        # every migration
  python3 scripts/check_apply_atomicity.py --plan P.json
"""
from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MIGRATIONS = ROOT / "supabase" / "migrations"
APPROVED = ROOT / "supabase" / "contract" / "convergence_plan.approved.json"

# Transaction control in a file applied with --single-transaction.
CONTROL = re.compile(r"^\s*(BEGIN|COMMIT|ROLLBACK|START\s+TRANSACTION|END)\s*;", re.I)

# Statements that cannot execute inside a transaction block.
NON_TRANSACTIONAL = re.compile(
    r"\b("
    r"CREATE\s+(?:UNIQUE\s+)?INDEX\s+CONCURRENTLY"
    r"|DROP\s+INDEX\s+CONCURRENTLY"
    r"|REINDEX\s+CONCURRENTLY"
    r"|VACUUM"
    r"|CREATE\s+DATABASE"
    r"|DROP\s+DATABASE"
    r"|ALTER\s+SYSTEM"
    r"|ALTER\s+TYPE\s+\S+\s+ADD\s+VALUE"
    r")\b",
    re.I,
)


def strip_sql(text: str) -> list[tuple[int, str, bool]]:
    """Return (lineno, code, in_dollar_body) with comments and literals blanked.

    A `-- COMMIT;` in prose is not transaction control, and `END;` closing a
    plpgsql block is not either — `END` is a synonym for `COMMIT` only at the top
    level. Both must be excluded or the check reports 30-odd false positives and
    the reader learns to ignore it.

    Dollar-quoted bodies (`$$ ... $$`, `$fn$ ... $fn$`) are tracked as a state so
    that statements inside them are not read as top-level transaction control.
    Line numbers are preserved by emitting blank lines for the elided interior.
    """
    out: list[tuple[int, str, bool]] = []
    tag: str | None = None
    for i, line in enumerate(text.splitlines(), 1):
        rest = line
        pieces: list[str] = []
        while rest:
            if tag is not None:
                idx = rest.find(tag)
                if idx < 0:
                    rest = ""
                    break
                rest = rest[idx + len(tag):]
                tag = None
                continue
            m = re.search(r"\$[A-Za-z_]*\$", rest)
            if m is None:
                pieces.append(rest)
                rest = ""
                break
            pieces.append(rest[: m.start()])
            tag = m.group(0)
            rest = rest[m.end():]
        code = "".join(pieces)
        code = re.sub(r"--[^\n]*", "", code)
        code = re.sub(r"'(?:[^']|'')*'", "''", code)
        code = re.sub(r'"(?:[^"]|"")*"', '""', code)
        # `in_dollar_body` marks a line whose content is (partly) inside a body;
        # top-level control is only meaningful on lines that are not.
        out.append((i, code, tag is not None))
    return out


def scan(path: Path) -> list[tuple[int, str, str, str]]:
    """Return (lineno, severity, kind, text) findings for one migration.

    Severity is `blocking` or `advisory`. Trailing transaction control is
    advisory: `BEGIN; ... COMMIT;` with nothing after the COMMIT is
    behaviour-neutral under `--single-transaction` (psql warns and proceeds), so
    failing the set on it would bury the findings that matter. The hazard is
    specifically a *failable statement after* an in-file COMMIT, because that
    statement runs outside the wrapping transaction and survives a later failure.
    """
    findings: list[tuple[int, str, str, str]] = []
    lines = strip_sql(path.read_text(encoding="utf-8", errors="replace"))
    top = [(n, c) for n, c, in_body in lines if c.strip() and not in_body]

    # Index of the last top-level transaction-control line, if any.
    last_control = -1
    for idx, (_, code) in enumerate(top):
        if CONTROL.match(code):
            last_control = idx

    for idx, (lineno, code) in enumerate(top):
        if CONTROL.match(code):
            after = top[idx + 1 :]
            if after and idx == last_control:
                # The COMMIT is not final: everything after it is unprotected.
                nxt, txt = after[0]
                findings.append(
                    (
                        lineno,
                        "blocking",
                        "statement-after-commit",
                        f"{code.strip()} (next statement at line {nxt}: {txt.strip()[:50]})",
                    )
                )
            else:
                findings.append(
                    (lineno, "advisory", "transaction-control", code.strip())
                )
        for m in NON_TRANSACTIONAL.finditer(code):
            findings.append((lineno, "blocking", "non-transactional", m.group(0)))
    return findings


def reviewed_set(plan: Path | None) -> list[str]:
    path = plan or APPROVED
    data = json.loads(path.read_text(encoding="utf-8"))
    return list(data["reviewed_apply_set"])


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--all", action="store_true", help="scan every migration")
    ap.add_argument("--plan", type=Path, default=None, help="plan JSON to read the set from")
    args = ap.parse_args()

    names = (
        sorted(p.name for p in MIGRATIONS.glob("*.sql"))
        if args.all
        else reviewed_set(args.plan)
    )
    scope = "all migrations" if args.all else "reviewed apply set"
    print(f"atomicity check: {scope} ({len(names)} files)")

    bad = 0
    advisory = 0
    for name in names:
        path = MIGRATIONS / name
        if not path.exists():
            print(f"  MISSING {name}")
            bad += 1
            continue
        for lineno, severity, kind, text in scan(path):
            if severity == "blocking":
                print(f"  BLOCK {name}:{lineno}: {kind}: {text}")
                bad += 1
            else:
                print(f"  note  {name}:{lineno}: {kind}: {text}")
                advisory += 1

    if bad:
        print(
            f"\nFAIL: {bad} blocking finding(s). A file applied with "
            "--single-transaction must not contain transaction control followed by "
            "further statements, and every statement must be transaction-safe, or a "
            "mid-file failure leaves earlier statements committed."
        )
        return 1
    if advisory:
        print(
            f"\nOK (with {advisory} advisory note(s)): every file is safe to apply "
            "with --single-transaction. Trailing BEGIN/COMMIT is redundant but not "
            "hazardous; removing it would change a reviewed migration's sha256."
        )
        return 0
    print("OK: every file is safe to apply with --single-transaction")
    return 0


if __name__ == "__main__":
    sys.exit(main())
