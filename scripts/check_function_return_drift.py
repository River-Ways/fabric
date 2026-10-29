#!/usr/bin/env python3
"""Detect function RETURN-TYPE drift across the migration chain.

Why this exists
---------------
The production contract manifest records a function's NAME and its IDENTITY
ARGUMENTS, but not its return type. That blind spot hid a real, chain-breaking
divergence: `can_access_module(uuid,text)` was `jsonb` on live and `TABLE(...)`
in the committed chain. Same name, same identity arguments, different return
type -- so every existing gate passed while `CREATE OR REPLACE` could not
possibly apply.

PostgreSQL semantics this encodes (all verified on postgres:15):
  * `CREATE OR REPLACE FUNCTION` CANNOT change a return type. It raises
    `cannot change return type of existing function` and needs an explicit
    `DROP FUNCTION <name>(<identity args>)` first.
  * Because the identity signature ignores the return type, two definitions
    that differ only by return type are the SAME function to the catalog. A
    later file cannot supersede an earlier one by re-declaring it.

Therefore: a function whose committed definitions disagree on return type is
unappliable in one direction, and the disagreement is always a defect worth
surfacing -- either the chain is wrong or live has drifted out-of-band.

Scope: static analysis of the committed migrations only. No database access.
This makes it runnable in CI without credentials, and it is deliberately
conservative -- an unparsed return type is reported as UNKNOWN rather than
guessed, because a false positive here would block unrelated work.
"""

from __future__ import annotations

import importlib.util
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

# Reuse the chain's own function-head parser so this check cannot drift from
# the manifest generator's notion of what a function definition is.
_spec = importlib.util.spec_from_file_location(
    "gcm", str(ROOT / "scripts" / "generate_contract_manifest.py")
)
gcm = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(gcm)

RE_RETURNS = re.compile(r"\breturns\b", re.IGNORECASE)
RE_TABLE_RETURN = re.compile(
    r"\breturns\s+table\s*\(", re.IGNORECASE
)
RE_LANGUAGE_TAIL = re.compile(
    r"\bas\s+\$|language\s+", re.IGNORECASE
)


# Function attributes that are NOT part of the return type. Leaving them in
# produced pure-noise diffs (`uuid security definer set search_path = public`
# vs the same without spaces), which is exactly how a gate becomes ignored.
RE_ATTR_TAIL = re.compile(
    r"\b(security\s+definer|security\s+invoker|set\s+search_path|stable|volatile|immutable|strict|parallel\s+\w+|cost\s+\d+|rows\s+\d+|language\s+\w+)\b",
    re.IGNORECASE,
)


def normalize_return_type(raw: str) -> str:
    """Reduce a RETURNS clause to a comparable canonical form."""
    t = " ".join(raw.split()).strip().lower().rstrip(";")
    # Drop a trailing `AS $$` / `LANGUAGE ...` that leaked in from the body.
    t = RE_LANGUAGE_TAIL.split(t)[0].strip()
    # Drop function attributes and a `set search_path = x` tail.
    t = RE_ATTR_TAIL.split(t)[0].strip()
    t = re.sub(r"\bset\s+search_path\s*=.*$", "", t).strip()
    # Canonicalise type spellings through the SAME alias table the manifest
    # generator uses, so `decimal` and `numeric` (and int/integer/int4, etc.)
    # are not reported as drift when the database treats them as one type.
    t = gcm.normalize_args_text(t)
    # Strip an explicit `public.` schema qualifier: `setof public.quotes` and
    # `setof quotes` are the same type, and reporting them as drift is a false
    # positive that would erode trust in this gate.
    t = re.sub(r"\bpublic\.", "", t)
    if t.startswith("table"):
        # Normalise `table(a int, b text)` -> a sorted column:type list so that
        # whitespace and column ORDER do not register as drift (column order is
        # not part of a function's identity).
        inner = t[t.find("(") + 1 : t.rfind(")")] if "(" in t else ""
        cols = []
        depth = 0
        cur = ""
        for ch in inner:
            if ch == "(":
                depth += 1
            elif ch == ")":
                depth -= 1
            if ch == "," and depth == 0:
                cols.append(cur.strip())
                cur = ""
            else:
                cur += ch
        if cur.strip():
            cols.append(cur.strip())
        norm = []
        for c in cols:
            # A column is `name type`; the type may itself contain spaces
            # (`timestamp with time zone` -> already aliased to timestamptz
            # by normalize_args_text above, so a single split is enough).
            parts = c.split(" ", 1)
            if len(parts) == 2:
                norm.append(parts[1].strip())
            else:
                norm.append(c.strip())
        return "table(" + ", ".join(sorted(norm)) + ")"
    return t


