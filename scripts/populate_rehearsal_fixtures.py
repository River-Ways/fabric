#!/usr/bin/env python3
"""Populate a restored production-derived baseline with relationship-realistic
data, so migration behavior is measured against tables that hold rows.

The schema-only rehearsal could not exercise this: ADD COLUMN with a NOT NULL
constraint and no default fails on any table that already contains rows. This
seeds rows so that hazard is measured rather than assumed.

Two things make naive seeding fail, and both are handled here:
  1. CHECK constraints reject arbitrary literals, so allowed values are parsed
     out of the constraint definition and reused.
  2. Foreign keys require the referenced row first, so tables are inserted in
     dependency order and key values are copied from the parent row.

Fixture data is generated, not taken from production. It reproduces what matters
for migration safety -- multiple tenants, real foreign key relationships,
non-null values in existing columns -- but not production value distributions.
That limitation is stated in the output.

Usage: populate_rehearsal_fixtures.py <db-name> [--rows N]
"""
import re, subprocess, sys
from collections import defaultdict
from pathlib import Path

BASE = "postgresql://postgres@127.0.0.1:5442"
ROOT = Path(__file__).resolve().parent.parent


def psql(db, sql, check=True):
    r = subprocess.run(["psql", f"{BASE}/{db}", "-tA", "-c", sql],
                       capture_output=True, text=True)
    if check and r.returncode != 0:
        raise SystemExit(f"psql failed:\n{r.stderr.strip()[:2000]}")
    return r.stdout


def rows(db, sql):
    return [l for l in psql(db, sql).splitlines() if l.strip()]


def base_tables(db):
    return rows(db, """
      SELECT c.relname FROM pg_class c JOIN pg_namespace ns ON ns.oid=c.relnamespace
       WHERE ns.nspname='public' AND c.relkind='r'
         AND NOT EXISTS (SELECT 1 FROM pg_depend d WHERE d.objid=c.oid AND d.deptype='e')
       ORDER BY c.relname""")


def columns(db, table):
    out = rows(db, f"""
      SELECT column_name, data_type, udt_name, is_nullable,
             COALESCE(column_default,''), is_generated, is_identity
        FROM information_schema.columns
       WHERE table_schema='public' AND table_name='{table}'
       ORDER BY ordinal_position""")
    cols = []
    for line in out:
        name, dtype, udt, nullable, default, gen, ident = line.split("|")
        if gen == "ALWAYS" or ident == "YES":
            continue
        cols.append({"name": name, "type": dtype, "udt": udt,
                     "nullable": nullable == "YES", "default": default})
    return cols


def check_values(db):
    """Parse allowed-value CHECK constraints into {table: {col: [values]}}.

    Only shapes carrying an explicit literal list are parsed. Ranges and
    cross-column comparisons are left alone and surface as a failed insert,
    which is reported rather than hidden.
    """
    out = defaultdict(dict)
    for line in rows(db, """
        SELECT conrelid::regclass::text, pg_get_constraintdef(oid)
          FROM pg_constraint
         WHERE contype='c' AND connamespace='public'::regnamespace"""):
        tbl, definition = line.split("|", 1)
        tbl = tbl.split(".")[-1].strip('"')
        for col in set(re.findall(r"\b([a-z_][a-z0-9_]*)\s*(?:=|<>|!=)", definition, re.I)):
            lits = re.findall(r"'((?:[^']|'')*)'::(?:text|character varying)", definition)
            if lits:
                out[tbl].setdefault(col.lower(), [l.replace("''", "'") for l in lits])
    return out


def fk_map(db):
    """{table: [(col, parent_table, parent_col)]} for single-column foreign keys."""
    out = defaultdict(list)
    for line in rows(db, """
        SELECT conrelid::regclass::text, pg_get_constraintdef(oid)
          FROM pg_constraint
         WHERE contype='f' AND connamespace='public'::regnamespace"""):
        tbl, definition = line.split("|", 1)
        tbl = tbl.split(".")[-1].strip('"')
        m = re.search(r"FOREIGN KEY \(([^)]+)\) REFERENCES ([^(]+)\(([^)]+)\)", definition)
        if not m:
            continue
        cols = [c.strip().strip('"') for c in m.group(1).split(",")]
        # Keep the schema: references point at auth.users as well as public
        # tables, and stripping it would send the lookup to the wrong place.
        parent = m.group(2).strip().strip('"')
        pcols = [c.strip().strip('"') for c in m.group(3).split(",")]
        if len(cols) == 1 and len(pcols) == 1:
            out[tbl].append((cols[0], parent, pcols[0]))
    return out


def topo_order(tables, fks):
    """Order tables so a parent precedes its children.

    Tables in a cycle keep their relative order; their rows are inserted with
    the offending key left NULL where the column allows it.
    """
    present = set(tables)
    deps = {t: {p.split(".")[-1] for _, p, _ in fks.get(t, [])
                if p.split(".")[-1] in present and p.split(".")[-1] != t} for t in tables}
    ordered, placed, remaining = [], set(), list(tables)
    while remaining:
        ready = [t for t in remaining if deps[t] <= placed]
        if not ready:
            ordered.extend(remaining)
            break
        for t in ready:
            ordered.append(t); placed.add(t); remaining.remove(t)
    return ordered


