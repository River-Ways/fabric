#!/usr/bin/env python3
"""Review confirmed missing-object scanner findings without blanket exemptions.

Consumes normalized JSON: {"project_ref": "...", "findings": [
  {"caller": "...", "reference": "public.table_name", "kind": "relation",
   "exists": false, "functiondef": "CREATE OR REPLACE ..."}
]}.
This is NOT a broad dependency scanner or migration/CI release approval.
No database connection or writes are performed here.
"""
from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

PROJECT = "kgsgqvatyleetyquffya"
REF = re.compile(r"^public\.[a-z_][a-z_0-9]*$", re.I)
TOKENS = re.compile(r"\bEND\s+IF\b\s*;|\bELSIF\b|\bELSE\b|\bIF\b|\bTHEN\b", re.I)
REL = re.compile(r"\b(?:INSERT\s+INTO|DELETE\s+FROM|FROM|JOIN|UPDATE)\s+(?:ONLY\s+)?(?P<ref>public\.[a-z_][a-z_0-9]*)\b", re.I)
FUNC = re.compile(r"\b(?P<ref>public\.[a-z_][a-z_0-9]*)\s*\(", re.I)


def masks(source: str) -> tuple[str, str]:
    """Strip comments; separately mask SQL strings to parse control flow."""
    readable, structure = list(source), list(source)
    i = 0
    while i < len(source):
        if source.startswith("--", i):
            j = source.find("\n", i)
            if j < 0:
                j = len(source)
            for n in range(i, j):
                readable[n] = structure[n] = " "
            i = j
        elif source.startswith("/*", i):
            j = source.find("*/", i + 2)
            j = len(source) if j < 0 else j + 2
            for n in range(i, j):
                readable[n] = structure[n] = " "
            i = j
        elif source[i] == "'":
            j = i + 1
            while j < len(source):
                if source[j] == "'":
                    if j + 1 < len(source) and source[j + 1] == "'":
                        j += 2
                        continue
                    j += 1
                    break
                j += 1
            for n in range(i, j):
                structure[n] = " "
            i = j
        else:
            i += 1
    return "".join(readable), "".join(structure)


def guard_spans(readable: str, structure: str, reference: str) -> list[tuple[int, int]]:
    """Recognize ONLY a positive exact to_regclass branch enclosing the SQL."""
    spans: list[tuple[int, int]] = []
    stack: list[dict] = []
    expression = re.compile(
        r"^\s*to_regclass\s*\(\s*'" + re.escape(reference)
        + r"'\s*\)\s+is\s+not\s+null\s*$", re.I | re.S
    )
    for match in TOKENS.finditer(structure):
        token = re.sub(r"\s+", " ", match.group(0)).upper()
        if token == "IF":
            stack.append({"start": match.end(), "then": None, "guard": False})
        elif token == "THEN" and stack and stack[-1]["then"] is None:
            item = stack[-1]
            item["guard"] = bool(expression.fullmatch(readable[item["start"]:match.start()]))
            item["then"] = match.end()
        elif token.startswith("END IF") and stack:
            item = stack.pop()
            if item["guard"] and item["then"] is not None:
                spans.append((item["then"], match.start()))
        elif token in ("ELSE", "ELSIF") and stack:
            item = stack[-1]
            if item["guard"] and item["then"] is not None:
                spans.append((item["then"], match.start()))
            item["guard"] = False
            if token == "ELSIF":
                item["then"] = None
    return spans


def classify(row: dict) -> tuple[str, str]:
    """Statuses: GUARDED_DEGRADED, BLOCK, REVIEW (REVIEW also blocks)."""
    if not isinstance(row, dict):
        return "BLOCK", "invalid finding"
    caller, name, kind, source = (row.get(x) for x in ("caller", "reference", "kind", "functiondef"))
    if not isinstance(caller, str) or not caller.strip():
        return "BLOCK", "missing caller signature"
    if not isinstance(name, str) or not REF.fullmatch(name):
        return "BLOCK", "reference must be exact public identifier"
    if row.get("exists") is not False:
        return "BLOCK", "missing object not confirmed"
    if kind not in ("relation", "function") or not isinstance(source, str) or not source.strip():
        return "BLOCK", "no supported function source or object kind"
    readable, structure = masks(source)
    pattern = REL if kind == "relation" else FUNC
    hits = [
        m.start("ref") for m in pattern.finditer(readable)
        if m.group("ref").lower() == name.lower()
    ]
    if not hits:
        return "REVIEW", "unrecognized query shape or dynamically built name"
    if kind == "function":
        return "BLOCK", f"missing function called at {len(hits)} site(s)"
    spans = guard_spans(readable, structure, name)
    outside = [p for p in hits if not any(start <= p < end for start, end in spans)]
    if outside:
        return "BLOCK", f"{len(outside)}/{len(hits)} references outside exact existence guard"
    return "GUARDED_DEGRADED", f"{len(hits)} guarded SQL reference(s); degraded output, not repaired"


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--input", type=Path, required=True)
    parser.add_argument("--project-ref", default=PROJECT)
    args = parser.parse_args()
    try:
        report = json.loads(args.input.read_text(encoding="utf-8"))
        if not isinstance(report, dict) or args.project_ref != PROJECT or report.get("project_ref") != PROJECT:
            raise ValueError("wrong project: refuse any non-Avenize dependency report")
        rows = report.get("findings")
        if not isinstance(rows, list) or not rows:
            raise ValueError("no confirmed missing-object findings: empty report cannot PASS")
        blocked = False
        for row in rows:
            status, explanation = classify(row)
            caller = row.get("caller", "?") if isinstance(row, dict) else "?"
            name = row.get("reference", "?") if isinstance(row, dict) else "?"
            print(f"{status}: {caller} -> {name}: {explanation}")
            blocked |= status != "GUARDED_DEGRADED"
        if blocked:
            return 1
        print("ONLY guarded degradation found in submitted scope; NOT certification.")
        return 0
    except (OSError, ValueError, json.JSONDecodeError) as exc:
        print(f"BLOCK: cannot validate report: {exc}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
