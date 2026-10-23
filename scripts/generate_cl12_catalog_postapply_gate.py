#!/usr/bin/env python3
"""Emit fail-closed PG17 catalog assertions for confirmed MISSING contract objects.

This script GENERATES SQL. It does not connect to a database or execute SQL.
Run generated SQL only on an isolated, populated, production-shaped PG17 clone
AFTER proposed migrations have been applied. It does not prove tenant isolation,
GRANT parity, function body/SECURITY DEFINER correctness, data or recovery.

Usage:
 python3 scripts/generate_cl12_catalog_postapply_gate.py \
   --verification /secure/live-verification.json \
   --contract supabase/contract/production_contract.json \
   --project-ref kgsgqvatyleetyquffya \
   --output /secure/pg17-catalog-postapply.sql

The contract records pg_get_function_identity_arguments-style signatures.
Fail rather than normalizing SQL type aliases/named parameters by guess: if a
legacy contract uses 'int4' and the catalog renders 'integer', reconcile the
manifest explicitly or add a separately reviewed normalization rule.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import re
import sys
from pathlib import Path

PROJECT = "kgsgqvatyleetyquffya"
VALID_NAME = re.compile(r"^[a-z_][a-z_0-9]*$")


def sqlq(value: str) -> str:
    return "'" + value.replace("'", "''") + "'"


def generate(report: dict, contract: dict, project_ref: str) -> str:
    if project_ref != PROJECT:
        raise ValueError("wrong Avenize project")
    if report.get("target") not in (
        f"https://{project_ref}.supabase.co",
        f"https://{project_ref}.supabase.co/",
    ):
        raise ValueError("live verification target does not exactly match Avenize")
    missing = report.get("missing")
    if not isinstance(missing, list) or not missing:
        raise ValueError("no verified MISSING identities")
    if not isinstance(report.get("summary"), dict) or report["summary"].get("missing") != len(missing):
        raise ValueError("live probe MISSING count differs from identities")
    objects = contract.get("objects")
    if not isinstance(objects, list):
        raise ValueError("invalid canonical contract")
    index: dict[tuple[str, str], dict] = {}
    for obj in objects:
        if not isinstance(obj, dict):
            raise ValueError("invalid contract entry")
        identity = (obj.get("kind"), obj.get("name"))
        if identity in index:
            raise ValueError(f"duplicate contract object: {identity!r}")
        index[identity] = obj

    rows: list[tuple[str, str, str]] = []
    seen: set[tuple[str, str]] = set()
    for obj in missing:
        if not isinstance(obj, dict):
            raise ValueError("non-object in missing identity list")
        kind, name = obj.get("kind"), obj.get("name")
        identity = (kind, name)
        if kind not in {"table", "view", "function"} or not isinstance(name, str) or not VALID_NAME.fullmatch(name):
            raise ValueError(f"unsupported kind/name: {identity!r}")
        if identity in seen:
            raise ValueError(f"duplicate MISSING object: {identity!r}")
        seen.add(identity)
        expected = index.get(identity)
        if not expected:
            raise ValueError(f"missing from canonical contract: {identity!r}")
        if kind == "function":
            signatures = expected.get("signatures")
            if not isinstance(signatures, list) or not signatures or any(not isinstance(x, str) for x in signatures):
                raise ValueError(f"function has no verified argument signatures: {name}")
            if len(signatures) != len(set(signatures)):
                raise ValueError(f"duplicate function signature: {name}")
            for signature in signatures:
                rows.append((kind, name, signature))
        else:
            rows.append((kind, name, ""))
    assert rows
    sql = [
        "-- GENERATED from verified confirmed MISSING objects + canonical contract.",
        "-- PG17 ISOLATED REPLICA ONLY, POST-APPLY; not production or an approval.",
        "-- Function signature matching includes named argument identifiers.",
        "-- Any unexpected overload, missing policy/ACL or RLS drift requires separate review.",
        "\\set ON_ERROR_STOP on",
        "DO $cl12_catalog$",
        "DECLARE obj record;",
        "        n_matches integer;",
        "        total_found integer;",
        "BEGIN",
        "  FOR obj IN",
        "    SELECT kind, name, identity_args FROM (VALUES",
    ]
    sql.extend([
        f"      ({sqlq(kind)}, {sqlq(name)}, {sqlq(signature)})"
        + ("," if i < len(rows) - 1 else "")
        for i, (kind, name, signature) in enumerate(sorted(rows))
    ])
    sql.extend([
        "    ) AS t(kind,name,identity_args)",
        "  LOOP",
        "    IF obj.kind = 'function' THEN",
        "      SELECT count(*) INTO n_matches",
        "      FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace",
        "      WHERE n.nspname='public' AND p.proname=obj.name",
        "        AND pg_get_function_identity_arguments(p.oid)=obj.identity_args;",
        "      IF n_matches <> 1 THEN",
        "        RAISE EXCEPTION 'CL-12 missing/excess function signature public.%(%) (matches=%)',",
        "          obj.name,obj.identity_args,n_matches;",
        "      END IF;",
        "    ELSE",
        "      SELECT count(*) INTO n_matches FROM pg_class c",
        "      JOIN pg_namespace n ON n.oid=c.relnamespace",
        "      WHERE n.nspname='public' AND c.relname=obj.name",
        "        AND c.relkind=CASE WHEN obj.kind='table' THEN 'r' ELSE 'v' END;",
        "      IF n_matches <> 1 THEN",
        "        RAISE EXCEPTION 'CL-12 missing/wrong type public.% kind %',obj.name,obj.kind;",
        "      END IF;",
        "      -- Existence is NOT evidence the table is accessible or safely isolated.",
        "      IF obj.kind='table' AND NOT (SELECT c.relrowsecurity",
        "          FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace",
        "          WHERE n.nspname='public' AND c.relname=obj.name) THEN",
        "        RAISE EXCEPTION 'CL-12 required table public.% has RLS disabled',obj.name;",
        "      END IF;",
        "    END IF;",
        "  END LOOP;",
        "  RAISE NOTICE 'CL-12 identity/signature catalog gate passed. ACL/behavior still unverified.';",
        "END $cl12_catalog$;",
    ])
    # A correct signature must not coexist with a previously unreviewed extra
    # overload. CREATE OR REPLACE with changed arg types can add a new one.
    func_names = sorted({name for kind, name, _ in rows if kind == "function"})
    if func_names:
        sql[-2:-2] = [
            "  FOR obj IN",
            "    SELECT name, count(*) AS expected_count FROM (VALUES",
            *[
                "      (" + sqlq(name) + ")" + ("," if i < len(func_names) - 1 else "")
                for i, name in enumerate(func_names)
            ],
            "    ) AS f(name)",
            "    JOIN (VALUES",
            *[
                "      (" + sqlq(name) + ", " + sqlq(sig) + ")" +
                ("," if i < len([(k, n, a) for k, n, a in rows if k == "function"]) - 1 else "")
                for i, (_, name, sig) in enumerate(
                    [(k, n, a) for k, n, a in sorted(rows) if k == "function"]
                )
            ],
            "    ) AS expected(name, identity_args) USING (name)",
            "    GROUP BY name",
            "  LOOP",
            "    SELECT count(*) INTO total_found",
            "      FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace",
            "      WHERE n.nspname='public' AND p.proname=obj.name;",
            "    IF total_found <> obj.expected_count THEN",
            "      RAISE EXCEPTION 'CL-12 extra/missing public.% function overload (expected %, got %)',",
            "        obj.name,obj.expected_count,total_found;",
            "    END IF;",
            "  END LOOP;",
        ]
    return "\n".join(sql) + "\n"


def main() -> int:
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--verification", required=True, type=Path)
    p.add_argument("--contract", required=True, type=Path)
    p.add_argument("--project-ref", required=True)
    p.add_argument("--source-commit", required=True)
    p.add_argument("--verification-sha256", required=True)
    p.add_argument("--contract-sha256", required=True)
    p.add_argument("--output", required=True, type=Path)
    args = p.parse_args()
    try:
        if not re.fullmatch(r"[0-9a-f]{40}", args.source_commit):
            raise ValueError("source commit must be an exact 40-hex SHA")
        for label, path, expected in (
            ("verification", args.verification, args.verification_sha256),
            ("contract", args.contract, args.contract_sha256),
        ):
            if not re.fullmatch(r"[0-9a-f]{64}", expected):
                raise ValueError(f"{label} expected SHA-256 must be 64 lowercase hex")
            actual = hashlib.sha256(path.read_bytes()).hexdigest()
            if actual != expected:
                raise ValueError(f"{label} SHA-256 mismatch, expected {expected}, got {actual}")
        report = json.loads(args.verification.read_text(encoding="utf-8"))
        contract = json.loads(args.contract.read_text(encoding="utf-8"))
        source = (
            f"-- Pinned source commit: {args.source_commit}\n"
            f"-- Live verification SHA-256: {args.verification_sha256}\n"
            f"-- Canonical contract SHA-256: {args.contract_sha256}\n"
            + generate(report, contract, args.project_ref)
        )
        if args.output.resolve() in (args.verification.resolve(), args.contract.resolve()):
            raise ValueError("refusing to overwrite an input artifact")
        args.output.parent.mkdir(parents=True, exist_ok=True)
        args.output.write_text(source, encoding="utf-8")
        print(f"Generated {args.output}; post-apply replica SQL only (NOT EXECUTED)")
        return 0
    except (ValueError, OSError, json.JSONDecodeError) as e:
        print(f"BLOCKED: cannot produce catalog gate: {e}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
