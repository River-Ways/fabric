#!/usr/bin/env python3
"""Generate the Avenize Production Contract manifest.

The contract is the SINGLE machine-readable statement of what production must
contain, derived from the canonical sources:

  1. supabase/migrations/*.sql  (the canonical migration chain - applied in
     filename order, later files win)  -> tables, views, functions + arg
     signatures, storage buckets.
  2. supabase/functions/*/           -> expected edge functions.
  3. src/**/*.{ts,tsx}               -> the frontend contract (.from/.rpc/
     .storage.from/.functions.invoke references). Every frontend reference
     MUST have a canonical definition, otherwise the manifest generation
     FAILS (this is the generalized schema-drift gate).

Outputs:
  supabase/contract/production_contract.json   - the machine-readable contract
  supabase/contract/integrity_seed.sql (artifact; copied into a new forward-only migration)
      - seeds integrity_rules rows (one per contract object) so the DB-side
        scanner (run_integrity_scan) checks the SAME contract server-side.

Classification (used by the verifier + the DB scanner):
  repairable=True            -> missing object may be restored by applying the
                                canonical migration that defines it.
  security_sensitive=True    -> NEVER auto-repair. Missing/drifted objects
                                produce a SECURITY_REPAIR_REQUIRED incident
                                (integrity_findings, severity=critical) and a
                                human applies the canonical migration.
"""

import json
import re
import sys
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MIGRATIONS = ROOT / "supabase" / "migrations"
FUNCTIONS_DIR = ROOT / "supabase" / "functions"
SRC = ROOT / "src"
CONTRACT_DIR = ROOT / "supabase" / "contract"
SEED_ARTIFACT = CONTRACT_DIR / "integrity_seed.sql"

RE_TABLE = re.compile(
    r"create\s+table\s+(?:if\s+not\s+exists\s+)?(?:public\.)?([a-zA-Z_][a-zA-Z0-9_]*)",
    re.IGNORECASE,
)
RE_VIEW = re.compile(
    r"create\s+(?:or\s+replace\s+)?view\s+(?:public\.)?([a-zA-Z_][a-zA-Z0-9_]*)",
    re.IGNORECASE,
)
RE_FUNCTION_HEAD = re.compile(
    r"create\s+(?:or\s+replace\s+)?function\s+(?:public\.)?([a-zA-Z_][a-zA-Z0-9_]*)\s*\(",
    re.IGNORECASE,
)


def extract_balanced_args(text: str, start: int) -> str:
    """Return the text between the paren at start-1 and its match (string-literal aware).
    Naive [^)]* truncation breaks on DEFAULT NOW() and DEFAULT date_trunc(...)."""
    depth, i, in_str = 1, start, None
    while i < len(text) and depth > 0:
        ch = text[i]
        if in_str:
            if ch == in_str:
                in_str = None
        elif ch in ("'", '"'):
            in_str = ch
        elif ch == "(":
            depth += 1
        elif ch == ")":
            depth -= 1
            if depth == 0:
                return text[start:i]
        i += 1
    return text[start:]


def _skip_sql_quoted(text: str, start: int) -> int:
    """Return the first position after a SQL quoted string or dollar-quoted body."""
    if start >= len(text):
        return start
    if text[start] == "$":
        tag = re.match(r"\$[A-Za-z_][A-Za-z0-9_]*\$|\$\$", text[start:])
        if tag:
            delimiter = tag.group(0)
            end = text.find(delimiter, start + len(delimiter))
            return len(text) if end < 0 else end + len(delimiter)
    quote = text[start]
    if quote not in ("'", '"'):
        return start
    i = start + 1
    while i < len(text):
        if text[i] == quote:
            if i + 1 < len(text) and text[i + 1] == quote:
                i += 2
                continue
            return i + 1
        if quote == "'" and text[i] == "\\" and i + 1 < len(text):
            i += 2
        else:
            i += 1
    return len(text)


def _find_function_as(text: str, start: int) -> int:
    """Find the AS keyword before a function body, ignoring strings and nested types."""
    depth = 0
    i = start
    while i < len(text):
        ch = text[i]
        if ch in ("'", '"') or ch == "$":
            skipped = _skip_sql_quoted(text, i)
            if skipped > i:
                i = skipped
                continue
        if ch == "(":
            depth += 1
        elif ch == ")":
            depth = max(0, depth - 1)
        elif ch == ";" and depth == 0:
            return -1
        elif depth == 0 and text[i:i + 2].lower() == "as":
            before = text[i - 1] if i else " "
            after = text[i + 2] if i + 2 < len(text) else " "
            if not (before.isalnum() or before == "_") and not (after.isalnum() or after == "_"):
                return i
        i += 1
    return -1


