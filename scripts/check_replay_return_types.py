#!/usr/bin/env python3
"""Replay-safety gate: detect return-type replacement aborts in the chain.

`CREATE OR REPLACE FUNCTION` cannot change a function's RETURN type. PostgreSQL
rejects it with 42804 ("cannot change return type of existing function"). The
failure is invisible on a FIRST application, because the earlier definition is
not yet present — it only appears when the chain is replayed. That makes it
exactly the class a replay gate must catch, and it is what aborted three
migrations in AVZ-26 (get_quote_by_token, get_events_in_range, respond_to_quote).

This is a static check: it walks the migrations in filename order, tracks the
declared return type of every (name, identity-arguments) pair, and reports any
redefinition that changes it without a preceding signature-qualified
`DROP FUNCTION`. A drop-then-create is the correct, supported pattern and is
therefore not a finding.

Exit codes:
  0  no unrepaired return-type conflict
  1  at least one conflict (replay would abort)
  2  usage / internal error

Deliberately static rather than database-driven so it runs in CI without a
database, and so it reports the file pair that must be fixed.
"""

from __future__ import annotations

import argparse
import re
import sys
from pathlib import Path

# Type aliases normalised so that cosmetic differences are not reported as
# conflicts (decimal/numeric, timestamptz/timestamp with time zone, ...).
ALIASES = {
    "decimal": "numeric",
    "int": "int4",
    "integer": "int4",
    "bigint": "int8",
    "smallint": "int2",
    "boolean": "bool",
    "character varying": "varchar",
    "timestamp with time zone": "timestamptz",
    "timestamp without time zone": "timestamp",
    "double precision": "float8",
    "real": "float4",
}

RE_FUNCTION = re.compile(
    r"create\s+(?:or\s+replace\s+)?function\s+(?:public\.)?([a-z0-9_]+)\s*\((.*?)\)\s*"
    r"returns\s+(.*?)\s*(?=language\b|as\b|security\b|set\b|immutable\b|stable\b|volatile\b|;|\Z)",
    re.I | re.S,
)
RE_DROP = re.compile(
    r"drop\s+function\s+(?:if\s+exists\s+)?(?:public\.)?([a-z0-9_]+)\s*\(([^)]*)\)",
    re.I,
)
RE_COMMENT = re.compile(r"--[^\n]*")


def strip_comments(text: str) -> str:
    return RE_COMMENT.sub("", text)


def normalize_args(raw: str) -> str:
    """Reduce an argument list to its TYPE list, order-preserving.

    PostgreSQL resolves function identity by argument TYPES alone — parameter
    names are not part of the identity. `DROP FUNCTION f(uuid)` therefore
    matches `f(p_organization_id uuid)`, and this check must agree or it
    reports a false conflict. Defaults and IN/OUT modes are also dropped.
    """
    raw = re.sub(r"\s+", " ", raw).strip()
    if not raw:
        return ""
    types = []
    for chunk in raw.split(","):
        tokens = chunk.split()
        if not tokens:
            continue
        tokens = [t for t in tokens if t.upper() not in ("IN", "OUT", "INOUT", "VARIADIC")]
        if not tokens:
            continue
        if len(tokens) == 1:
            typ = tokens[0].lower()
        else:
            # A leading token that is a bare identifier followed by a type is a
            # parameter name; anything else (e.g. "timestamp with time zone")
            # is the type itself.
            if re.fullmatch(r"[a-z_][a-z0-9_]*", tokens[0]) and tokens[1].lower() in {
                "uuid", "text", "jsonb", "json", "date", "timestamptz", "timestamp",
                "numeric", "decimal", "int", "integer", "bigint", "boolean", "bool",
                "interval", "bytea", "inet", "real", "float8", "float4", "varchar",
                "char", "smallint", "int2", "int4", "int8", "money", "time",
            }:
                typ = " ".join(tokens[1:]).lower()
            else:
                typ = " ".join(tokens).lower()
        typ = re.sub(r"\s*default\s+.*$", "", typ).strip()
        types.append(ALIASES.get(typ, typ))
    return ",".join(types)


def normalize_return(raw: str) -> str:
    raw = re.sub(r"\s+", " ", raw).strip().lower().rstrip(";")
    raw = raw.replace("public.", "")
    table = re.match(r"^table\s*\((.*)\)$", raw, re.S)
    if table:
        cols = []
        for col in table.group(1).split(","):
            tokens = col.split()
            if not tokens:
                continue
            name = tokens[0]
            typ = ALIASES.get(" ".join(tokens[1:]), " ".join(tokens[1:]))
            cols.append(f"{name} {typ}")
        return "table(" + ",".join(cols) + ")"
    if raw.startswith("setof "):
        inner = raw[6:].strip()
        return "setof " + ALIASES.get(inner, inner)
    return ALIASES.get(raw, raw)


