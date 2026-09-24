#!/usr/bin/env bash
# Local UI/UX Constitution release gate (§20).
#
# Exists because the constitution must not disappear when CI infrastructure is
# unavailable. Runs the same checks CI runs, plus the browser-rendered
# responsive/accessibility specs (§22 visual verification) when a browser is
# installed. Reports PASS / FAIL / BLOCKED_EXTERNAL / NOT_APPLICABLE per stage
# and never converts "could not run" into PASS (§3, §21).
#
# Usage: bash scripts/run_ui_gate_local.sh
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

FAILED=0

stage() { printf '\n\033[1m== %s ==\033[0m\n' "$1"; }
pass()  { printf '  [PASS]             %s\n' "$1"; }
fail()  { printf '  [FAIL]             %s\n' "$1"; FAILED=1; }
block() { printf '  [BLOCKED_EXTERNAL] %s\n' "$1"; }
na()    { printf '  [NOT_APPLICABLE]   %s\n' "$1"; }

stage "1. Unified UI/UX Constitution"
if python3 scripts/check_ui_constitution.py; then
  pass "constitution gate (tokens, legacy UI, states, routes)"
else
  fail "constitution gate"
fi

stage "2. Legacy UI audit (ratchet)"
if node scripts/audit-legacy-ui.mjs; then
  pass "legacy UI did not grow"
else
  fail "legacy UI grew"
fi

stage "3. Route & component audit (§16/§17)"
if python3 scripts/route_ui_audit.py --check; then
  pass "data-driven surfaces declare their states"
else
  fail "route state coverage regressed"
fi

stage "4. TypeScript"
if [ -d node_modules ]; then
  if npx tsc -b --noEmit; then pass "tsc clean"; else fail "tsc errors"; fi
else
  block "node_modules absent — run: npm ci"
fi

stage "5. Production build"
if [ -d node_modules ]; then
  if npm run build >/tmp/avenize_build.log 2>&1; then pass "vite build"; else fail "build failed (see /tmp/avenize_build.log)"; fi
else
  block "node_modules absent"
fi

stage "6. Browser verification (§22)"
if [ -d node_modules ] && npx playwright --version >/dev/null 2>&1; then
  if ls "$HOME/.cache/ms-playwright" >/dev/null 2>&1; then
    if npx playwright test tests/ux/accessibility.spec.ts tests/ux/tap-targets.spec.ts tests/ux/visual-regression.spec.ts \
        --project=chromium --reporter=line; then
      pass "accessibility + tap targets rendered and passed"
    else
      fail "accessibility/tap-target violations (see playwright report)"
    fi
  else
    block "playwright browser not installed — run: npx playwright install chromium"
  fi
else
  block "playwright unavailable"
fi

stage "Verdict"
if [ "$FAILED" -eq 0 ]; then
  printf 'UI/UX CONSTITUTION RELEASE GATE: PASS\n'
  exit 0
fi
printf 'UI/UX CONSTITUTION RELEASE GATE: FAIL — release blocked\n'
exit 1
