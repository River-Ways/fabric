#!/usr/bin/env python3
"""Read-only preflight for the Support Command Centre migration.

Compares the migration's expected dependencies against the ACTUAL database,
not against migration history. It never writes: every statement runs inside
`BEGIN READ ONLY`.

Usage:
  SUPABASE_DB_URL=postgres://... python3 scripts/preflight_support_live.py

Exit 0 = ready to apply; exit 1 = a blocking mismatch was found.
"""
from __future__ import annotations

import os
import re
import subprocess
import sys
from urllib.parse import parse_qsl, unquote, urlsplit

URL = os.environ.get("SUPABASE_DB_URL", "").strip()

EXPECTED_COLUMNS = {
    "tickets": {
        "id": "uuid",
        "business_id": "uuid",
        "subject": "text",
        "description": "text",
        "status": "text",
        "priority": "text",
        "category": "text",
        "source": "text",
        "customer_name": "text",
        "customer_email": "text",
        "customer_id": "uuid",
        "assignee_id": "uuid",
        "first_response_at": "timestamp with time zone",
        "resolved_at": "timestamp with time zone",
        "satisfaction_rating": "integer",
        "created_at": "timestamp with time zone",
        "updated_at": "timestamp with time zone",
        "created_by": "uuid",
        "ticket_number": "text",
    },
    "contacts": {"id": "uuid", "business_id": "uuid", "name": "text", "email": "text"},
    "deals": {"id": "uuid", "business_id": "uuid"},
    "invoices": {"id": "uuid", "business_id": "uuid"},
    "projects": {"id": "uuid", "business_id": "uuid"},
    "chat_conversations": {"id": "uuid", "business_id": "uuid"},
    "kb_pages": {
        "id": "uuid", "title": "text", "slug": "text", "content": "jsonb",
        "space_id": "uuid", "is_published": "boolean", "is_archived": "boolean",
        "view_count": "integer",
    },
    "kb_spaces": {"id": "uuid", "business_id": "uuid", "name": "text"},
    "staff": {
        "id": "uuid", "business_id": "uuid", "user_id": "uuid", "role": "text",
        "active": "boolean", "name": "text", "full_name": "text", "email": "text",
    },
    "notifications": {
        "id": "uuid", "business_id": "uuid", "user_id": "uuid", "title": "text",
        "message": "text", "type": "text", "category": "text", "link": "text",
    },
    "tasks": {
        "id": "uuid", "business_id": "uuid", "title": "text", "description": "text",
        "assignee_id": "uuid", "priority": "text", "status": "text",
        "due_date": "timestamp with time zone", "created_by": "uuid",
    },
    "entity_relationships": {
        "business_id": "uuid", "source_type": "text", "source_id": "uuid",
        "relationship": "text", "target_type": "text", "target_id": "uuid",
        "origin": "text", "confidence": "numeric", "metadata": "jsonb",
    },
}

EVENT_ARGS = {
    "p_business_id": "uuid",
    "p_event_type": "text",
    "p_entity_type": "text",
    "p_entity_id": "uuid",
    "p_payload": "jsonb",
    "p_source": "text",
    "p_actor_id": "uuid",
}

results: list[tuple[str, str, str]] = []
notes: list[str] = []


def build_psql_env(database_url: str) -> dict[str, str]:
    """Translate a PostgreSQL URI to libpq environment variables.

    Keep the password out of psql argv/process listings. Credentials are passed
    only through the child process environment, never echoed or logged.
    """
    parsed = urlsplit(database_url)
    if parsed.scheme not in {"postgres", "postgresql"} or not parsed.hostname:
        raise ValueError("SUPABASE_DB_URL must be a PostgreSQL connection URL")

    database = unquote(parsed.path.lstrip("/"))
    if not database:
        raise ValueError("SUPABASE_DB_URL must include a database name")

    env = os.environ.copy()
    env["PGHOST"] = parsed.hostname
    env["PGPORT"] = str(parsed.port or 5432)
    env["PGDATABASE"] = database
    if parsed.username is not None:
        env["PGUSER"] = unquote(parsed.username)
    if parsed.password is not None:
        env["PGPASSWORD"] = unquote(parsed.password)

    # Preserve common libpq connection options without putting the URI on the
    # command line. Supabase URLs commonly specify sslmode=require.
    option_env = {
        "sslmode": "PGSSLMODE",
        "sslrootcert": "PGSSLROOTCERT",
        "sslcert": "PGSSLCERT",
        "sslkey": "PGSSLKEY",
        "connect_timeout": "PGCONNECT_TIMEOUT",
        "application_name": "PGAPPNAME",
        "options": "PGOPTIONS",
        "target_session_attrs": "PGTARGETSESSIONATTRS",
    }
    options = dict(parse_qsl(parsed.query, keep_blank_values=True))
    for key, env_key in option_env.items():
        value = options.get(key)
        if value:
            env[env_key] = value
    return env


