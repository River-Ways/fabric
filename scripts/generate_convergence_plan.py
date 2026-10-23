#!/usr/bin/env python3
"""Generate a production-specific convergence plan from measured state.

The reviewed plan replays repository migration files in order. That cannot work
here: production's schema came from a different migration lineage, so a file
using CREATE TABLE IF NOT EXISTS silently skips its column definitions when the
table already exists. 940 columns across 124 tables are in that state.

This generator instead diffs production's ACTUAL state against the intended
state (the fresh database, where all 490 migrations apply in order) and emits
idempotent DDL that moves one to the other. Ordering is by dependency: columns
first (tables exist), then tables, then functions, then policies/triggers.

Output: .artifacts/convergence-recovery/plan/
"""
import os, re, subprocess, sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / ".artifacts" / "convergence-recovery" / "plan"
OUT.mkdir(parents=True, exist_ok=True)
BASE = "postgresql://postgres@127.0.0.1:5442"

def q(db, sql):
    r = subprocess.run(["psql", f"{BASE}/{db}", "-tAF|", "-c", sql],
                       capture_output=True, text=True)
    if r.returncode != 0:
        raise SystemExit(f"query failed on {db}: {r.stderr.strip()}")
    return [l for l in r.stdout.splitlines() if l.strip()]

# --- 0. extension prerequisites ----------------------------------------------
# reporting_structure.path is typed LTREE (023_company_home_blocks.sql:211) but
# production has no ltree extension, so the table cannot exist there. Anything
# that creates it needs ltree present first.
ext_needed = []
if q("avenize_fresh", "SELECT 1 FROM pg_extension WHERE extname='ltree'"):
    if not q("avenize_base", "SELECT 1 FROM pg_extension WHERE extname='ltree'"):
        ext_needed.append("ltree")
(OUT / "00_prereq_extensions.sql").write_text(
    "-- Convergence plan, stage 0: extension prerequisites.\n"
    "-- Production lacks these; objects downstream depend on them.\n\n"
    + "".join(f"CREATE EXTENSION IF NOT EXISTS {e};\n" for e in ext_needed))

# --- 1. missing columns on tables that exist ---------------------------------
# ADD COLUMN IF NOT EXISTS is idempotent, so a rerun after a partial apply is safe.
# The two states live in separate databases, so the diff is computed in Python
# rather than in SQL. Comparing within one database would compare it to itself.
live_cols = {tuple(r.split("|")[:2]) for r in q("avenize_base", """
SELECT table_name, column_name FROM information_schema.columns WHERE table_schema='public'
""")}
fresh_cols = q("avenize_fresh", """
SELECT c.table_name, c.column_name, c.data_type, c.udt_name, c.is_nullable,
       COALESCE(c.column_default,''), c.character_maximum_length, c.numeric_precision, c.numeric_scale
  FROM information_schema.columns c
 WHERE c.table_schema='public'
 ORDER BY c.table_name, c.ordinal_position
""")
# Base tables only: ADD COLUMN is invalid on a view, and a view's columns come
# from its definition, not from ALTER.
live_tbls = {t for t in q("avenize_base", "SELECT table_name FROM information_schema.tables WHERE table_schema='public' AND table_type='BASE TABLE'")}
fresh_basetbls = {t for t in q("avenize_fresh", "SELECT table_name FROM information_schema.tables WHERE table_schema='public' AND table_type='BASE TABLE'")}
cols = [c for c in (r.split("|") for r in fresh_cols)
        if (c[0], c[1]) not in live_cols and c[0] in live_tbls and c[0] in fresh_basetbls]

def coltype(r):
    dt, udt, cmax, nprec, nscale = r[2], r[3], r[6], r[7], r[8]
    if dt == "character varying": return f"varchar({cmax})" if cmax else "varchar"
    if dt == "character":         return f"char({cmax})"
    if dt == "numeric" and nprec: return f"numeric({nprec},{nscale})"
    if dt == "ARRAY":             return udt.lstrip("_") + "[]"
    return udt if dt == "USER-DEFINED" else dt