def _find_statement_end(text: str, start: int) -> int:
    """Find a statement semicolon while ignoring quoted strings and dollar bodies."""
    i = start
    while i < len(text):
        if text[i] in ("'", '"') or text[i] == "$":
            skipped = _skip_sql_quoted(text, i)
            if skipped > i:
                i = skipped
                continue
        if text[i] == ";":
            return i
        i += 1
    return len(text)


def iter_function_defs(text: str):
    """Yield each active CREATE FUNCTION header with its signature.

    PostgreSQL permits security options either before AS or after the function
    body. Inspect both declaration regions while excluding the body and unrelated
    migration statements.
    """
    for m in RE_FUNCTION_HEAD.finditer(text):
        args = extract_balanced_args(text, m.end())
        closing_paren = m.end() + len(args)
        after_args = closing_paren + 1
        as_pos = _find_function_as(text, after_args)
        if as_pos < 0:
            statement_end = _find_statement_end(text, after_args)
            header = text[m.start():statement_end]
        else:
            body_start = as_pos + 2
            while body_start < len(text) and text[body_start].isspace():
                body_start += 1
            body_end = body_start
            if body_start < len(text) and text[body_start] == "$":
                tag = re.match(r"\$[A-Za-z_][A-Za-z0-9_]*\$|\$\$", text[body_start:])
                if tag:
                    delimiter = tag.group(0)
                    closing_body = text.find(delimiter, body_start + len(delimiter))
                    body_end = len(text) if closing_body < 0 else closing_body + len(delimiter)
            else:
                quote_start = body_start
                if (
                    body_start + 1 < len(text)
                    and text[body_start] in "eEbBxX"
                    and text[body_start + 1] in ("'", '"')
                ):
                    quote_start += 1
                elif (
                    body_start + 2 < len(text)
                    and text[body_start:body_start + 2].lower() == "u&"
                    and text[body_start + 2] in ("'", '"')
                ):
                    quote_start += 2
                if quote_start < len(text) and text[quote_start] in ("'", '"'):
                    body_end = _skip_sql_quoted(text, quote_start)
            statement_end = _find_statement_end(text, body_end)
            header = text[m.start():as_pos] + " " + text[body_end:statement_end]
        yield m.group(1), args, header

RE_DROP_HEAD = re.compile(
    r"drop\s+(table|view|function)\s+(?:if\s+exists\s+)?(?:public\.)?([a-zA-Z_][a-zA-Z0-9_]*)",
    re.IGNORECASE,
)


def iter_drop_defs(text: str):
    """Yield (kind, name, signature) for each DROP statement.

    `signature` is the parenthesised argument list when the DROP names one, and
    None when it does not. A DROP FUNCTION with a signature removes exactly that
    overload; a bare DROP FUNCTION removes every overload. The two must not be
    conflated: several functions in this chain legitimately have more than one
    overload (e.g. transition_demand), so popping the whole name on a
    single-overload drop erased a definition that is still present.
    """
    for m in RE_DROP_HEAD.finditer(text):
        kind, name = m.group(1).lower(), m.group(2)
        signature = None
        if kind == "function":
            rest = text[m.end():]
            probe = re.match(r"\s*\(", rest)
            if probe:
                signature = extract_balanced_args(text, m.end() + probe.end())
        yield kind, name, signature


RE_BUCKET = re.compile(
    r"insert\s+into\s+storage\.buckets[^;]*?values\s*\(\s*'([a-zA-Z0-9_-]+)'",
    re.IGNORECASE | re.DOTALL,
)
RE_LINE_COMMENT = re.compile(r"--[^\n]*")
RE_BLOCK_COMMENT = re.compile(r"/\*.*?\*/", re.DOTALL)


def strip_sql_comments(text: str) -> str:
    text = RE_BLOCK_COMMENT.sub(" ", text)
    return RE_LINE_COMMENT.sub(" ", text)

