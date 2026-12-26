#!/usr/bin/env python3
"""Build a source-derived map of frontend Supabase RPC call sites.

This is a discovery inventory, not proof that an RPC is correctly authorized.
It intentionally reports unresolved dynamic function names instead of guessing.
"""
from __future__ import annotations

import json
import re
import sys
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "src"
MANIFEST = ROOT / "supabase" / "constitution" / "rpc-manifest.json"
OUTPUT = ROOT / "supabase" / "security" / "ROUTE_RPC_INVENTORY.md"

RPC_CALL = re.compile(r"\.rpc\s*\(")
STRING_NAME = re.compile(r"""['"]([A-Za-z_][A-Za-z0-9_]*)['"]""")
VARIABLE_DECL = re.compile(r"\b(?:const|let|var)\s+([A-Za-z_$][\w$]*)\s*=\s*([^;\n]+)")


def first_argument(source: str, start: int) -> str:
    """Read one call's first argument, respecting nested delimiters and strings."""
    depth = 0
    quote = None
    escaped = False
    i = start
    while i < len(source):
        ch = source[i]
        if quote:
            if escaped:
                escaped = False
            elif ch == "\\":
                escaped = True
            elif ch == quote:
                quote = None
        else:
            if ch in ("'", '"'):
                quote = ch
            elif ch in "([{":
                depth += 1
            elif ch in ")]}":
                if ch == ")" and depth == 0:
                    return source[start:i].strip()
                depth = max(0, depth - 1)
            elif ch == "," and depth == 0:
                return source[start:i].strip()
        i += 1
    return source[start:].strip()


def candidate_names(expression: str) -> list[str]:
    """Accept direct string names or the value branches of a ternary.

    Do not mistake comparison literals (for example 'clock_in' in
    kind === 'clock_in' ? 'clock_in_staff' : 'clock_out_staff) for RPC names.
    Other computed expressions remain unresolved.
    """
    expression = expression.strip()
    if re.fullmatch(r"""['"][A-Za-z_][A-Za-z0-9_]*['"]""", expression):
        return STRING_NAME.findall(expression)
    question = expression.find("?")
    if question >= 0 and ":" in expression[question + 1:]:
        return list(dict.fromkeys(STRING_NAME.findall(expression[question + 1:])))
    return []


def names_from_object_array(source: str, argument: str) -> list[str]:
    match = re.fullmatch(r"([A-Za-z_$][\w$]*)\.rpc", argument.strip())
    if not match:
        return []
    variable = match.group(1)
    collection_name = variable
    # Resolve callback selectors such as calls.map(async c => rpc(c.rpc)).
    # Callback parameters are lexical bindings; an unrelated const c elsewhere
    # in the file must not shadow the array-to-callback relationship.
    callback = re.search(
        r"\b([A-Za-z_$][\w$]*)\s*\.\s*map\s*\(\s*(?:async\s+)?"
        + re.escape(variable) + r"\s*=>",
        source,
    )
    if callback:
        collection_name = callback.group(1)
    collection = re.search(
        r"\bconst\s+" + re.escape(collection_name) + r"(?:\s*:\s*[^=]+)?\s*=\s*\[(.*?)\]\s*(?:as\s+const)?",
        source,
        re.S,
    )
    if not collection:
        return []
    return list(dict.fromkeys(re.findall(
        r"""\brpc\s*:\s*['"]([A-Za-z_][A-Za-z0-9_]*)['"]""",
        collection.group(1),
    )))


def scan_file(path: Path):
    source = path.read_text(encoding="utf-8", errors="replace")
    rel = path.relative_to(ROOT).as_posix()
    # Ignore block comments so documentation examples such as .rpc() are not
    # misreported as executable call sites.
    source = re.sub(r"/\*.*?\*/", lambda m: "\n" * m.group(0).count("\n"), source, flags=re.S)
    variables = {
        name: candidate_names(value)
        for name, value in VARIABLE_DECL.findall(source)
    }
    for match in RPC_CALL.finditer(source):
        arg = first_argument(source, match.end())
        names = candidate_names(arg)
        kind = "literal" if re.fullmatch(r"""['"][A-Za-z_][A-Za-z0-9_]*['"]""", arg) else "expression"
        if not names and re.fullmatch(r"[A-Za-z_$][\w$]*", arg):
            names = list(dict.fromkeys(variables.get(arg, [])))
            if names:
                kind = "variable-derived"
        if not names and re.fullmatch(r"[A-Za-z_$][\w$]*\.rpc", arg):
            names = names_from_object_array(source, arg)
            if names:
                kind = "object-array-derived"
        # A generic exported wrapper with no in-repository callers is not a
        # route-level call site. If callers are added later, it is re-scanned.
        if arg == "rpcName" and "export async function callRpcSafely" in source and source.count("callRpcSafely") == 1:
            continue
        if names and kind == "expression":
            kind = "conditional-or-computed"
        line = source.count("\n", 0, match.start()) + 1
        yield {
            "file": rel,
            "line": line,
            "argument": arg[:160].replace("\n", " "),
            "names": names,
            "kind": kind if names else "unresolved-dynamic",
        }