def _definitions(migrations_dir: Path):
    """Yield (filename, [(key, return_type)]) per file, in filename order."""
    for path in sorted(migrations_dir.glob("*.sql")):
        text = strip_comments(path.read_text(errors="replace"))
        dropped = {
            (m.group(1).lower(), normalize_args(m.group(2)))
            for m in RE_DROP.finditer(text)
        }
        defs = []
        for match in RE_FUNCTION.finditer(text):
            defs.append(
                (
                    (match.group(1).lower(), normalize_args(match.group(2))),
                    normalize_return(match.group(3)),
                    (match.group(1).lower(), normalize_args(match.group(2))) in dropped,
                )
            )
        yield path.name, defs


def scan(migrations_dir: Path) -> list[dict]:
    """Return one record per unrepaired return-type conflict on REPLAY.

    The check must model a REPLAY, not a single pass. A replay starts with the
    database in the state the previous pass left it: every function already
    defined at its FINAL return type. Walking the files again, a definition
    whose return type differs from the type currently live — with no
    signature-qualified DROP before it — aborts with 42804.

    A single-pass model misses the backward case entirely: a LATER file may
    define the canonical shape and an EARLIER file then re-declare the stale
    one. That ordering is harmless on a fresh database and fatal on replay,
    which is precisely why the defect survived until now.
    """
    files = list(_definitions(migrations_dir))

    # State the previous pass leaves behind: the last definition per key.
    final: dict[tuple[str, str], str] = {}
    for _, defs in files:
        for key, ret, _dropped in defs:
            final[key] = ret

    # Replay the chain against that state.
    live: dict[tuple[str, str], str] = dict(final)
    conflicts: list[dict] = []
    first_seen: dict[tuple[str, str], str] = {}

    for filename, defs in files:
        for key, ret, dropped in defs:
            if dropped:
                # Signature-qualified DROP: the supported way to change a
                # return type. Clears the live entry before the redefinition.
                live.pop(key, None)
            else:
                current = live.get(key)
                if current is not None and current != ret:
                    conflicts.append(
                        {
                            "function": key[0],
                            "args": key[1],
                            "first_file": first_seen.get(key, "(earlier pass)"),
                            "first_return": current,
                            "second_file": filename,
                            "second_return": ret,
                        }
                    )
            live[key] = ret
            first_seen.setdefault(key, filename)

    return conflicts


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--migrations",
        default="supabase/migrations",
        help="migrations directory (default: supabase/migrations)",
    )
    parser.add_argument(
        "--json", help="write the findings as JSON to this path"
    )
    parser.add_argument(
        "--baseline",
        help="JSON file of KNOWN conflicts that do not fail the gate. Blocks "
        "GROWTH while pre-existing debt burns down; never a blanket exemption.",
    )
    args = parser.parse_args()

    root = Path(args.migrations)
    if not root.is_dir():
        print(f"ERROR: migrations directory not found: {root}", file=sys.stderr)
        return 2

    conflicts = scan(root)

    if args.baseline and Path(args.baseline).is_file():
        import json as _json

        known = {
            (k["function"], k["args"])
            for k in _json.loads(Path(args.baseline).read_text())
        }
        known_hits = [c for c in conflicts if (c["function"], c["args"]) in known]
        conflicts = [c for c in conflicts if (c["function"], c["args"]) not in known]
        for c in known_hits:
            print(
                f"known (baselined, not blocking): {c['function']}({c['args']}) "
                f"— {c['first_file']} -> {c['second_file']}"
            )

    if args.json:
        import json

        Path(args.json).write_text(json.dumps(conflicts, indent=2) + "\n")

    if not conflicts:
        print("replay return types: OK (no unrepaired return-type replacement)")
        return 0

    print("REPLAY-SAFETY FAILURE: return-type replacement without DROP")
    print()
    for c in conflicts:
        print(f"  {c['function']}({c['args']})")
        print(f"    first  {c['first_file']}: returns {c['first_return']}")
        print(f"    redef  {c['second_file']}: returns {c['second_return']}")
        print(
            "    FIX: add `DROP FUNCTION IF EXISTS <schema>."
            f"{c['function']}(<identity args>)` before the redefinition."
        )
        print()
    print(
        f"{len(conflicts)} conflict(s). CREATE OR REPLACE cannot change a return "
        "type; a replay of the chain will abort with 42804."
    )
    return 1


if __name__ == "__main__":
    raise SystemExit(main())