RE_FE_FROM = re.compile(r"\.from\(\s*['\"]([a-zA-Z_][a-zA-Z0-9_]*)['\"]")
RE_FE_RPC = re.compile(r"\.rpc\(\s*['\"]([a-zA-Z_][a-zA-Z0-9_]*)['\"]")
RE_FE_BUCKET = re.compile(r"\.storage\s*\.\s*from\(\s*['\"]([a-zA-Z0-9_-]+)['\"]")
RE_FE_INVOKE = re.compile(r"\.functions\.invoke\(\s*['\"]([a-zA-Z0-9_-]+)['\"]")
RE_FE_EDGE_URL = re.compile(r"/functions/v1/([a-zA-Z0-9_-]+)\b")

# Objects whose absence/mutation is a SECURITY event, never a silent repair.
SECURITY_NAME_PATTERNS = re.compile(
    r"(?:^|_)auth(?:_|$)|security|rate_limit|password|webauthn|mfa|totp|api_key|secret|"
    r"platform_admin|riverways|get_current_staff|get_current_accessible|"
    r"is_platform_admin|is_riverways_admin|rls|permission|tenant_guard|"
    r"member_kind|role_immutability|structural_immutability|audit|ai_agent_control|control_plane|"
    r"ai_capability_authorities|authority_graph|assert_business_access|has_business_role|"
    r"is_business_member|can_access_module|can_add_team_member|list_accessible_modules|"
    r"ensure_business_approval_config|enforce_payment_transaction_transition|"
    r"guard_handoff_status_transition|account_deletion_retention_check|"
    r"create_organization_legal_hold|release_organization_legal_hold|"
    r"start_privacy_processing_run|upsert_organization_retention_policy|"
    r"avenize_(?:allocate_payment|close_fiscal_period|post_inventory_movement|"
    r"post_invoice_to_ledger|post_journal_entry|post_stock_reconciliation|"
    r"reconcile_bank_account|release_stock_reservation|reserve_stock)",
    re.IGNORECASE,
)
SKIP_TABLE_PREFIXES = ("pg_", "sql_")


TYPE_ALIASES = [
    ("character varying", "text"),
    ("timestamp with time zone", "timestamptz"),
    ("timestamp without time zone", "timestamp"),
    ("double precision", "float8"),
    ("bigserial", "int8"),
    ("bigint", "int8"),
    ("smallint", "int2"),
    ("integer", "int4"),
    ("int", "int4"),
    ("serial", "int4"),
    ("decimal", "numeric"),
    ("bool", "boolean"),
]


def normalize_args_text(args: str) -> str:
    """Word-boundary type alias canonicalization (mirrors contract_normalize_args)."""
    s = re.sub(r"\s+", " ", (args or "").lower()).strip()
    for old, new in TYPE_ALIASES:
        s = re.sub(rf"\b{re.escape(old)}\b", new, s)
    return s


def normalize_signature(args: str) -> str:
    """Normalize a function arg list to 'name type, name type' form."""
    args = args.strip()
    if not args:
        return ""
    parts = []
    depth = 0
    current = ""
    for ch in args:
        if ch == "(":
            depth += 1
        elif ch == ")":
            depth -= 1
        if ch == "," and depth == 0:
            parts.append(current.strip())
            current = ""
        else:
            current += ch
    if current.strip():
        parts.append(current.strip())
    norm = []
    for p in parts:
        p = re.sub(r"\s+", " ", p)
        p = re.split(r"\s+default\s+", p, flags=re.IGNORECASE)[0].strip()
        norm.append(normalize_args_text(p))
    return ", ".join(norm)


def parse_migrations():
    tables, views, functions, buckets = {}, {}, {}, {}
    for path in sorted(MIGRATIONS.glob("*.sql")):
        try:
            text = path.read_text(encoding="utf-8", errors="replace")
        except OSError:
            continue
        text = strip_sql_comments(text)
        for kind, name, signature in iter_drop_defs(text):
            if kind == "table":
                tables.pop(name, None)
            elif kind == "view":
                views.pop(name, None)
            elif kind == "function":
                entry = functions.get(name)
                if entry is None:
                    continue
                if signature is None:
                    # A bare DROP FUNCTION removes every overload of the name.
                    functions.pop(name, None)
                else:
                    # A DROP FUNCTION with a signature removes exactly that
                    # overload. Dropping the whole name instead would erase
                    # overloads that are still defined (the transition_demand
                    # case), making the manifest disagree with the database.
                    sig = normalize_signature(signature)
                    entry["definitions"].pop(sig, None)
                    entry["signatures"] = list(entry["definitions"])
                    if not entry["signatures"]:
                        functions.pop(name, None)
        for m in RE_TABLE.finditer(text):
            name = m.group(1)
            if name.startswith(SKIP_TABLE_PREFIXES):
                continue
            tables[name] = path.name
        for m in RE_VIEW.finditer(text):
            views[m.group(1)] = path.name
        for name, raw_args, function_header in iter_function_defs(text):
            sig = normalize_signature(raw_args)
            entry = functions.setdefault(name, {"defined_in": path.name, "signatures": [], "definitions": {}})
            entry["defined_in"] = path.name  # later file wins
            # Later CREATE OR REPLACE definitions replace the same overload.
            entry["definitions"][sig] = function_header
            entry["signatures"] = list(entry["definitions"])
        for m in RE_BUCKET.finditer(text):
            buckets[m.group(1)] = path.name
    return tables, views, functions, buckets


