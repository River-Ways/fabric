#!/usr/bin/env python3
"""generate_frontend_contract_repair.py — derive the frontend column repair
from the migration chain's own declarations.

Why this exists
---------------
`supabase/contract/frontend_column_gaps.json` (measured against production,
2026-10-23/24 by `scripts/audit_frontend_contract.py`) records (table, column)
references the frontend uses that production does not have. 90 of the 93 are
DECLARED somewhere in the migration chain and were never applied, because the
declaring migration uses `CREATE TABLE IF NOT EXISTS` and the table already
existed with a narrower shape. The 3 that are declared nowhere are an owner
decision (see UNDECLARED_POLICY below) and are NOT repaired here.

The repair must not be hand-written: a hand-written list drifts from the chain
the same way the hand-maintained SECURITY_REPAIR_MIGRATIONS list did (see
CL-58). This script reads the declarations out of the chain itself, so the
emitted DDL cannot disagree with what the chain says the column is.

Fail-closed contract
--------------------
* a gap whose column cannot be found in the chain  -> exit 1 (never silently
  skipped; the repair would then be incomplete while looking complete)
* a gap whose type cannot be parsed                 -> exit 1
* `--check` re-derives and compares byte-for-byte with the committed file, so
  a stale or hand-edited migration fails CI

Additive-only rules (safe on a populated production table):
* `ADD COLUMN IF NOT EXISTS` — idempotent, never rewrites a column
* type + DEFAULT are taken verbatim from the declaring migration
* NOT NULL is NOT emitted: the declaring table may pre-exist with rows
  (nullable-by-add is the only always-safe form). The residual nullability
  divergence is recorded in the emitted header and in the report.
* FOREIGN KEY / CHECK constraints are NOT emitted: they need a validating
  pass over existing rows, which requires an authorized rehearsal.

Usage:
    python3 scripts/generate_frontend_contract_repair.py            # write
    python3 scripts/generate_frontend_contract_repair.py --check    # verify
    python3 scripts/generate_frontend_contract_repair.py --report   # findings
"""
from __future__ import annotations

import argparse
import json
import os
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MIGRATIONS = ROOT / "supabase" / "migrations"
# Env overrides exist so the guard suite can run this against fixtures — the
# same hermetic pattern validate_convergence_plan.py uses (PLAN_FILE/...).
GAPS = Path(os.environ.get("FRONTEND_GAPS", str(ROOT / "supabase" / "contract" / "frontend_column_gaps.json")))
OUT = Path(os.environ.get("FRONTEND_REPAIR_OUT", str(ROOT / "supabase" / "migrations" / "20261025000000_frontend_contract_column_repair.sql")))
REPORT = Path(os.environ.get("FRONTEND_REPAIR_REPORT", str(ROOT / "supabase" / "contract" / "frontend_repair_report.json")))

# The 3 references the chain never declares. Deciding whether the column or the
# frontend is wrong is an owner decision (see
# docs/operations/evidence/frontend_contract_gaps_2026-10-24.md), so they are
# excluded from the mechanical repair BY NAME — an allowlist, not a filter, so
# a newly-appearing undeclared gap still fails the run.
UNDECLARED_POLICY = {
    "approval_requests.entity_type",   # no migration declares it
    "approval_requests.rule_id",       # no migration declares it
    "staff_contracts.business_id",     # tenancy is via staff_id; likely a frontend bug
}

CONSTRAINT_WORDS = {
    "not", "null", "default", "primary", "unique", "check", "references",
    "collate", "generated", "constraint", "deferrable", "initially",
    "like", "inherits", "exclude", "partition",
}
MULTIWORD_TYPES = {
    "character varying", "double precision", "timestamp with time zone",
    "timestamp without time zone", "time with time zone",
    "time without time zone", "bit varying",
}

CREATE_TABLE = re.compile(
    r"create\s+table\s+(?:if\s+not\s+exists\s+)?(?:public\.)?([a-z_][\w]*)\s*\(",
    re.IGNORECASE,
)
ADD_COLUMN = re.compile(
    r"alter\s+table\s+(?:only\s+)?(?:public\.)?([a-z_][\w]*)\s+add\s+column\s+"
    r"(?:if\s+not\s+exists\s+)?(\"[^\"]+\"|[a-z_][\w]*)\s+(.+?);",
    re.IGNORECASE | re.DOTALL,
)
IDENT = r'(?:"([^"]+)"|([a-z_][\w]*))'