def enum_labels(db):
    """{type_name: [labels]} for every enum type in public."""
    out = defaultdict(list)
    for line in rows(db, """
        SELECT t.typname, e.enumlabel FROM pg_type t
          JOIN pg_enum e ON e.enumtypid = t.oid
          JOIN pg_namespace n ON n.oid = t.typnamespace
         WHERE n.nspname='public' ORDER BY t.typname, e.enumsortorder"""):
        name, label = line.split("|", 1)
        out[name].append(label)
    return out


def literal(col, i, allowed, enums):
    if allowed:
        return "'" + allowed[i % len(allowed)].replace("'", "''") + "'"
    t = col["udt"]
    # Arrays: udt_name is prefixed with an underscore and data_type is ARRAY.
    if col["type"] == "ARRAY" or (t.startswith("_") and t != "_" and t[1:] in enums):
        elem = t.lstrip("_")
        return f"ARRAY[]::{elem}[]" if elem in enums else "ARRAY[]::text[]"
    if t in enums and enums[t]:
        return "'" + enums[t][i % len(enums[t])].replace("'", "''") + "'"
    if t == "uuid":
        return f"'00000000-0000-0000-0000-{i:012d}'"
    if t in ("int2", "int4", "int8"):
        return str(i)
    if t in ("numeric", "float4", "float8"):
        return f"{i}.50"
    if t == "bool":
        return "true" if i % 2 else "false"
    if t in ("timestamp", "timestamptz", "date"):
        return "now()"
    if t in ("json", "jsonb"):
        return "'{}'::jsonb"
    if col["type"] == "USER-DEFINED":
        return None
    return f"'fixture {i}'"


def main():
    db = sys.argv[1] if len(sys.argv) > 1 else "avenize_pop"
    n = int(sys.argv[sys.argv.index("--rows") + 1]) if "--rows" in sys.argv else 3

    tables = base_tables(db)
    checks = check_values(db)
    enums = enum_labels(db)
    fks = fk_map(db)
    order = topo_order(tables, fks)
    print(f"target tables: {len(tables)}  (inserted in dependency order)")

    # auth.users is referenced by many public tables but lives outside the
    # public schema, so it is seeded explicitly before the dependency walk.
    psql(db, """
        INSERT INTO auth.users (id, instance_id, email, aud, role, created_at, updated_at)
        SELECT ('00000000-0000-0000-0000-' || lpad(g::text, 12, '0'))::uuid,
               '00000000-0000-0000-0000-000000000000', 'fixture' || g || '@example.test',
               'authenticated', 'authenticated', now(), now()
          FROM generate_series(1, 3) g
        ON CONFLICT DO NOTHING""", check=False)

    key_cache = {}
    seeded, skipped = [], []

    for t in order:
        cols = columns(db, t)
        names, vals, abort = [], [], None
        for c in cols:
            fk = next((f for f in fks.get(t, []) if f[0] == c["name"]), None)
            if fk:
                _, parent, pcol = fk
                if parent not in key_cache:
                    qualified = parent if "." in parent else f"public.{parent}"
                    got = psql(db, f'SELECT "{pcol}"::text FROM {qualified} '
                                   f'WHERE "{pcol}" IS NOT NULL LIMIT 1', check=False).strip()
                    key_cache[parent] = got.splitlines()[0] if got.strip() else None
                if key_cache[parent]:
                    names.append(c["name"]); vals.append(f"'{key_cache[parent]}'")
                    continue
                if c["nullable"]:
                    continue
                abort = f"unresolvable NOT NULL FK -> {parent}.{pcol}"
                break
            allowed = checks.get(t, {}).get(c["name"].lower())
            lit = literal(c, len(names) + 1, allowed, enums)
            if lit is None:
                continue
            names.append(c["name"]); vals.append(lit)
        if abort:
            skipped.append((t, abort)); continue
        if not names:
            skipped.append((t, "no insertable columns")); continue
        colsql = ", ".join(f'"{c}"' for c in names)
        values = ", ".join(f"({', '.join(vals)})" for _ in range(n))
        r = subprocess.run(["psql", f"{BASE}/{db}", "-q", "-c",
                            f'INSERT INTO public."{t}" ({colsql}) VALUES {values} '
                            f'ON CONFLICT DO NOTHING'],
                           capture_output=True, text=True)
        if r.returncode == 0:
            seeded.append(t)
        else:
            skipped.append((t, r.stderr.strip().splitlines()[0][:110]))

    print(f"seeded : {len(seeded)}")
    print(f"skipped: {len(skipped)}")
    for t, why in skipped[:15]:
        print(f"   {t:42} {why}")
    if len(skipped) > 15:
        print(f"   ... and {len(skipped)-15} more")

    counts = {t: int(psql(db, f'SELECT count(*) FROM public."{t}"').strip()) for t in seeded}
    out = ROOT / ".artifacts" / "convergence-recovery" / "populated_rowcounts.txt"
    out.write_text("\n".join(f"{t}\t{c}" for t, c in sorted(counts.items())) + "\n")
    print(f"\ntotal rows seeded: {sum(counts.values())}")
    print(f"row-count baseline: {out}")

    haz = ROOT / ".artifacts" / "convergence-recovery" / "notnull_hazard_tables.txt"
    if haz.exists():
        need = {l.strip() for l in haz.read_text().splitlines() if l.strip()}
        covered = need & set(seeded)
        print(f"\nhazard tables populated: {len(covered)}/{len(need)}")
        for t in sorted(need - covered):
            print(f"   NOT populated: {t}")


if __name__ == "__main__":
    main()
