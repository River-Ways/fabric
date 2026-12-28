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
  supabase/migrations/20261228210000_contract_integrity_seed_refresh.sql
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
SEED_MIGRATION = MIGRATIONS / "20261228210000_contract_integrity_seed_refresh.sql"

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


def iter_function_defs(text: str):
    for m in RE_FUNCTION_HEAD.finditer(text):
        yield m.group(1), extract_balanced_args(text, m.end())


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
    r"(?:^|_)(?:"
    r"auth(?:entication|orization|orized|enticate|enticates)?|security|rate_limit|password|webauthn|mfa|totp|api_key|secret|"
    r"platform_admin|riverways|get_current_staff|get_current_accessible|"
    r"is_platform_admin|is_riverways_admin|is_business_member|has_business_role|"
    r"assert_business_access|link_entities|rls|permission|tenant_guard|"
    r"sso|session|otp|invite|token|portal|user_is_admin|user_in_business|"
    r"can_access_module|can_add_team_member|can_approve|provision_sso_user|"
    r"sync_entitlement_from_subscription|verify_custom_domain|set_active_role|"
    r"clear_active_role|record_otp_verification|check_separation_of_duties|"
    r"member_kind|role_immutability|structural_immutability|audit|"
    r"approve|approval|payment|billing|subscription|invoice|ledger|cashflow|account|balance|"
    r"payroll|salary|leave|time|timesheet|attendance|staff|employee|user|member|role|"
    r"business|automation|webhook|notification|incident|migration|risk|feature|"
    r"entitlement|refund|purchase|vendor|goods|expense|bank|reconciliation|delete|archive|"
    r"transfer|grant|award|unlock|reward|financial|deal|customer|client|export|privacy|"
    r"consent|data_subject|campaign|email|sms|document|storage|file|identity|oauth|"
    r"circuit|trust|operational|subsidiary|contact|lead|order|message|conversation|chat|"
    r"wallet|transaction|charge|payout|merchant|provider|credential|verification|"
    r"invitation|passkey|access|membership|policy|data_protection|gdpr|compliance|"
    r"company|team|channel|requisition|journal|compensation|organogram|people|agent|"
    r"platform|protocol|action_step|action_protocol|direct_reports|purchase_order|persona"
    r")(?![a-z0-9])",
    re.IGNORECASE,
)

SECURITY_MIGRATION_HINTS = re.compile(
    r"revoke|create\s+policy|drop\s+policy|security\s+definer", re.IGNORECASE
)

# Authorization RPCs are security boundaries even when their defining
# migration does not contain an explicit GRANT/REVOKE or SECURITY DEFINER
# statement. Never classify them as repairable from name heuristics alone.
SECURITY_CRITICAL_FUNCTIONS = {
    "is_business_member",
    "has_business_role",
    "assert_business_access",
    "link_entities",
    # Server-side authority, tenant-data, billing and revenue-integrity APIs.
    "check_ai_action_authority",
    "list_accessible_modules",
    "get_pending_approvals",
    "get_my_channels",
    "get_public_profile",
    "plan_price_cents",
    "payment_is_e2e_test",
}

# Capability grants and the authority graph are security data, even though
# generic authority-ranking helper names are not automatically classified.
SECURITY_CRITICAL_TABLES = {"ai_capability_authorities", "api_keys", "authority_graph", "businesses", "kb_page_permissions", "rate_limits"}


def parse_attack_matrix_critical_functions():
    """Treat every P0/P1 RPC in the security attack matrix as non-repairable."""
    matrix = ROOT / "supabase" / "security" / "RPC_ATTACK_MATRIX.md"
    if not matrix.is_file():
        return set()
    critical = set()
    for line in matrix.read_text(encoding="utf-8", errors="replace").splitlines():
        if not re.search(r"\|\s*P[01]\s*\|\s*$", line):
            continue
        match = re.search(r"`([^\`]+)`", line)
        if match:
            critical.add(match.group(1).lower())
    return critical


ATTACK_MATRIX_CRITICAL_FUNCTIONS = parse_attack_matrix_critical_functions()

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
            name = m.group(1)
            if name.startswith(SKIP_TABLE_PREFIXES):
                continue
            tables[name] = path.name
        for m in RE_VIEW.finditer(text):
            views[m.group(1)] = path.name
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