lines = ["-- Convergence plan, stage 1: columns missing on tables that exist.",
         "-- Generated from measured production state; idempotent (ADD COLUMN IF NOT EXISTS).",
         "-- Root cause: repo files use CREATE TABLE IF NOT EXISTS, so their column",
         "-- definitions are skipped when the table already exists from production's",
         "-- different migration lineage.",
         ""]
backfill_review = []
for r in cols:
    t, cn = r[0], r[1]
    typ = coltype(r)
    default = r[5]
    not_null = r[4] == "NO"
    d = f" DEFAULT {default}" if default else ""
    if not_null and not default:
        # Adding NOT NULL without a default fails on any table that already
        # holds rows. Dropping the constraint instead would leave the column
        # nullable where the contract says it is not -- a divergence the
        # schema-only rehearsal cannot detect. Apply it in three phases, and
        # record the backfill for review: a type-appropriate placeholder is not
        # necessarily a business-correct value.
        placeholder = {"uuid": "'00000000-0000-0000-0000-000000000000'",
                       "text": "''", "varchar": "''", "bpchar": "''",
                       "int2": "0", "int4": "0", "int8": "0",
                       "numeric": "0", "float4": "0", "float8": "0",
                       "bool": "false", "timestamp": "now()",
                       "timestamptz": "now()", "date": "now()",
                       "json": "'{}'::jsonb", "jsonb": "'{}'::jsonb"}.get(r[3], "''")
        lines.append(f"ALTER TABLE public.\"{t}\" ADD COLUMN IF NOT EXISTS \"{cn}\" {typ};")
        lines.append(f"UPDATE public.\"{t}\" SET \"{cn}\" = {placeholder} WHERE \"{cn}\" IS NULL;")
        lines.append(f"ALTER TABLE public.\"{t}\" ALTER COLUMN \"{cn}\" SET NOT NULL;")
        backfill_review.append((t, cn, typ, placeholder))
    else:
        lines.append(f"ALTER TABLE public.\"{t}\" ADD COLUMN IF NOT EXISTS \"{cn}\" {typ}{d}"
                     + (" NOT NULL;" if not_null else ";"))
(OUT / "01_add_columns.sql").write_text("\n".join(lines) + "\n")
(OUT / "01_backfill_review.txt").write_text(
    "Columns added as NOT NULL without a default. The constraint is applied in\n"
    "three phases, but the backfill value is a type-appropriate placeholder, not\n"
    "a business-correct one. Each needs review before a production apply.\n\n"
    + "\n".join(f"{t}.{c}\t{ty}\tplaceholder={ph}" for t, c, ty, ph in backfill_review) + "\n")

# --- 2. missing tables --------------------------------------------------------
missing_tbls = q("avenize_base", """
SELECT t.table_name FROM information_schema.tables t
 WHERE t.table_schema='public' AND t.table_type='BASE TABLE'
   AND NOT EXISTS (SELECT 1 FROM information_schema.tables f
                    WHERE f.table_schema='public' AND f.table_name=t.table_name)
""")
# pg_dump only the objects that are absent, so the DDL is exact rather than guessed.
fresh_tbls = {t for t in q("avenize_fresh", "SELECT table_name FROM information_schema.tables WHERE table_schema='public' AND table_type='BASE TABLE'")}
# Views and materialized views are absent for the same reason tables are, and a
# contract that names a view is not satisfied without it.
fresh_views = {t for t in q("avenize_fresh", "SELECT c.relname FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname='public' AND c.relkind IN ('v','m')")}
live_views = {t for t in q("avenize_base", "SELECT c.relname FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname='public' AND c.relkind IN ('v','m')")}
absent_tbls = sorted((fresh_tbls - live_tbls) | (fresh_views - live_views))
(OUT / "02_add_tables.list").write_text("\n".join(absent_tbls) + "\n")

# --- 3. missing functions -----------------------------------------------------
# Restrict to functions the repository actually defines. Extension internals
# (e.g. the ltree support functions that postgis/ltree install into public) are
# not application objects and must not be emitted into a convergence plan.
import json as _json
repo_fns = set()
for _p in sorted((ROOT / "supabase" / "migrations").glob("*.sql")):
    for _m in re.finditer(r"CREATE\s+(?:OR\s+REPLACE\s+)?FUNCTION\s+(?:public\.)?\"?([a-zA-Z0-9_]+)\"?",
                          _p.read_text(errors="replace"), re.I):
        repo_fns.add(_m.group(1).lower())
