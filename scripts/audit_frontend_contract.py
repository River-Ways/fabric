#!/usr/bin/env python3
"""Audit every column the frontend references against the production schema.

WHY THIS EXISTS
The convergence plan was validated against column_drift_report.json, which
records `_provenance: reconstructed from the committed convergence plan, NOT a
live probe` and probed 16 columns. The plan was therefore checked against its own
contents. verification_report.json compounds this: `missing: 0` alongside
`unknown: 556`.

This tool measures instead of reconstructing. It reads the production column
inventory and every column reference in src/ and reports the difference.

WHAT IT CHECKS
  select   .from(t).select('a, b, c')     top-level columns only
  filter   .from(t).eq('a', ...)          and the other PostgREST operators
  write    .from(t).insert/update/upsert({ a: ... })

Embedded relations (`staff:staff_id(name)`) and aliases (`summary:context`) are
resolved rather than counted as columns, because treating them as columns was the
source of a false positive in the earlier pass: People.tsx selects
functional_roles.description, not staff.description.

A reference is only attributed to a table when a `.from()` for that table appears
earlier in the same statement.

Usage:
  python3 scripts/audit_frontend_contract.py \
      --columns /path/to/prod_columns.txt \
      --src src \
      --json supabase/contract/frontend_column_gaps.json

prod_columns.txt format: one `table|column` pair per line.
Exit code is 1 when any reference is missing from production, so this can gate CI.
"""
import argparse, collections, json, os, re, sys

OPS = r"(?:eq|neq|gt|gte|lt|lte|like|ilike|is|in|contains|containedBy|overlaps|order|filter|textSearch|match)"


def load_columns(path):
    cols = collections.defaultdict(set)
    for line in open(path):
        parts = line.rstrip("\n").split("|")
        if len(parts) >= 2 and parts[0] and parts[1]:
            cols[parts[0]].add(parts[1])
    return cols


def top_level_columns(select):
    """Columns of a PostgREST select, ignoring embedded relations."""
    tokens, depth, cur = [], 0, ""
    for ch in select:
        if ch == "(":
            depth += 1; cur += ch
        elif ch == ")":
            depth -= 1; cur += ch
        elif ch == "," and depth == 0:
            tokens.append(cur); cur = ""
        else:
            cur += ch
    if cur.strip():
        tokens.append(cur)

    out = []
    for tok in tokens:
        tok = tok.strip()
        if not tok or tok == "*" or "(" in tok:
            continue
        if ":" in tok:
            # `alias:column` or `column:alias`
            left, right = (p.strip() for p in tok.split(":", 1))
            for cand in (right, left):
                if re.fullmatch(r"[a-z_][a-z_0-9]*", cand):
                    out.append(cand); break
            continue
        if re.fullmatch(r"[a-z_][a-z_0-9]*", tok):
            out.append(tok)
    return out


def brace_body(text, start):
    """Text between the brace at/after `start` and its match."""
    i = text.index("{", start) + 1
    depth, j = 1, i
    while j < len(text) and depth > 0:
        if text[j] == "{":
            depth += 1
        elif text[j] == "}":
            depth -= 1
        j += 1
    return text[i:j - 1]


def top_level_keys(body):
    """Keys of an object literal at nesting depth 0.

    A nested object is a JSON value, not a column: LeadCapture.tsx writes
    `metadata: { user_agent: ... }`, where `metadata` is the column and
    `user_agent` is a key inside it. Counting nested keys was a false positive.
    """
    keys, depth, buf = [], 0, ""
    for ch in body:
        if ch in "{[":
            depth += 1; buf += ch
        elif ch in "}]":
            depth -= 1; buf += ch
        elif ch == "," and depth == 0:
            m = re.match(r"\s*([a-z_][a-z_0-9]*)\s*:", buf)
            if m:
                keys.append(m.group(1))
            buf = ""
        else:
            buf += ch
    m = re.match(r"\s*([a-z_][a-z_0-9]*)\s*:", buf)
    if m:
        keys.append(m.group(1))
    return keys


def scan(src_dir, prod):
    findings = collections.defaultdict(set)
    checked = 0

    def table_at(froms, pos, window=900):
        earlier = [f for f in froms if f[0] <= pos]
        if not earlier:
            return None
        start, table = earlier[-1]
        return table if pos - start < window else None

    for root, _, files in os.walk(src_dir):
        for name in files:
            if not name.endswith((".ts", ".tsx")):
                continue
            if name.endswith((".test.ts", ".test.tsx")):
                continue
            path = os.path.join(root, name)
            rel = os.path.relpath(path)
            text = open(path, errors="ignore").read()
            froms = [(m.end(), m.group(1))
                     for m in re.finditer(r"\.from\(\s*['\"]([a-z_][a-z_0-9]*)['\"]\s*\)", text)]

            def record(table, column, kind):
                nonlocal checked
                if table not in prod:
                    return
                checked += 1
                if column not in prod[table]:
                    findings[(table, column, kind)].add(rel)

            for m in re.finditer(r"\.select\(\s*[`'\"]([^`'\"]+)[`'\"]", text):
                table = table_at(froms, m.start())
                if not table:
                    continue
                for column in top_level_columns(m.group(1)):
                    record(table, column, "select")

            for m in re.finditer(r"\." + OPS + r"\(\s*['\"]([a-z_][a-z_0-9]*)['\"]", text):
                table = table_at(froms, m.start())
                if table:
                    record(table, m.group(1), "filter")

            for m in re.finditer(r"\.(?:update|insert|upsert)\(\s*\{", text):
                table = table_at(froms, m.start())
                if not table:
                    continue
                for column in top_level_keys(brace_body(text, m.start())):
                    record(table, column, "write")

    return findings, checked


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--columns", required=True)
    ap.add_argument("--src", default="src")
    ap.add_argument("--json")
    args = ap.parse_args()

    prod = load_columns(args.columns)
    findings, checked = scan(args.src, prod)

    by_pair = collections.defaultdict(lambda: collections.defaultdict(set))
    for (table, column, kind), files in findings.items():
        by_pair[f"{table}.{column}"][kind] |= files

    print(f"checked {checked} column references against {len(prod)} production tables")
    print(f"{len(by_pair)} distinct (table, column) references are absent from production\n")
    for pair in sorted(by_pair):
        kinds = ",".join(sorted(by_pair[pair]))
        where = ", ".join(sorted({f for fs in by_pair[pair].values() for f in fs})[:3])
        print(f"  {pair:42} [{kinds}] {where}")

    if args.json:
        os.makedirs(os.path.dirname(args.json), exist_ok=True)
        json.dump({p: {k: sorted(v) for k, v in d.items()} for p, d in sorted(by_pair.items())},
                  open(args.json, "w"), indent=2, sort_keys=True)
        print(f"\nwrote {args.json}")

    return 1 if by_pair else 0


if __name__ == "__main__":
    sys.exit(main())
