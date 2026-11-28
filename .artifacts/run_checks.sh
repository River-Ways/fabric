#!/usr/bin/env bash
cd /workspace/fabric
mkdir -p .artifacts/logs
echo "STARTED $(date -u)" > .artifacts/logs/run.meta
echo "START_EPOCH=$(date +%s)" >> .artifacts/logs/run.meta

echo "=== 1) convergence guards ==="
bash scripts/test_convergence_guards.sh > .artifacts/logs/guards.log 2>&1
echo "GUARDS_EXIT=$?"
tail -4 .artifacts/logs/guards.log

echo "=== 2) validate_convergence_plan.py ==="
python3 scripts/validate_convergence_plan.py > .artifacts/logs/validate_convergence_plan.log 2>&1
echo "VALIDATE_EXIT=$?"
wc -l < .artifacts/logs/validate_convergence_plan.log

echo "=== 3) check_migration_apply.py (expect blocked: no psql) ==="
python3 scripts/check_migration_apply.py > .artifacts/logs/check_migration_apply.log 2>&1
echo "CHECKAPPLY_EXIT=$?"
sed -n '1,8p' .artifacts/logs/check_migration_apply.log

echo "FINISHED $(date -u)"
echo "END_EPOCH=$(date +%s)" >> .artifacts/logs/run.meta