def strip_comments(sql: str) -> str:
    """Remove `--` line comments, keeping dollar-quoted bodies intact."""
    out, i, n = [], 0, len(sql)
    dollar = re.compile(r"\$[A-Za-z_]*\$")
    while i < n:
        if sql[i] == "-" and sql[i:i + 2] == "--":
            j = sql.find("\n", i)
            i = n if j < 0 else j
            continue
        m = dollar.match(sql, i)
        if m:
            tag = m.group(0)
            end = sql.find(tag, m.end())
            i = n if end < 0 else end + len(tag)
            out.append(" ")
            continue
        out.append(sql[i])
        i += 1
    return "".join(out)


def split_top_level(body: str) -> list[str]:
    """Split a CREATE TABLE body on commas at paren depth 0."""
    parts, depth, cur = [], 0, []
    for ch in body:
        if ch == "(":
            depth += 1
        elif ch == ")":
            depth -= 1
        if ch == "," and depth == 0:
            parts.append("".join(cur))
            cur = []
        else:
            cur.append(ch)
    if cur:
        parts.append("".join(cur))
    return parts


def parse_column_decl(decl: str) -> tuple[str, str, str] | None:
    """-> (name, type, default) or None when the entry is a table constraint."""
    decl = " ".join(decl.split())
    m = re.match(rf"^\s*{IDENT}\s+(.*)$", decl, re.IGNORECASE | re.DOTALL)
    if not m:
        return None
    name = m.group(1) or m.group(2)
    rest = m.group(3).strip()

    # table constraints start with a keyword, not a type
    first = rest.split(" ", 1)[0].lower()
    if first in CONSTRAINT_WORDS and first not in ("null",):
        # e.g. `PRIMARY KEY (id)`, `CONSTRAINT fk ...`, `CHECK (...)`
        return None

    toks = rest.split()
    idx = 0
    two = " ".join(toks[0:2]).lower()
    if two in MULTIWORD_TYPES:
        idx = 2
    elif toks and toks[0].lower() in ("character", "bit", "double", "timestamp", "time"):
        # multiword type not in the known list: consume until a constraint word
        idx = 1
        while idx < len(toks) and toks[idx].lower() not in CONSTRAINT_WORDS:
            idx += 1
    else:
        idx = 1
    dtype = " ".join(toks[:idx])
    if not dtype:
        return None

    default = ""
    mdef = re.search(r"\bdefault\b", rest, re.IGNORECASE)
    if mdef:
        tail = rest[mdef.end():].strip()
        depth, buf, i = 0, [], 0
        while i < len(tail):
            ch = tail[i]
            if ch == "(":
                depth += 1
            elif ch == ")":
                if depth == 0:
                    break
                depth -= 1
            if depth == 0:
                nxt = re.match(r"\s+([a-zA-Z_]+)", tail[i:])
                if nxt and nxt.group(1).lower() in CONSTRAINT_WORDS - {"null"}:
                    break
                if depth == 0 and ch == " " and re.match(
                    r"\s+(not\s+null|primary|unique|check|references|collate|generated)\b",
                    tail[i:], re.IGNORECASE,
                ):
                    break
            buf.append(ch)
            i += 1
        default = "".join(buf).strip().rstrip(",").strip()
    return name, dtype, default


def parse_chain() -> dict[tuple[str, str], dict]:
    """First declaration wins (the chain is applied in filename order)."""
    found: dict[tuple[str, str], dict] = {}
    for path in sorted(MIGRATIONS.glob("*.sql")):
        if path.name == OUT.name:
            continue  # never source the repair from itself
        sql = strip_comments(path.read_text(errors="replace"))
        for m in CREATE_TABLE.finditer(sql):
            table = m.group(1)
            start = m.end()
            depth, i = 1, start
            while i < len(sql) and depth:
                if sql[i] == "(":
                    depth += 1
                elif sql[i] == ")":
                    depth -= 1
                i += 1
            for decl in split_top_level(sql[start:i - 1]):
                parsed = parse_column_decl(decl)
                if not parsed:
                    continue
                col, dtype, default = parsed
                found.setdefault((table, col), {
                    "type": dtype, "default": default, "source": path.name,
                })
        for am in ADD_COLUMN.finditer(sql):
            table = am.group(1)
            col = am.group(2).strip('"')
            parsed = parse_column_decl(f"{col} {am.group(3)}")
            if not parsed:
                continue
            _, dtype, default = parsed
            found.setdefault((table, col), {
                "type": dtype, "default": default, "source": path.name,
            })
    return found