def parse_frontend():
    refs = {"tables": set(), "rpcs": set(), "buckets": set(), "edge_functions": set()}
    for path in list(SRC.rglob("*.ts")) + list(SRC.rglob("*.tsx")):
        try:
            text = path.read_text(encoding="utf-8", errors="replace")
        except OSError:
            continue
        refs["rpcs"].update(RE_FE_RPC.findall(text))
        refs["buckets"].update(RE_FE_BUCKET.findall(text))
        refs["edge_functions"].update(RE_FE_INVOKE.findall(text))
        refs["edge_functions"].update(RE_FE_EDGE_URL.findall(text))
        # RE_FE_FROM also matches the `.from(` inside `.storage.from(`, so
        # remove the storage calls before scanning for table queries. Doing
        # this per-file is what makes a name that is BOTH a table and a bucket
        # (e.g. documents) resolve correctly: the storage call is dropped while
        # the genuine `.from('documents')` query is kept. A global
        # `tables -= buckets` instead erased such names from tables entirely,
        # hiding a real table reference whenever a bucket shared its name.
        refs["tables"].update(RE_FE_FROM.findall(RE_FE_BUCKET.sub(" ", text)))
    return {k: sorted(v) for k, v in refs.items()}


def parse_edge_functions():
    out = []
    if FUNCTIONS_DIR.is_dir():
        for child in sorted(FUNCTIONS_DIR.iterdir()):
            if child.is_dir() and not child.name.startswith("_") and (child / "index.ts").exists():
                out.append(child.name)
    return out


def is_security_sensitive(name, kind, function_definition_header=""):
    """Classify the object itself, never unrelated statements in its migration.

    A migration-wide REVOKE/CREATE POLICY was previously enough to mark every
    function in that file security-sensitive. That produced hundreds of false
    positives and obscured the genuinely critical objects. Function-level
    SECURITY DEFINER is evaluated only in that function's own declaration;
    sensitive names remain fail-closed for all object kinds.
    """
    if SECURITY_NAME_PATTERNS.search(name):
        return True
    if kind == "function" and re.search(
        r"\bsecurity\s+definer\b", function_definition_header, re.IGNORECASE
    ):
        return True
    return False


def sql_quote(value: str) -> str:
    return "'" + value.replace("'", "''") + "'"


def build_contract_rule_prune_statement(rule_keys):
    """Delete stale generated contract rules without fragile LIKE escaping."""
    keys = ", ".join(sql_quote(k) for k in sorted(rule_keys))
    return (
        "delete from public.integrity_rules where left(rule_key, 9) = 'contract_'"
        + f" and rule_key <> all (array[{keys}]::text[]);"
    )