def run(sql: str) -> list[list[str]]:
    script = "BEGIN READ ONLY;\\n" + sql + "\\nCOMMIT;\\n"
    proc = subprocess.run(
        ["psql", "-X", "-q", "-A", "-t", "-F", "\\t", "-v", "ON_ERROR_STOP=1"],
        input=script,
        text=True,
        capture_output=True,
        env=build_psql_env(URL),
    )
    if proc.returncode != 0:
        raise RuntimeError(proc.stderr.strip() or "psql failed")
    return [line.split("\\t") for line in proc.stdout.splitlines() if line.strip()]

def check(name: str, ok: bool, detail: str = "") -> None:
    results.append((name, "PASS" if ok else "FAIL", detail))


def main() -> int:
    if not URL:
        print("FAIL: SUPABASE_DB_URL is not set", file=sys.stderr)
        return 2

    try:
        # 1. First apply: no support object may already exist.
        rows = run(
            "SELECT count(*) FROM ("
            " SELECT 1 FROM information_schema.tables"
            "  WHERE table_schema='public' AND table_name LIKE 'support\\_%' ESCAPE '\\'"
            " UNION ALL"
            " SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace"
            "  WHERE n.nspname='public' AND p.proname LIKE 'support\\_%' ESCAPE '\\'"
            ") x;"
        )
        count = int(rows[0][0])
        check("support objects absent (first apply)", count == 0, f"found {count}")

        # 2. Required tables/columns/types.
        for table, expected in EXPECTED_COLUMNS.items():
            rows = run(
                "SELECT column_name, data_type FROM information_schema.columns"
                f" WHERE table_schema='public' AND table_name='{table}';"
            )
            actual = {r[0]: r[1] for r in rows if len(r) >= 2}
            missing = [c for c in expected if c not in actual]
            wrong = [c for c, t in expected.items() if c in actual and actual[c] != t]
            check(
                f"{table}: columns",
                not missing and not wrong,
                f"missing={missing} wrong_type={wrong}" if (missing or wrong) else "ok",
            )

        # 3. The legacy enum CHECKs the migration is designed to replace.
        rows = run(
            "SELECT con.conname FROM pg_constraint con"
            " WHERE con.conrelid='public.tickets'::regclass AND con.contype='c'"
            "   AND EXISTS (SELECT 1 FROM pg_attribute a"
            "     WHERE a.attrelid=con.conrelid AND a.attnum=ANY(con.conkey)"
            "       AND a.attname IN ('status','priority'))"
            "   AND (pg_get_constraintdef(con.oid) ILIKE '%''open''%'"
            "     OR pg_get_constraintdef(con.oid) ILIKE '%''in_progress''%'"
            "     OR pg_get_constraintdef(con.oid) ILIKE '%''low''%'"
            "     OR pg_get_constraintdef(con.oid) ILIKE '%''medium''%')"
            " ORDER BY con.conname;"
        )
        names = [r[0] for r in rows]
        check(
            "tickets legacy status/priority checks identified",
            names == ["tickets_priority_check", "tickets_status_check"],
            f"matched {names}",
        )

        # 4. The source CHECK stays and already allows the UI values.
        rows = run(
            "SELECT pg_get_constraintdef(oid) FROM pg_constraint"
            " WHERE conrelid='public.tickets'::regclass AND conname='tickets_source_check';"
        )
        definition = rows[0][0] if rows else ""
        allowed = all(v in definition for v in ("in_app", "email", "chat", "phone", "social"))
        check("tickets source check allows UI values", allowed, definition[:160])

        # 5. Event bus signature and argument names used by support_emit_event.
        rows = run(
            "SELECT pg_get_function_arguments(p.oid) FROM pg_proc p"
            " JOIN pg_namespace n ON n.oid=p.pronamespace"
            " WHERE n.nspname='public' AND p.proname='emit_business_event';"
        )
        args = rows[0][0] if rows else ""
        missing_args = [a for a in EVENT_ARGS if f"{a} " not in args]
        check("emit_business_event has the named args", not missing_args,
              f"missing={missing_args}" if missing_args else "ok")

        # 6. Graph origin vocabulary includes 'explicit'.
        rows = run(
            "SELECT pg_get_constraintdef(oid) FROM pg_constraint"
            " WHERE conrelid='public.entity_relationships'::regclass"
            "   AND conname='entity_relationships_origin_check';"
        )
        origin = rows[0][0] if rows else ""
        check("entity_relationships origin allows explicit", "'explicit'" in origin, origin[:160])

        # 7. Knowledge scoping: pages are scoped through their space.
        rows = run(
            "SELECT table_name, column_name FROM information_schema.columns"
            " WHERE table_schema='public' AND table_name IN ('kb_pages','kb_spaces')"
            "   AND column_name='business_id';"
        )
        kb = {(r[0], r[1]) for r in rows}
        check(
            "knowledge scoped via kb_spaces.business_id",
            ("kb_spaces", "business_id") in kb and ("kb_pages", "business_id") not in kb,
            f"business_id columns={sorted(kb)}",
        )

        # 8. Task CHECKs accept the values the support RPC writes.
        rows = run(
            "SELECT pg_get_constraintdef(oid) FROM pg_constraint"
            " WHERE conrelid='public.tasks'::regclass"
            "   AND conname IN ('tasks_status_check','tasks_priority_check');"
        )
        task_defs = " ".join(r[0] for r in rows)
        check("tasks accept todo + medium", "'todo'" in task_defs and "'medium'" in task_defs,
              task_defs[:160])

        # 9. Staff lifecycle column used by the assignment guard.
        rows = run(
            "SELECT column_name FROM information_schema.columns"
            " WHERE table_schema='public' AND table_name='staff' AND column_name='active';"
        )
        check("staff.active exists", bool(rows), "ok" if rows else "missing")

        # 10. Number sequence is not already present.
        rows = run(
            "SELECT count(*) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace"
            " WHERE n.nspname='public' AND c.relname='support_case_number_seq';"
        )
        check("support number sequence absent", int(rows[0][0]) == 0, f"found {rows[0][0]}")

        # 11. The migration must match the live knowledge shape: pages are
        # scoped through their space because kb_pages has no business_id.
        migration_path = os.path.join(
            os.path.dirname(os.path.abspath(__file__)), "..", "supabase", "migrations",
            "20261202140000_support_command_centre.sql",
        )
        with open(migration_path, encoding="utf-8") as handle:
            migration = handle.read()
        kb_ok = bool(
            re.search(
                r"FROM kb_pages p\s+JOIN kb_spaces ks ON ks\.id = p\.space_id\s+"
                r"WHERE ks\.business_id = v_case\.business_id",
                migration,
            )
            and re.search(
                r"FROM kb_pages p\s+JOIN kb_spaces ks ON ks\.id = p\.space_id\s+"
                r"WHERE p\.id = v_page_id AND ks\.business_id = v_case\.business_id",
                migration,
            )
        )
        check("migration scopes kb_pages through kb_spaces", kb_ok,
              "ok" if kb_ok else "kb_pages.business_id reference found")

        # 12. The legacy customer_id column must stay mirrored to contact_id.
        mirror_ok = (
            "contact_id, customer_id" in migration
            and "customer_id = COALESCE(p_contact_id, customer_id)" in migration
        )
        check("migration mirrors contact_id into customer_id", mirror_ok,
              "ok" if mirror_ok else "customer_id mirror missing")

        # 13. The closure must not re-grant the global ticket stats RPC that
        # 20260902094500 removed from authenticated.
        rows = run(
            "SELECT has_function_privilege('authenticated', p.oid, 'EXECUTE')::text"
            " FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace"
            " WHERE n.nspname = 'public' AND p.proname = 'get_ticket_stats';"
        )
        stats_ok = bool(rows) and rows[0][0] == "false"
        check("authenticated cannot execute global get_ticket_stats", stats_ok,
              "ok" if stats_ok else "authenticated still has EXECUTE")

        # 14. log_ticket_activity accepts an arbitrary ticket id. The migration
        # revokes it from authenticated; report the pre-apply state as a note,
        # not a failure, because the migration is what closes it.
        rows = run(
            "SELECT has_function_privilege('authenticated', p.oid, 'EXECUTE')::text"
            " FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace"
            " WHERE n.nspname = 'public' AND p.proname = 'log_ticket_activity';"
        )
        if rows and rows[0][0] == "true":
            notes.append(
                "log_ticket_activity is currently executable by authenticated; "
                "the migration revokes it (pre-existing cross-tenant write vector)."
            )

    except Exception as exc:  # noqa: BLE001 - preflight must report, not crash
        print(f"FAIL: preflight could not complete: {exc}", file=sys.stderr)
        return 2

    width = max(len(n) for n, _, _ in results) + 2
    for name, verdict, detail in results:
        print(f"{name:<{width}} {verdict}  {detail}")

    if notes:
        print()
        for note in notes:
            print(f"NOTE: {note}")

    failed = [r for r in results if r[1] == "FAIL"]
    if failed:
        print(f"\nSUPPORT LIVE PREFLIGHT: NOT READY ({len(failed)} blocking mismatch(es))")
        return 1
    print("\nSUPPORT LIVE PREFLIGHT: READY TO APPLY")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
