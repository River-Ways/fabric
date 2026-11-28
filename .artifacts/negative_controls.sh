#!/usr/bin/env bash
# Independent negative controls for validate_convergence_plan.py.
# Builds a throwaway REPO_ROOT fixture with copies of the 13 reviewed
# migrations and the plan/approved snapshots. The real tree is never mutated.
set -u
cd /workspace/fabric
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
ROOT="$TMP/root"
mkdir -p "$ROOT/supabase/migrations" "$ROOT/supabase/contract" "$ROOT/scripts"
cp scripts/validate_convergence_plan.py "$ROOT/scripts/"
cp supabase/contract/convergence_plan.json "$ROOT/supabase/contract/"
cp supabase/contract/convergence_plan.approved.json "$ROOT/supabase/contract/"
python3 - "$ROOT" <<'PY'
import json,sys,shutil,pathlib
root=pathlib.Path(sys.argv[1])
appr=json.load(open(root/'supabase/contract/convergence_plan.approved.json'))
for m in appr['reviewed_apply_set']:
    shutil.copy(pathlib.Path('supabase/migrations')/m, root/'supabase/migrations'/m)
PY
run() { REPO_ROOT="$ROOT" python3 "$ROOT/scripts/validate_convergence_plan.py" >/dev/null 2>&1; echo $?; }
restore() { cp supabase/contract/convergence_plan.json "$ROOT/supabase/contract/"; cp supabase/contract/convergence_plan.approved.json "$ROOT/supabase/contract/"; python3 - "$ROOT" <<'PY'
import json,sys,shutil,pathlib
root=pathlib.Path(sys.argv[1])
appr=json.load(open(root/'supabase/contract/convergence_plan.approved.json'))
for m in appr['reviewed_apply_set']:
    shutil.copy(pathlib.Path('supabase/migrations')/m, root/'supabase/migrations'/m)
PY
}
PASS=0; FAIL=0
check() { if [ "$2" = "$3" ]; then echo "ok   $1 (exit $3)"; PASS=$((PASS+1)); else echo "FAIL $1 (expected $2 got $3)"; FAIL=$((FAIL+1)); fi; }

# positive control before
check "positive: untouched fixture" 0 "$(run)"

# 1 reorder
python3 - "$ROOT/supabase/contract/convergence_plan.json" <<'PY'
import json,sys
p=json.load(open(sys.argv[1])); s=p['reviewed_apply_set']; s[0],s[1]=s[1],s[0]; json.dump(p,open(sys.argv[1],'w'))
PY
check "reorder reviewed set" 5 "$(run)"; restore

# 2 drop entry
python3 - "$ROOT/supabase/contract/convergence_plan.json" <<'PY'
import json,sys
p=json.load(open(sys.argv[1])); p['reviewed_apply_set'].pop(); json.dump(p,open(sys.argv[1],'w'))
PY
check "drop one entry" 5 "$(run)"; restore

# 3 append unapproved entry
python3 - "$ROOT/supabase/contract/convergence_plan.json" <<'PY'
import json,sys
p=json.load(open(sys.argv[1])); p['reviewed_apply_set'].append('20990101000000_evil.sql'); json.dump(p,open(sys.argv[1],'w'))
PY
check "append unapproved entry" 5 "$(run)"; restore

# 4 mutate on-disk migration content
python3 - "$ROOT" <<'PY'
import json,sys,pathlib
root=pathlib.Path(sys.argv[1]); m=json.load(open(root/'supabase/contract/convergence_plan.approved.json'))['reviewed_apply_set'][0]
p=root/'supabase/migrations'/m; p.write_text(p.read_text()+"\n-- tampered\n")
PY
check "mutate migration file content" 8 "$(run)"; restore

# 5 delete a named migration
python3 - "$ROOT" <<'PY'
import json,sys,pathlib
root=pathlib.Path(sys.argv[1]); m=json.load(open(root/'supabase/contract/convergence_plan.approved.json'))['reviewed_apply_set'][0]
(root/'supabase/migrations'/m).unlink()
PY
check "delete named migration file" 7 "$(run)"; restore

# 6 mutate approved sha256
python3 - "$ROOT/supabase/contract/convergence_plan.approved.json" <<'PY'
import json,sys
p=json.load(open(sys.argv[1])); k=next(iter(p['migration_sha256'])); p['migration_sha256'][k]='0'*64; json.dump(p,open(sys.argv[1],'w'))
PY
check "mutate approved sha256" 8 "$(run)"; restore

# 7 unparseable plan
printf '{ not json' > "$ROOT/supabase/contract/convergence_plan.json"
check "unparseable plan" 2 "$(run)"; restore

# positive control after
check "positive: restored fixture" 0 "$(run)"

echo "controls passed: $PASS | failed: $FAIL"
[ "$FAIL" -eq 0 ]