def iter_function_returns(text: str):
    """Yield (name, identity_signature, return_type, position) per definition.

    `position` is the regex match offset, used to order statements within a
    file. An earlier version recovered it with `text.find("function " + name)`,
    which silently matched the FIRST mention of the name -- often the preceding
    `DROP FUNCTION` -- so a legitimate drop-then-redefine pair was ordered
    CREATE-before-DROP and reported as a false conflict. The match offset from
    the same regex that produced the definition is the only reliable source.
    """
    for m in gcm.RE_FUNCTION_HEAD.finditer(text):
        name = m.group(1)
        args_raw = gcm.extract_balanced_args(text, m.end())
        # Use the TYPE-ONLY identity key so a DROP and a CREATE written with
        # different parameter names still match (PostgreSQL identity ignores
        # parameter names). See identity_key().
        sig = identity_key(args_raw)
        # The RETURNS clause follows the closing paren of the argument list.
        after = text[m.end() + len(args_raw) + 1 : m.end() + len(args_raw) + 400]
        rm = RE_RETURNS.search(after)
        if not rm:
            yield name, sig, "UNKNOWN", m.start()
            continue
        tail = after[rm.end() :]
        # A TABLE(...) return contains a nested paren list; take the balanced
        # group so the column list is not truncated at the first comma.
        if RE_TABLE_RETURN.match("returns" + tail[:40]) or tail.lstrip().lower().startswith("table"):
            stripped = tail.lstrip()
            open_at = stripped.find("(")
            if open_at == -1:
                yield name, sig, "UNKNOWN", m.start()
                continue
            depth = 0
            end = -1
            for i, ch in enumerate(stripped[open_at:], start=open_at):
                if ch == "(":
                    depth += 1
                elif ch == ")":
                    depth -= 1
                    if depth == 0:
                        end = i
                        break
            if end == -1:
                yield name, sig, "UNKNOWN", m.start()
                continue
            yield name, sig, normalize_return_type("table" + stripped[open_at : end + 1]), m.start()
            continue
        # Scalar / SETOF / record return: take up to the body or LANGUAGE keyword.
        head = RE_LANGUAGE_TAIL.split(tail)[0]
        head = head.split(";")[0]
        yield name, sig, normalize_return_type(head), m.start()


# Multi-word type spellings. These contain no parameter name, so the leading
# token must NOT be stripped from them. Getting this wrong silently ate
# `timestamp` from `timestamp with time zone`, the DROP and CREATE keys stopped
# matching, and the check reported four false conflicts.
MULTIWORD_TYPES = {
    "timestamp with time zone",
    "timestamp without time zone",
    "time with time zone",
    "time without time zone",
    "character varying",
    "bit varying",
    "double precision",
}


def identity_key(args_raw: str) -> str:
    """Reduce an argument list to a TYPE-ONLY key -- the real function identity.

    PostgreSQL's `pg_get_function_identity_arguments()` contains types only, so
    a DROP written as `get_quote_by_token(text)` and a CREATE written as
    `get_quote_by_token(p_token text)` are THE SAME function. Comparing the
    name-bearing forms (what `normalize_signature` returns) fails to match them,
    so the DROP appears not to clear the old definition and a false conflict is
    reported. Stripping parameter names is therefore required for correctness,
    not cosmetic.

    Modes (`in`/`out`/`inout`/`variadic`) and DEFAULT clauses are also not part
    of identity, so they are removed too.
    """
    raw = args_raw or ""
    parts = []
    depth = 0
    cur = ""
    for ch in raw:
        if ch == "(":
            depth += 1
        elif ch == ")":
            depth -= 1
        if ch == "," and depth == 0:
            parts.append(cur)
            cur = ""
        else:
            cur += ch
    if cur.strip():
        parts.append(cur)

    types = []
    for p in parts:
        p = p.strip()
        if not p:
            continue
        p = re.sub(r"\b(default\s+.+)$", "", p, flags=re.IGNORECASE).strip()
        p = re.sub(r"^(in|out|inout|variadic)\s+", "", p, flags=re.IGNORECASE).strip()

        array_suffix = ""
        if p.endswith("[]"):
            p, array_suffix = p[:-2].strip(), "[]"

        flat = re.sub(r"\s+", " ", p).lower()
        if flat in MULTIWORD_TYPES:
            # A bare multi-word type: there is no parameter name to remove.
            toks = p.split()
        else:
            toks = p.split()
            # Drop the leading parameter NAME, but only when a type follows it.
            # A single token is a bare type (`text`); two or more means
            # `name type`, so the type is everything after the first token.
            if len(toks) >= 2:
                toks = toks[1:]
        types.append(gcm.normalize_args_text(" ".join(toks)) + array_suffix)
    return ", ".join(types)


