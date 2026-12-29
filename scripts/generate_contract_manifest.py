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
  supabase/contract/production_contract.json - the machine-readable contract
  supabase/contract/integrity_rules_seed.sql - optional reviewable SQL snapshot,
      emitted only when --emit-integrity-seed is explicitly supplied.

The initial integrity seed migration is historical/applied migration history.
Normal contract generation must never rewrite an existing migration. To create
a production change, generate the optional SQL snapshot, review it, then use the
Supabase CLI to create a new migration; do not edit the historical seed file.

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
SEED_OUTPUT = CONTRACT_DIR / "integrity_rules_seed.sql"

RE_TABLE = re.compile(
    r"create\s+table\s+(?:if\s+not\s+exists\s+)?"
    r"(?:(?P<schema>[a-zA-Z_][a-zA-Z0-9_]*)\.)?(?P<name>[a-zA-Z_][a-zA-Z0-9_]*)",
    re.IGNORECASE,
)
RE_VIEW = re.compile(
    r"create\s+(?:or\s+replace\s+)?view\s+"
    r"(?:(?P<schema>[a-zA-Z_][a-zA-Z0-9_]*)\.)?(?P<name>[a-zA-Z_][a-zA-Z0-9_]*)",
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


def iter_function_defs(text: str):
    for m in RE_FUNCTION_HEAD.finditer(text):
        yield m.group(1), extract_balanced_args(text, m.end())


RE_DROP_HEAD = re.compile(
    r"drop\s+(table|view|function)\s+(?:if\s+exists\s+)?"
    r"(?:(?P<schema>[a-zA-Z_][a-zA-Z0-9_]*)\.)?(?P<name>[a-zA-Z_][a-zA-Z0-9_]*)",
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
        kind = m.group(1).lower()
        schema, name = m.group("schema"), m.group("name")
        if schema and schema.lower() != "public":
            name = f"{schema}.{name}"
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
    r"(?:^|_)(?:auth(?:entication|orized|orization)?|security|rate_limit|password|"
    r"webauthn|mfa|totp|api_key|secret|platform_admin|riverways|"
    r"get_current_staff|get_current_accessible|is_platform_admin|is_riverways_admin|"
    r"rls|permission|tenant_guard|member_kind|role_immutability|"
    r"structural_immutability|business_member|business_role|accessible_business|"
    r"assert_business_access|membership|audit|sso|invite|portal|entitlement|"
    r"session|otp|domain|admin|active_role|user_in_business|can_access_module|api_keys|rate_limits|capability_authorities|authority_graph|staff_identity_scope|can_add_team_member|payment_transaction_transition|staff_active)(?:_|$)",
    re.IGNORECASE,
)
SECURITY_FUNCTION_DEFINER = re.compile(r"\bsecurity\s+definer\b", re.IGNORECASE)

# Table names need a narrower classifier than RPC names. Broad terms such as
# "session", "portal", "sso", or "admin" describe many ordinary product tables;
# they must not silently convert every such table into a protected object.
SECURITY_FUNCTION_NAMES = {
    "add_manual_time_entry",
    "approve_time_off",
    "cancel_payment_request",
    "cancel_subscription",
    "confirm_plan_payment",
    "deny_time_off",
    "enforce_payment_transaction_transition",
    "execute_automation_action",
    "get_account_balance",
    "send_notification",
    "settle_provider_payment",
    "trigger_webhook",
    "update_subscription_from_webhook",
}

SECURITY_TABLE_NAME_PATTERNS = re.compile(
    r"(?:^|_)(?:auth|security|rate_limits?|password|webauthn|mfa|totp|"
    r"api_keys?|secrets?|platform_admins?|riverways_admins?|riverways_account_types|"
    r"rls|permissions?|roles?|invites?|memberships?|tenant_guard|member_kind|"
    r"business_member|business_role|businesses|audit|staff|"
    r"account_balances|account_deletion_requests|customer_success_accounts|"
    r"business_entitlements?|business_product_entitlements|business_subscriptions|business_feature_overrides|"
    r"payment|payments|subscription|subscriptions|"
    r"financial|ledger|bank|invoice|invoices|expense|expenses|leave|payroll|"
    r"organization_data_retention_policies|organization_legal_holds|retention_policies|legal_holds|"
    r"loan_repayments|rent_payments|functional_roles|"
    r"ai_capability_authorities|authority_graph|staff_hr_sensitive|staff_visible_birthdays)(?:_|$)",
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
                    entry["signatures"] = [s for s in entry["signatures"] if s != sig]
                    if not entry["signatures"]:
                        functions.pop(name, None)
        for m in RE_TABLE.finditer(text):
            schema, name = m.group("schema"), m.group("name")
            if schema and schema.lower() != "public":
                name = f"{schema}.{name}"
            if name.rsplit(".", 1)[-1].startswith(SKIP_TABLE_PREFIXES):
                continue
            tables[name] = path.name
        for m in RE_VIEW.finditer(text):
            schema, name = m.group("schema"), m.group("name")
            if schema and schema.lower() != "public":
                name = f"{schema}.{name}"
            views[name] = path.name
        for name, raw_args in iter_function_defs(text):
            sig = normalize_signature(raw_args)
            entry = functions.setdefault(name, {"defined_in": path.name, "signatures": []})
            entry["defined_in"] = path.name  # later file wins
            if sig not in entry["signatures"]:
                entry["signatures"].append(sig)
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


def extract_sql_statement(text, start):
    """Extract one SQL statement, respecting quoted strings and dollar bodies."""
    i = start
    single_quote = False
    double_quote = False
    line_comment = False
    block_depth = 0
    dollar_tag = None

    while i < len(text):
        if line_comment:
            if text[i] == "\n":
                line_comment = False
            i += 1
            continue
        if block_depth:
            if text.startswith("/*", i):
                block_depth += 1
                i += 2
            elif text.startswith("*/", i):
                block_depth -= 1
                i += 2
            else:
                i += 1
            continue
        if dollar_tag:
            if text.startswith(dollar_tag, i):
                i += len(dollar_tag)
                dollar_tag = None
            else:
                i += 1
            continue
        if single_quote:
            if text[i] == "'" and i + 1 < len(text) and text[i + 1] == "'":
                i += 2
            elif text[i] == "'":
                single_quote = False
                i += 1
            else:
                i += 1
            continue
        if double_quote:
            if text[i] == '"' and i + 1 < len(text) and text[i + 1] == '"':
                i += 2
            elif text[i] == '"':
                double_quote = False
                i += 1
            else:
                i += 1
            continue
        if text.startswith("--", i):
            line_comment = True
            i += 2
        elif text.startswith("/*", i):
            block_depth = 1
            i += 2
        elif text[i] == "'":
            single_quote = True
            i += 1
        elif text[i] == '"':
            double_quote = True
            i += 1
        elif text[i] == "$":
            tag = re.match(r"\$[A-Za-z_][A-Za-z0-9_]*\$|\$\$", text[i:])
            if tag:
                dollar_tag = tag.group(0)
                i += len(dollar_tag)
            else:
                i += 1
        elif text[i] == ";":
            return text[start:i + 1]
        else:
            i += 1
    return text[start:]


def function_security_statements(name, migration_text):
    """Return every complete CREATE FUNCTION statement for this function name.

    A contract entry groups overloads by name, so one SECURITY DEFINER overload
    must keep the grouped entry security-sensitive even if another overload is
    SECURITY INVOKER.
    """
    statements = []
    for match in RE_FUNCTION_HEAD.finditer(migration_text):
        if match.group(1).lower() == name.lower():
            statements.append(extract_sql_statement(migration_text, match.start()))
    return statements


def is_security_sensitive(name, kind, defining_migration_text, all_migration_text=None):
    # The core accounts table is sensitive, but suffix-matching "accounts"
    # would also overclassify unrelated product tables such as portal_accounts.
    classification_name = name.rsplit(".", 1)[-1]
    if kind == "table" and classification_name.lower() == "accounts":
        return True
    name_pattern = SECURITY_TABLE_NAME_PATTERNS if kind == "table" else SECURITY_NAME_PATTERNS
    if name_pattern.search(classification_name):
        return True
    if kind == "function" and name.lower() in SECURITY_FUNCTION_NAMES:
        return True
    if kind == "function" and all_migration_text:
        # Some SECURITY INVOKER trigger/helper functions are hardened by a
        # dynamic DO block. Scope the proname allowlist to blocks that actually
        # execute ALTER FUNCTION ... SET search_path; unrelated catalog queries
        # and commented examples must not create security classifications.
        migration_sql = strip_sql_comments(all_migration_text)
        do_blocks = re.finditer(
            r"\bDO\s+(\$[a-z_0-9]*\$).*?\1\s*;",
            migration_sql,
            re.IGNORECASE | re.DOTALL,
        )
        for block_match in do_blocks:
            block = block_match.group(0)
            if not re.search(r"\bEXECUTE\s+format\s*\(", block, re.IGNORECASE):
                continue
            if not re.search(
                r"\bALTER\s+FUNCTION\b.*?\bSET\s+search_path\b",
                block,
                re.IGNORECASE | re.DOTALL,
            ):
                continue
            for match in re.finditer(
                r"\bp\.proname\s+IN\s*\((.*?)\)",
                block,
                re.IGNORECASE | re.DOTALL,
            ):
                hardened_names = {
                    value.lower()
                    for value in re.findall(r"'([a-z_][a-z0-9_]*)'", match.group(1), re.IGNORECASE)
                }
                if name.lower() in hardened_names:
                    return True
    if kind != "function" or not defining_migration_text:
        return False

    statements = function_security_statements(name, defining_migration_text)
    if any(
        re.search(r"\bSECURITY\s+DEFINER\b", statement, re.IGNORECASE)
        for statement in statements
    ):
        return True

    function_name = re.escape(name)
    # Function definitions are classified only from their own CREATE FUNCTION
    # statement, but explicit grants/revocations and search_path hardening may
    # legitimately live in a later migration. Search all migrations with an
    # exact function-name/signature anchor so unrelated functions never leak.
    privilege_scope = all_migration_text if all_migration_text is not None else defining_migration_text
    exact_privilege = re.compile(
        rf"\b(?:REVOKE|GRANT)\s+(?:EXECUTE|ALL(?:\s+PRIVILEGES)?)\s+ON\s+FUNCTION\s+(?:public\.)?{function_name}\s*\(",
        re.IGNORECASE,
    )
    if exact_privilege.search(privilege_scope):
        return True

    exact_search_path = re.compile(
        rf"\bALTER\s+FUNCTION\s+(?:public\.)?{function_name}\s*\([^;]*?\)\s+SET\s+search_path\b",
        re.IGNORECASE,
    )
    return bool(exact_search_path.search(privilege_scope))


def sql_quote(value: str) -> str:
    return "'" + value.replace("'", "''") + "'"


def main():
    tables, views, functions, buckets = parse_migrations()
    fe = parse_frontend()
    edge_functions = parse_edge_functions()

    migration_texts = {}
    for path in MIGRATIONS.glob("*.sql"):
        try:
            migration_texts[path.name] = path.read_text(encoding="utf-8", errors="replace")
        except OSError:
            pass

    objects = []
    all_migration_text = "\n".join(migration_texts.values())

    def add(kind, name, defined_in):
        sec = is_security_sensitive(
            name,
            kind,
            migration_texts.get(defined_in, ""),
            all_migration_text,
        )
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
        add("function", name, info["defined_in"])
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
            + " set name = excluded.name, description = excluded.description, severity = excluded.severity, auto_repair = excluded.auto_repair, repair_action = excluded.repair_action, contract = excluded.contract, contract_status = 'registered', updated_at = now();"
        )
    # The rules table mirrors the contract exactly: remove rules for objects
    # that left the contract (dropped objects, parser refinements). Only
    # contract-registered rules are deleted; bespoke + repairable rules stay.
    keys = ", ".join(sql_quote(k) for k in sorted(all_rule_keys))
    lines.append(
        "delete from public.integrity_rules where rule_key like 'contract\\_%' escape '\\'"
        + f" and rule_key <> all (array[{keys}]::text[]);"
    )
    lines.append("")
    if "--emit-integrity-seed" in sys.argv:
        SEED_OUTPUT.write_text("\n".join(lines), encoding="utf-8")
        print(f"wrote review-only integrity seed: {SEED_OUTPUT.relative_to(ROOT)}")
    else:
        print("integrity seed unchanged (use --emit-integrity-seed for a review-only SQL snapshot)")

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