contract_fns = {o["name"].lower() for o in
                _json.loads((ROOT / "supabase" / "contract" / "production_contract.json").read_text())["objects"]
                if o["kind"] == "function"}
app_fns = repo_fns | contract_fns
absent_fns = sorted(n for n in
                    set(q("avenize_fresh", "SELECT DISTINCT proname FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='public'"))
                    - set(q("avenize_base", "SELECT DISTINCT proname FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='public'"))
                    if n.lower() in app_fns)
(OUT / "03_add_functions.list").write_text("\n".join(absent_fns) + "\n")

print(f"stage 0 prereqs  : {len(ext_needed)}  -> 00_prereq_extensions.sql ({ext_needed})")
print(f"stage 1 columns  : {len(cols)}  -> 01_add_columns.sql "
      f"({len(backfill_review)} need backfill review)")
print(f"stage 2 tables   : {len(absent_tbls)} -> 02_add_tables.list")
print(f"stage 3 functions: {len(absent_fns)} -> 03_add_functions.list")

# --- stage 2 DDL: absent tables, dumped exactly -------------------------------
# Generated with pg_dump rather than by hand so indexes, constraints, triggers
# and policies on the new tables come along and match the intended state.
tbl_args = []
for t in absent_tbls:
    tbl_args += ["-t", f"public.{t}"]
if tbl_args:
    r = subprocess.run(["pg_dump", f"{BASE}/avenize_fresh", "--schema-only", "--no-owner",
                        "--no-privileges", *tbl_args], capture_output=True, text=True)
    if r.returncode != 0:
        raise SystemExit(f"pg_dump for stage 2 failed: {r.stderr.strip()[:400]}")
    body = r.stdout
    # Make the dump rerunnable. A convergence operation that dies midway must be
    # restartable without manual cleanup, so every statement is made idempotent:
    # CREATE TABLE/INDEX gain IF NOT EXISTS, and TRIGGER/CONSTRAINT definitions
    # (which have no IF NOT EXISTS form) drop any prior object first.
    body = re.sub(r"^CREATE TABLE (?!IF NOT EXISTS)", "CREATE TABLE IF NOT EXISTS ", body, flags=re.M)
    body = re.sub(r"^CREATE (UNIQUE )?INDEX (?!IF NOT EXISTS)", lambda m: f"CREATE {m.group(1) or ''}INDEX IF NOT EXISTS ", body, flags=re.M)
    # Views have no IF NOT EXISTS form; CREATE OR REPLACE is the idempotent
    # equivalent and is safe because the view is being created, not altered.
    body = re.sub(r"^CREATE VIEW ", "CREATE OR REPLACE VIEW ", body, flags=re.M)
    body = re.sub(r"^CREATE MATERIALIZED VIEW ", "CREATE MATERIALIZED VIEW IF NOT EXISTS ", body, flags=re.M)
    # A trigger's target table appears in its own ON clause, so the drop must
    # restate it. Capturing the name alone would emit an invalid DROP.
    body = re.sub(r"^CREATE TRIGGER (\S+)([\s\S]*?\sON\s+(\S+))",
                  r"DROP TRIGGER IF EXISTS \1 ON \3;\nCREATE TRIGGER \1\2", body, flags=re.M)
    # Guard every constraint with an existence check instead of dropping first.
    # Dropping a PRIMARY KEY or UNIQUE constraint fails when a foreign key
    # depends on it, and on a re-run every such dependency is already in place.
    # A guarded ADD is idempotent without ever removing an object something
    # else relies on.
    def _guard_constraint(m):
        only, tbl, name, rest = m.group(1) or "", m.group(2), m.group(3), m.group(4)
        bare = tbl.split(".")[-1]
        return (f"DO $$ BEGIN\n"
                f"  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = '{name}'\n"
                f"                 AND conrelid = '{tbl}'::regclass) THEN\n"
                f"    ALTER TABLE {only}{tbl} ADD CONSTRAINT {name}{rest};\n"
                f"  END IF;\n"
                f"END $$;")
    body = re.sub(r"^ALTER TABLE (ONLY\s+)?(\S+)\s+ADD CONSTRAINT (\S+)([\s\S]*?);",
                  _guard_constraint, body, flags=re.M)

    # Policies have no IF NOT EXISTS form either, and a re-run hits them all.
    # Drop-then-create is safe here: nothing depends on a policy.
    # Policy names may be quoted and contain spaces, so the name is matched as a
    # quoted string or a bare token rather than as a non-space run.
    body = re.sub(r'^CREATE POLICY ("(?:[^"]|"")*"|\S+) ON (\S+)',
                  r"DROP POLICY IF EXISTS \1 ON \2;\nCREATE POLICY \1 ON \2", body, flags=re.M)
    (OUT / "02_add_tables.sql").write_text(
        "-- Convergence plan, stage 2: tables absent from production.\n"
        "-- Exact DDL from the intended state via pg_dump, made idempotent so an\n"
        "-- interrupted apply can be restarted safely.\n\n" + body)