def collect(migration_dir: Path):
    """Simulate applying the chain in order; return genuine return-type conflicts.

    Order matters, and ignoring it produced four FALSE POSITIVES on the first
    run: `get_events_in_range`, `get_my_channels`,
    `get_organization_operating_structure` and `get_quote_by_token` all
    legitimately DROP the old signature before redefining it. A gate that
    reports correct code as broken is a gate people learn to ignore, so this
    simulates the chain the way PostgreSQL would apply it:

      * statements are processed in (file, position) order;
      * `DROP FUNCTION name(sig)` clears that overload's recorded return type;
      * a bare `DROP FUNCTION name` clears every overload of that name;
      * a `CREATE` whose identity signature already carries a DIFFERENT return
        type is a real conflict -- because CREATE OR REPLACE cannot change a
        return type, and no DROP intervened to make it legal.
    """
    events = []  # (filename, position, kind, name, sig, return_type)
    for path in sorted(migration_dir.glob("*.sql")):
        try:
            text = path.read_text(encoding="utf-8", errors="replace")
        except OSError:
            continue
        text = gcm.strip_sql_comments(text)

        for m in gcm.RE_DROP_HEAD.finditer(text):
            kind, name = m.group(1).lower(), m.group(2)
            if kind != "function":
                continue
            sig = None
            rest = text[m.end() :]
            if rest.lstrip().startswith("("):
                # `extract_balanced_args(text, start)` expects `start` to be the
                # index IMMEDIATELY AFTER the opening paren. Passing the index OF
                # the paren (an off-by-one) made it swallow the rest of the file
                # up to the next `)`, so the DROP's identity key never matched the
                # CREATE's and four false conflicts were reported.
                raw = gcm.extract_balanced_args(rest, rest.index("(") + 1)
                sig = identity_key(raw)
            events.append((path.name, m.start(), "drop", name, sig, None))

        for name, sig, ret, pos in iter_function_returns(text):
            # `pos` is the match offset from the SAME regex that produced the
            # definition -- reliable ordering. Never re-derive it by searching
            # for the name, which can match the preceding DROP.
            events.append((path.name, pos, "create", name, sig, ret))

    events.sort(key=lambda e: (e[0], e[1]))

    live: dict[str, dict[str, tuple[str, str]]] = {}  # name -> sig -> (ret, file)
    conflicts: dict[tuple[str, str], dict[str, list[str]]] = {}

    for fname, _pos, kind, name, sig, ret in events:
        if kind == "drop":
            if sig is None:
                live.pop(name, None)
            elif name in live:
                live[name].pop(sig, None)
                if not live[name]:
                    live.pop(name, None)
            continue
        prior = live.setdefault(name, {}).get(sig)
        if prior is None:
            live[name][sig] = (ret, fname)
        elif prior[0] != ret and "UNKNOWN" not in (prior[0], ret):
            key = (name, sig)
            bucket = conflicts.setdefault(key, {})
            bucket.setdefault(prior[0], []).append(prior[1])
            bucket.setdefault(ret, []).append(fname)
    return conflicts


def main() -> int:
    conflicts = collect(ROOT / "supabase" / "migrations")

    print("return-type drift check (committed migrations, DROP-aware simulation)")
    if not conflicts:
        print("  OK: no function is redefined with an incompatible return type")
        print("      without an intervening DROP FUNCTION.")
        return 0

    print(f"  FAIL: {len(conflicts)} function(s) redefined with an incompatible return type.")
    print()
    print("  A differing return type is NOT replaceable by CREATE OR REPLACE, and no")
    print("  DROP FUNCTION intervened to make it legal. The later definition cannot")
    print("  supersede the earlier one -- applying this chain raises")
    print("  `cannot change return type of existing function`.")
    print("  See docs/operations/INCIDENT_CAN_ACCESS_MODULE_CONTRACT_2026-10-29.md")
    print()
    for (name, sig), rets in sorted(conflicts.items()):
        print(f"  * {name}({sig})")
        for ret, files in sorted(rets.items()):
            print(f"      {ret}")
            for f in sorted(set(files)):
                print(f"        - {f}")
    return 1


if __name__ == "__main__":
    sys.exit(main())