def function_definition_has_security_controls(name, migration_text):
    """Inspect this function's DDL, including SECURITY DEFINER after its dollar body."""
    if not migration_text:
        return False

    text = strip_sql_comments(migration_text)
    for match in RE_FUNCTION_HEAD.finditer(text):
        if match.group(1).lower() != name.lower():
            continue
        args = extract_balanced_args(text, match.end())
        after_args = match.end() + len(args) + 1
        tail = text[after_args:]
        as_match = re.search(r"\bas\s+(\$[a-zA-Z_0-9]*\$)", tail[:4000], re.IGNORECASE)
        if as_match:
            tag = as_match.group(1)
            body_start = after_args + as_match.end()
            body_end = text.find(tag, body_start)
            if body_end >= 0:
                trailer_start = body_end + len(tag)
                statement_end = text.find(";", trailer_start)
                if statement_end < 0:
                    statement_end = len(text)
                header = tail[:as_match.start()]
                trailer = text[trailer_start:statement_end]
                if re.search(r"\bsecurity\s+definer\b", header + trailer, re.IGNORECASE):
                    return True
        elif re.search(r"\bsecurity\s+definer\b", tail[:1200], re.IGNORECASE):
            return True
    return False


def function_has_explicit_acl_restriction(name, all_migration_text):
    """Any function-scoped REVOKE across the migration chain is a security signal."""
    if not all_migration_text:
        return False
    text = strip_sql_comments(all_migration_text)
    revoke = re.compile(
        rf"\brevoke\s+(?:all|execute)\s+on\s+function\s+(?:public\.)?{re.escape(name)}\s*\(",
        re.IGNORECASE,
    )
    service_role_grant = re.compile(
        rf"\bgrant\s+execute\s+on\s+function\s+(?:public\.)?{re.escape(name)}\s*\([^;]*?\)\s+to\s+service_role\b",
        re.IGNORECASE | re.DOTALL,
    )
    return bool(revoke.search(text) or service_role_grant.search(text))


def is_security_sensitive(name, kind, defining_migration_text, all_migration_text=""):
    lower_name = name.lower()
    if kind == "table" and lower_name in SECURITY_CRITICAL_TABLES:
        return True
    if kind == "function" and (
        lower_name in SECURITY_CRITICAL_FUNCTIONS
        or lower_name in ATTACK_MATRIX_CRITICAL_FUNCTIONS
    ):
        return True
    if SECURITY_NAME_PATTERNS.search(name):
        return True
    if kind == "function" and (
        function_definition_has_security_controls(name, defining_migration_text)
        or function_has_explicit_acl_restriction(name, all_migration_text)
    ):
        return True
    return False

def sql_quote(value: str) -> str:
    return "'" + value.replace("'", "''") + "'"


def render_integrity_seed(objects):
    """Render an idempotent, contract-managed integrity-rule seed migration."""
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
        repair_action = "security_repair_required" if obj["security_sensitive"] else "apply_canonical_migration"
        lines.append(
            "insert into public.integrity_rules(rule_key,name,description,severity,auto_repair,repair_action,contract,contract_status) values ("
            f"{sql_quote(rule_key)},{sql_quote('Contract: ' + obj['kind'] + ' ' + obj['name'])},"
            f"{sql_quote('Production contract object defined in ' + obj['defined_in'])},"
            f"{sql_quote(severity)},{auto_repair},{sql_quote(repair_action)},"
            f"{sql_quote(contract_json)}::jsonb,'registered') on conflict(rule_key) do update"
            + " set name = excluded.name, description = excluded.description,"
            + " severity = excluded.severity, auto_repair = excluded.auto_repair,"
            + " repair_action = excluded.repair_action, contract = excluded.contract,"
            + " contract_status = 'registered', updated_at = now();"
        )
    # Older generated rows predate contract_status on INSERT. Backfill only
    # rows bearing the reserved generated key/name/description signature.
    lines.append(
        "update public.integrity_rules set contract_status = 'registered'"
        + " where contract_status is null"
        + " and rule_key like 'contract\\_%' escape '\\'"
        + " and name like 'Contract: %'"
        + " and description like 'Production contract object defined in %';"
    )
    # Only contract-registered rows are pruned; bespoke integrity rules survive.
    keys = ", ".join(sql_quote(k) for k in sorted(all_rule_keys))
    lines.append(
        "delete from public.integrity_rules where contract_status = 'registered'"
        + " and rule_key like 'contract\\_%' escape '\\'"
        + f" and rule_key <> all (array[{keys}]::text[]);"
    )
    lines.append("")
    return "\n".join(lines)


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

    all_migration_text = "\n".join(migration_texts.values())
    objects = []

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

    SEED_MIGRATION.write_text(render_integrity_seed(objects), encoding="utf-8")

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