# --- stage 3 DDL: absent functions, from pg_get_functiondef -------------------
# pg_get_functiondef is authoritative: it reproduces the signature, body,
# volatility, security definer/invoker and search_path exactly.
# Each function body is multi-line, so the whole psql output is taken as one
# blob per function. Splitting it into lines would separate a body from its own
# header and splice definitions together.
def _functiondefs(db, fn):
    r = subprocess.run(["psql", f"{BASE}/{db}", "-tA", "-c",
        f"""SELECT pg_get_functiondef(p.oid) || E'\\n;' FROM pg_proc p
              JOIN pg_namespace n ON n.oid=p.pronamespace
             WHERE n.nspname='public' AND p.proname='{fn}' ORDER BY p.oid"""],
        capture_output=True, text=True)
    if r.returncode != 0:
        raise SystemExit(f"functiondef query failed for {fn}: {r.stderr.strip()[:300]}")
    out = r.stdout.strip("\n")
    return [b for b in out.split("\n;") if b.strip()] and [x + "\n;" for x in out.split("\n;") if x.strip()] or []

fn_defs = []
for fn in absent_fns:
    fn_defs.extend(_functiondefs("avenize_fresh", fn))
# Order the definitions so a function that references another is emitted after
# it. Applying in name order fails: can_act_on_approval calls
# is_business_member, and plpgsql resolves that at CREATE time.
def _fn_name(ddl):
    m = re.search(r"FUNCTION\s+(?:public\.)?\"?([a-zA-Z0-9_]+)\"?", ddl, re.I)
    return (m.group(1).lower() if m else "")

def _refs(ddl, pool):
    body = ddl.split("AS $", 1)[-1].lower()
    return {n for n in pool if re.search(r"\b" + re.escape(n) + r"\s*\(", body)}

named = {}
for ddl in fn_defs:
    named.setdefault(_fn_name(ddl), []).append(ddl)
pool = set(named)
ordered, placed = [], set()
while len(placed) < len(pool):
    progressed = False
    for name in sorted(pool - placed):
        deps = _refs("\n".join(named[name]), pool - {name})
        if deps <= placed:
            ordered.extend(named[name]); placed.add(name); progressed = True
    if not progressed:
        # A dependency cycle among new functions. Emit the rest and let the
        # rehearsal report whether it matters, rather than silently dropping.
        for name in sorted(pool - placed):
            ordered.extend(named[name]); placed.add(name)
        break

(OUT / "03_add_functions.sql").write_text(
    "-- Convergence plan, stage 3: functions absent from production.\n"
    "-- Bodies from pg_get_functiondef on the intended state.\n"
    "-- Ordered so intra-plan dependencies exist before their callers.\n\n"
    + "\n".join(ordered) + "\n")
print(f"stage 2 DDL written: {(OUT/'02_add_tables.sql').stat().st_size} bytes")
print(f"stage 3 DDL written: {(OUT/'03_add_functions.sql').stat().st_size} bytes")
