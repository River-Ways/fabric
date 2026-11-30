#!/usr/bin/env python3
"""Keep the SQL export authorization matrix in parity with canonical TypeScript RBAC.

The database is the security boundary; this check makes drift between
src/lib/permissions.ts and can_export_scoped_data() visible in CI without
connecting to Supabase or requiring secrets.
"""
from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PERMISSIONS_FILE = ROOT / "src" / "lib" / "permissions.ts"
MIGRATION_FILE = ROOT / "supabase" / "migrations" / "20261017150000_export_authorization_closure.sql"

ROLES = ("owner", "admin", "manager", "team_lead", "staff")
ENTITY_MODULE = {
    "invoices": "invoices",
    "quotes": "invoices",
    "payments": "invoices",
    "tasks": "tasks",
    "projects": "projects",
    "staff": "staff",
    "contacts": "clients",
    "inventory": "inventory",
    "documents": "documents",
}


def fail(message: str) -> None:
    print(f"FAIL: {message}")
    raise SystemExit(1)


def main() -> int:
    permissions_text = PERMISSIONS_FILE.read_text(encoding="utf-8")
    migration_text = MIGRATION_FILE.read_text(encoding="utf-8")

    matrix_match = re.search(r"const PERMISSIONS: PermissionMatrix = \{(.*?)^\}", permissions_text, re.S | re.M)
    if not matrix_match:
        fail("could not locate canonical PERMISSIONS matrix")

    matrix: dict[str, dict[str, set[str]]] = {}
    matrix_text = matrix_match.group(1)
    for role in ROLES:
        role_match = re.search(rf"^  {role}: \{{(.*?)^  \}},?", matrix_text, re.S | re.M)
        if not role_match:
            fail(f"canonical role {role!r} is missing")
        modules: dict[str, set[str]] = {}
        for module_match in re.finditer(r"(\w+):\s*\[([^\]]*)\]", role_match.group(1)):
            modules[module_match.group(1)] = set(re.findall(r"'([a-z_]+)'", module_match.group(2)))
        matrix[role] = modules

    sql_match = re.search(
        r"CREATE OR REPLACE FUNCTION public\.can_export_scoped_data\(\s*p_business_id uuid,\s*p_entity_type text\s*\).*?AS \$function\$(.*?)\$function\$;",
        migration_text,
        re.S,
    )
    if not sql_match:
        fail("could not locate two-argument can_export_scoped_data function")
    sql_body = sql_match.group(1)

    sql_allow: dict[str, set[str]] = {}
    for case_match in re.finditer(
        r"WHEN p_entity_type (?:=\s*'([a-z_]+)'|IN\s*\(([^)]*)\))\s+THEN a\.role\s*(?:=\s*'([a-z_]+)'|IN\s*\(([^)]*)\))",
        sql_body,
        re.I,
    ):
        entity_group = case_match.group(1)
        entity_list = case_match.group(2)
        role_single = case_match.group(3)
        role_list = case_match.group(4)
        entities = [entity_group] if entity_group else re.findall(r"'([a-z_]+)'", entity_list or "")
        roles = [role_single] if role_single else re.findall(r"'([a-z_]+)'", role_list or "")
        for entity in entities:
            if entity in sql_allow:
                fail(f"duplicate SQL authorization case for entity {entity!r}")
            sql_allow[entity] = set(roles)

    errors: list[str] = []
    for entity, module in ENTITY_MODULE.items():
        if entity not in sql_allow:
            errors.append(f"{entity}: no explicit SQL CASE entry")
            continue
        for role in ROLES:
            perms = matrix[role].get(module, set())
            expected = "export" in perms or "manage" in perms
            actual = role in sql_allow[entity]
            if expected != actual:
                errors.append(
                    f"{entity} -> {module}, role {role}: canonical canExport={expected}, SQL allows={actual}"
                )

    extra = sorted(set(sql_allow) - set(ENTITY_MODULE))
    if extra:
        errors.append("SQL authorizes entities without a canonical module mapping: " + ", ".join(extra))

    if errors:
        for error in errors:
            print(f"FAIL: {error}")
        return 1

    print(f"PASS: {len(ENTITY_MODULE)} export entity mappings match canonical canExport() across {len(ROLES)} roles ({len(ENTITY_MODULE) * len(ROLES)} role/entity cases).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
