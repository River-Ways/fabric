#!/usr/bin/env bash
# Static (no-database) analysis of the migration chain and the approved set.
# Read-only: never writes to the tree, never edits a migration.
set -u
cd "$(dirname "$0")/.."

echo "== chain length =="
ls supabase/migrations/*.sql | wc -l

echo
echo "== independent sha256 recompute of the approved reviewed set =="
python3 - <<'PY'
import hashlib, json, pathlib, sys
root = pathlib.Path('.')
appr = json.loads((root / 'supabase/contract/convergence_plan.approved.json').read_text())
plan = json.loads((root / 'supabase/contract/convergence_plan.json').read_text())
approved = appr['reviewed_apply_set']
reviewed = plan.get('reviewed_apply_set')
print(f"approved entries: {len(approved)}  reviewed entries: {len(reviewed)}")
print(f"order-identical: {approved == reviewed}")
mismatch = 0
for name in approved:
    p = root / 'supabase/migrations' / name
    if not p.exists():
        print(f"MISSING FILE: {name}"); mismatch += 1; continue
    got = hashlib.sha256(p.read_bytes()).hexdigest()
    want = appr['migration_sha256'].get(name)
    state = 'match' if got == want else 'MISMATCH'
    if got != want: mismatch += 1
    print(f"{state:8} {name} approved={str(want)[:12]} disk={got[:12]}")
print(f"hash matches: {len(approved) - mismatch}/{len(approved)}")
sys.exit(1 if mismatch else 0)
PY
echo "recompute exit=$?"

echo
echo "== static idempotency risk indicators (PG15 has no CREATE POLICY/TRIGGER IF NOT EXISTS) =="
cnt() { grep -ric -- "$1" supabase/migrations/*.sql 2>/dev/null | awk -F: '{s+=$2} END{print s+0}'; }
printf 'CREATE TABLE IF NOT EXISTS : %s\n' "$(cnt 'create table if not exists')"
printf 'CREATE TABLE (unguarded)   : %s\n' "$(grep -riP 'create table (?!if not exists)' supabase/migrations/*.sql | wc -l)"
printf 'ALTER TABLE ADD COLUMN     : %s\n' "$(cnt 'add column')"
printf 'ADD COLUMN IF NOT EXISTS   : %s\n' "$(cnt 'add column if not exists')"
printf 'CREATE POLICY              : %s\n' "$(cnt 'create policy')"
printf 'DROP POLICY                : %s\n' "$(cnt 'drop policy')"
printf 'CREATE TRIGGER             : %s\n' "$(cnt 'create trigger')"
printf 'DROP TRIGGER               : %s\n' "$(cnt 'drop trigger')"
printf 'CREATE TYPE                : %s\n' "$(cnt 'create type')"
printf 'CREATE INDEX (unguarded)   : %s\n' "$(grep -riP 'create index (?!if not exists|concurrently)' supabase/migrations/*.sql | wc -l)"
printf 'CREATE OR REPLACE FUNCTION : %s\n' "$(cnt 'create or replace function')"
printf 'DROP TABLE                 : %s\n' "$(cnt 'drop table')"
printf 'DROP COLUMN                : %s\n' "$(cnt 'drop column')"
printf 'TRUNCATE                   : %s\n' "$(cnt 'truncate')"

echo
echo "== prerequisite: roles created by the shim, not by migrations =="
grep -ni 'create role' tests/database/ci_shim.sql || echo "no create role in shim"
printf 'migrations creating a role: %s\n' "$(grep -ril 'create role' supabase/migrations/*.sql | wc -l)"
for role in anon authenticated service_role; do
  printf 'migrations referencing %-14s : %s\n' "$role" "$(grep -rilE "(^|[^a-z_])$role([^a-z_]|$)" supabase/migrations/*.sql | wc -l)"
done

echo
echo "== prerequisite: extension creation form =="
grep -rniE 'create extension' supabase/migrations/*.sql | head -20

echo
echo "== missing-object baseline: duplicate CREATE TABLE IF NOT EXISTS declarations =="
python3 - <<'PY'
import re, pathlib, collections
decl = collections.defaultdict(list)
cols = collections.defaultdict(dict)
for p in sorted(pathlib.Path('supabase/migrations').glob('*.sql')):
    text = p.read_text(errors='replace')
    for m in re.finditer(r'create table if not exists\s+(?:public\.)?([a-z0-9_]+)\s*\((.*?)\)\s*;', text, re.I | re.S):
        t = m.group(1).lower()
        decl[t].append(p.name)
        names = set()
        for line in m.group(2).split('\n'):
            line = line.strip()
            cm = re.match(r'([a-z0-9_]+)\s+[a-z]', line, re.I)
            if cm and cm.group(1).lower() not in ('constraint','primary','unique','foreign','check','exclude','like'):
                names.add(cm.group(1).lower())
        cols[t][p.name] = names
dupes = {t: v for t, v in decl.items() if len(v) > 1}
print(f"tables declared with CREATE TABLE IF NOT EXISTS: {len(decl)}")
print(f"declared more than once (silent no-op risk): {len(dupes)}")
for t in ('business_branding',):
    if t in dupes:
        files = decl[t]
        print(f"\n{t}: declared in {files}")
        for i in range(1, len(files)):
            prev, cur = files[i-1], files[i]
            extra = sorted(cols[t][cur] - cols[t][prev] - {''})
            print(f"  columns in {cur} absent from {prev}: {len(extra)} {extra}")
PY

echo
echo "== repair coverage: does a reviewed repair migration add those columns? =="
python3 - <<'PY'
import re, pathlib
rep = pathlib.Path('supabase/migrations/20261008200500_shadowed_column_repair.sql').read_text()
start = rep.index('-- ---------- business_branding ----------')
end = rep.index('END $t_business_branding$;', start)
seg = rep[start:end]
added = {c.lower() for c in re.findall(r'ADD COLUMN IF NOT EXISTS\s+(\w+)', seg, re.I)}
need = {'address','brand_name','brand_pattern','brand_story','brand_video_url','button_style',
        'email','heading_font','headquarters','industry','is_published','og_image_url','phone',
        'published_at','secondary_color','social_links','tagline','team_size','website','year_founded'}
guarded = bool(re.search(r"to_regclass\('public\.business_branding'\)", seg))
print("business_branding guard on to_regclass: " + str(guarded))
print(f"columns added in repair block: {len(added)}")
print(f"columns absent from 012 covered: {len(need & added)}/{len(need)}")
print(f"uncovered: {sorted(need - added)}")
PY
printf 'add column if not exists count (whole file): %s\n' "$(grep -ci 'add column if not exists' supabase/migrations/20261008200500_shadowed_column_repair.sql)"

echo
echo "== CI wiring: are the guards/validator bound into a blocking workflow run: step? =="
for f in scripts/test_convergence_guards.sh scripts/validate_convergence_plan.py scripts/check_migration_apply.py; do
  echo "-- $f"
  grep -rn "$f" .github/workflows/ 2>/dev/null || echo "   not referenced by any workflow"
done
echo "-- check_migration_apply run step context --"
grep -n -B8 -A4 'check_migration_apply.py' .github/workflows/ci.yml 2>/dev/null | head -40