def split_gap(key: str) -> tuple[str, str]:
    if "." not in key:
        raise SystemExit(f"gap key is not `table.column`: {key!r}")
    t, c = key.rsplit(".", 1)
    return t, c


def build() -> tuple[str, dict]:
    gaps = json.loads(GAPS.read_text())
    chain = parse_chain()
    rows, undeclared, unknown = [], [], []
    for key in sorted(gaps):
        table, col = split_gap(key)
        hit = chain.get((table, col))
        if hit is None:
            (undeclared if key in UNDECLARED_POLICY else unknown).append(key)
            continue
        rows.append((table, col, hit))

    if unknown:
        raise SystemExit(
            "REFUSED: these frontend references are declared nowhere in the chain "
            "and are not in UNDECLARED_POLICY — resolve them (owner decision) "
            "before generating a repair:\n  " + "\n  ".join(unknown)
        )

    header = f"""-- GENERATED by scripts/generate_frontend_contract_repair.py — do not hand-edit.
-- Regenerate with: python3 scripts/generate_frontend_contract_repair.py --check
--
-- Source of truth: supabase/contract/frontend_column_gaps.json, measured
-- read-only against production (docs/operations/evidence/frontend_contract_gaps_2026-10-24.md).
-- {len(rows)} of {len(gaps)} references are repaired here; the type and default of
-- every column are taken verbatim from the migration that declares it (listed
-- in the trailing comment of each statement), so this file cannot disagree
-- with the chain.
--
-- Deliberately additive and idempotent:
--   * ADD COLUMN IF NOT EXISTS only — never rewrites or drops a column;
--   * NOT NULL is omitted: the declaring table may already hold rows, and the
--     nullable-add form is the only always-safe one on a populated table;
--   * FOREIGN KEY / CHECK constraints are omitted: they require a validating
--     pass over existing rows, which needs an authorized rehearsal first.
-- The residual nullability and constraint divergence from a fresh install is
-- therefore EXPECTED and is recorded in
-- supabase/contract/frontend_repair_report.json.
--
-- Undeclared references excluded by owner decision (not repaired here):
""" + "".join(f"--   {k}\n" for k in sorted(UNDECLARED_POLICY)) + "\n"

    body = []
    for table, col, hit in sorted(rows):
        stmt = f"ALTER TABLE public.{table} ADD COLUMN IF NOT EXISTS {col} {hit['type']}"
        if hit["default"]:
            stmt += f" DEFAULT {hit['default']}"
        stmt += ";"
        body.append(f"{stmt}  -- declared by {hit['source']}")
    report = {
        "generated_by": "scripts/generate_frontend_contract_repair.py",
        "gaps_total": len(gaps),
        "repaired": len(rows),
        "undeclared_excluded": sorted(undeclared),
        "refused_unknown": [],
        "not_null_omitted": len(rows),
        "source_declarations": {f"{t}.{c}": h["source"] for t, c, h in sorted(rows)},
    }
    return header + "\n".join(body) + "\n", report


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--check", action="store_true", help="verify the committed file matches a fresh derivation")
    ap.add_argument("--report", action="store_true", help="print findings without writing the migration")
    args = ap.parse_args()

    sql, report = build()

    if args.report:
        print(json.dumps({k: v for k, v in report.items() if k != "source_declarations"}, indent=2))
        return 0

    if args.check:
        if not OUT.exists():
            print(f"MISSING: {OUT.relative_to(ROOT)} — run without --check", file=sys.stderr)
            return 1
        current = OUT.read_text()
        if current != sql:
            print(
                "STALE: the committed frontend contract repair does not match a fresh "
                "derivation from the chain. Regenerate it (no hand edits).",
                file=sys.stderr,
            )
            return 1
        print(f"frontend contract repair is reproducible: {report['repaired']} columns")
        return 0

    OUT.write_text(sql)
    REPORT.write_text(json.dumps(report, indent=2, sort_keys=True) + "\n")
    print(
        f"wrote {OUT.relative_to(ROOT)}: {report['repaired']}/{report['gaps_total']} "
        f"repaired, {len(report['undeclared_excluded'])} undeclared excluded"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())