def main():
    tables, views, functions, buckets = parse_migrations()
    fe = parse_frontend()
    edge_functions = parse_edge_functions()

    objects = []

    def add(kind, name, defined_in, function_definition_header=""):
        sec = is_security_sensitive(name, kind, function_definition_header)
        objects.append(
            {
                "kind": kind,
                "name": name,
                "defined_in": defined_in,
                "repairable": not sec,
                "security_sensitive": sec,
                "frontend_referenced": name
                in (fe["tables"] if kind in ("table", "view") else fe["rpcs"] if kind == "function" else fe["buckets"]),
            }
        )

    for name, src in sorted(tables.items()):
        add("table", name, src)
    for name, src in sorted(views.items()):
        add("view", name, src)
    for name, info in sorted(functions.items()):
        active_headers = "\n".join(info.get("definitions", {}).values())
        add("function", name, info["defined_in"], active_headers)
        objects[-1]["signatures"] = info["signatures"]
    for name, src in sorted(buckets.items()):
        add("bucket", name, src)

    missing = []
    for t in fe["tables"]:
        if t not in tables and t not in views:
            missing.append(f"frontend table reference has no canonical definition: {t}")
    for r in fe["rpcs"]:
        if r not in functions:
            missing.append(f"frontend rpc reference has no canonical definition: {r}")
    for b in fe["buckets"]:
        if b not in buckets:
            missing.append(f"frontend bucket reference has no canonical definition: {b}")
    for fn in fe["edge_functions"]:
        if fn not in edge_functions:
            missing.append(f"frontend edge-function invoke has no canonical definition: {fn}")

    contract = {
        "counts": {
            "tables": len(tables),
            "views": len(views),
            "functions": len(functions),
            "buckets": len(buckets),
            "edge_functions": len(edge_functions),
        },
        "objects": objects,
        "functions": {name: info["signatures"] for name, info in sorted(functions.items())},
        "edge_functions": edge_functions,
        "frontend": fe,
    }

    CONTRACT_DIR.mkdir(parents=True, exist_ok=True)
    (CONTRACT_DIR / "production_contract.json").write_text(
        json.dumps(contract, indent=2) + "\n", encoding="utf-8"
    )

    # --- Generate the DB-side integrity seed (same contract, server-side) ---
    lines = [
        "-- GENERATED FILE - do not edit by hand.",
        "-- Regenerate with: python3 scripts/generate_contract_manifest.py",
        "--",
        "-- Seeds integrity_rules with one row per Production Contract object so",
        "-- run_integrity_scan() checks the SAME contract the CI verifier checks.",
        "-- repairable=false objects are SECURITY-SENSITIVE: a missing/drifted",
        "-- object opens a critical finding (SECURITY_REPAIR_REQUIRED) and is",
        "-- never silently repaired.",
        "",
    ]
    seen_keys = set()
    all_rule_keys = []
    for obj in objects:
        rule_key = f"contract_{obj['kind']}__{obj['name']}"
        if rule_key in seen_keys:
            continue
        seen_keys.add(rule_key)
        all_rule_keys.append(rule_key)
        contract_json = json.dumps(
            {
                "object_type": obj["kind"],
                "object_name": obj["name"],
                "signatures": obj.get("signatures", []),
                "repairable": obj["repairable"],
                "defined_in": obj["defined_in"],
            },
            separators=(",", ":"),
        )
        severity = "critical" if obj["security_sensitive"] else "warning"
        auto_repair = "false"  # repairs go through the canonical migration, never inline DDL
        lines.append(
            "insert into public.integrity_rules(rule_key,name,description,severity,auto_repair,repair_action,contract) values ("
            f"{sql_quote(rule_key)},{sql_quote('Contract: ' + obj['kind'] + ' ' + obj['name'])},"
            f"{sql_quote('Production contract object defined in ' + obj['defined_in'])},"
            f"{sql_quote(severity)},{auto_repair},"
            + sql_quote("apply_canonical_migration" if obj["repairable"] else "security_repair_required")
            + f",{sql_quote(contract_json)}::jsonb) on conflict(rule_key) do update"
            + " set contract = excluded.contract, contract_status = 'registered', updated_at = now();"
        )
    # The rules table mirrors the contract exactly: remove rules for objects
    # that left the contract (dropped objects, parser refinements). Only
    # contract-registered rules are deleted; bespoke + repairable rules stay.
    lines.append(build_contract_rule_prune_statement(all_rule_keys))
    lines.append("")
    SEED_ARTIFACT.write_text("\n".join(lines), encoding="utf-8")
    print(f"integrity seed artifact: {SEED_ARTIFACT}")

    print(f"contract: {len(objects)} objects "
          f"({len(tables)} tables, {len(views)} views, {len(functions)} functions, "
          f"{len(buckets)} buckets, {len(edge_functions)} edge functions)")
    print(f"frontend: {len(fe['tables'])} tables, {len(fe['rpcs'])} rpcs, "
          f"{len(fe['buckets'])} buckets, {len(fe['edge_functions'])} edge functions referenced")
    if missing:
        print("CONTRACT VIOLATIONS:", file=sys.stderr)
        for m in missing:
            print(f"  - {m}", file=sys.stderr)
        sys.exit(1)
    print("OK: every frontend reference has a canonical definition")


if __name__ == "__main__":
    main()
