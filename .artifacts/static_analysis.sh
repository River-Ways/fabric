#!/usr/bin/env bash
# Static (no-database) source analysis for the migration-safety rehearsal.
# Read-only. Produces SOURCE-CONFIRMED facts only; nothing here proves runtime behaviour.
set -u
cd /workspace/fabric
echo "# static source analysis $(date -u)"
echo
echo "## chain"
echo "migration_count=$(ls supabase/migrations/*.sql | wc -l)"
echo "shim=tests/database/ci_shim.sql exists=$([ -f tests/database/ci_shim.sql ] && echo yes || echo no)"
echo
echo "## shim roles (created only by the shim?)"
grep -nE "create role|CREATE ROLE" tests/database/ci_shim.sql | head -10
echo "migrations referencing roles:"
echo "  authenticated=$(grep -rl 'authenticated' supabase/migrations/*.sql | wc -l)"
echo "  service_role=$(grep -rl 'service_role' supabase/migrations/*.sql | wc -l)"
echo "  anon=$(grep -rl '\banon\b' supabase/migrations/*.sql | wc -l)"
echo "any migration creating these roles:"
grep -rniE 'create role (anon|authenticated|service_role)' supabase/migrations/*.sql | head -5 || echo "  none"
echo
echo "## extension creation is best-effort guarded?"
for ext in pgcrypto pg_net pg_cron postgis; do
  echo "  $ext:"; grep -rn "create extension.*$ext" supabase/migrations/*.sql | head -3
done
echo
echo "## missing-object scenario: business_branding declared twice with CREATE TABLE IF NOT EXISTS"
grep -n "CREATE TABLE IF NOT EXISTS business_branding" supabase/migrations/012_custom_branding.sql supabase/migrations/022_business_branding.sql 2>/dev/null
echo "columns within each declaration (precise parse):"
python3 - <<'PY'
import re
def cols(path, table):
    txt=open(path).read()
    m=re.search(r'CREATE TABLE IF NOT EXISTS\s+'+table+r'\s*\((.*?)\n\);', txt, re.S|re.I) or \
      re.search(r'CREATE TABLE IF NOT EXISTS\s+'+table+r'\s*\((.*?)\);', txt, re.S|re.I)
    if not m: return []
    out=[]
    for line in m.group(1).splitlines():
        line=line.split('--')[0].strip().rstrip(',')
        if not line or re.match(r'(primary|foreign|unique|constraint|check|exclude)\b', line, re.I): continue
        n=re.match(r'"?([a-zA-Z_][a-zA-Z0-9_]*)"?', line)
        if n: out.append(n.group(1))
    return out
a=cols('supabase/migrations/012_custom_branding.sql','business_branding')
b=cols('supabase/migrations/022_business_branding.sql','business_branding')
print(f"  012 columns={len(a)}  022 columns={len(b)}")
print(f"  in 022 not 012: {sorted(set(b)-set(a))}")
PY
echo
echo "## idempotency risk indicators (static counts, python regex over all files)"
python3 - <<'PY'
import re,glob
g=u=po=tr=ct=0
for f in glob.glob('supabase/migrations/*.sql'):
    t=open(f,encoding='utf-8',errors='replace').read()
    for m in re.finditer(r'CREATE\s+TABLE\s+(IF\s+NOT\s+EXISTS\s+)?', t, re.I):
        if m.group(1): g+=1
        else: u+=1
    po+=len(re.findall(r'CREATE\s+POLICY', t, re.I))
    tr+=len(re.findall(r'CREATE\s+TRIGGER', t, re.I))
    ct+=len(re.findall(r'CREATE\s+TYPE', t, re.I))
print(f"  CREATE TABLE IF NOT EXISTS={g}")
print(f"  CREATE TABLE unguarded={u}")
print(f"  CREATE POLICY={po}")
print(f"  CREATE TRIGGER={tr}")
print(f"  CREATE TYPE={ct}")
PY
echo
echo "## CI wiring"
echo "validate_convergence_plan.py in a run: step?"
grep -rn 'validate_convergence_plan' .github/workflows/*.yml | grep -v 'paths' | head -5 || echo "  none"
echo "test_convergence_guards.sh referenced anywhere in workflows?"
grep -rn 'test_convergence_guards' .github/workflows/*.yml | head -5 || echo "  none"
echo "check_migration_apply.py in a run: step?"
grep -rn 'check_migration_apply' .github/workflows/*.yml | head -5 || echo "  none"