def parser_self_test() -> None:
    literal = candidate_names("'record_payment'")
    conditional = candidate_names("kind === 'clock_in' ? 'clock_in_staff' : 'clock_out_staff'")
    computed = candidate_names("resolveRpcName('record_payment')")
    assert literal == ["record_payment"], literal
    assert conditional == ["clock_in_staff", "clock_out_staff"], conditional
    assert computed == [], computed
    nested = first_argument("rpc(buildName('x'), payload)", len("rpc("))
    assert nested == "buildName('x')", nested
    typed_array = """const calls: { key: string; rpc: string }[] = [{ rpc: 'revenue_forecast' }, { rpc: 'capacity_intelligence' }]"""
    typed_array += "\ncalls.map(async c => client.rpc(c.rpc))"
    selector = names_from_object_array(typed_array, "c.rpc")
    assert selector == ["revenue_forecast", "capacity_intelligence"], selector
    # A same-named local elsewhere must not shadow the map callback parameter.
    typed_array = "const c = getContext()\n" + typed_array
    selector = names_from_object_array(typed_array, "c.rpc")
    assert selector == ["revenue_forecast", "capacity_intelligence"], selector


def main() -> int:
    parser_self_test()
    if not MANIFEST.exists():
        print(f"ERROR: RPC manifest not found: {MANIFEST}", file=sys.stderr)
        return 2
    manifest = json.loads(MANIFEST.read_text(encoding="utf-8"))
    known = {item["name"] for item in manifest.get("functions", [])}
    callers = defaultdict(list)
    unresolved = []
    unknown = []

    for path in sorted(list(SRC.rglob("*.ts")) + list(SRC.rglob("*.tsx"))):
        for call in scan_file(path):
            if not call["names"]:
                unresolved.append(call)
                continue
            for name in call["names"]:
                callers[name].append(call)
                if name not in known:
                    unknown.append((name, call))

    total_calls = sum(len(v) for v in callers.values()) + len(unresolved)
    lines = [
        "# Frontend Route-to-RPC Call-Site Inventory",
        "",
        "Generated from src TypeScript files and the canonical RPC manifest. This proves discovery only; it does not certify caller identity, role checks, tenant isolation, grants, or data-level authorization.",
        "",
        f"- Unique RPC names referenced: **{len(callers)}**",
        f"- RPC call sites discovered: **{total_calls}**",
        f"- Unresolved dynamic call sites: **{len(unresolved)}**",
        f"- References missing from canonical RPC manifest: **{len(unknown)}**",
        "",
        "| RPC | Call sites | Source locations |",
        "|---|---:|---|",
    ]
    for name in sorted(callers):
        locations = sorted({f"{c['file']}:{c['line']}" for c in callers[name]})
        lines.append(f"| {name} | {len(callers[name])} | {', '.join(locations)} |")

    if unresolved:
        lines += ["", "## Unresolved dynamic RPC names", "",
                  "These call sites need explicit name resolution; no function name was inferred."]
        for call in sorted(unresolved, key=lambda c: (c["file"], c["line"])):
            lines.append(f"- {call['file']}:{call['line']} — {call['argument']}")

    if unknown:
        lines += ["", "## RPC references missing from canonical manifest", ""]
        for name, call in sorted(unknown, key=lambda item: (item[0], item[1]["file"], item[1]["line"])):
            lines.append(f"- {name} at {call['file']}:{call['line']}")

    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    OUTPUT.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"route_rpc_inventory: rpc_names={len(callers)} call_sites={total_calls} unresolved={len(unresolved)} unknown={len(unknown)}")
    print(f"wrote {OUTPUT.relative_to(ROOT)}")
    return 1 if unresolved or unknown else 0


if __name__ == "__main__":
    raise SystemExit(main())
