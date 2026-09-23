#!/usr/bin/env bash
# Deterministic negative test for the production certification contract.
#
# The defect this guards: scripts/verify-production.sh printed
# "RESULT: PRODUCTION READY" and exited 0 for ANY APP_URL, including a Vercel
# deployment, a PR preview, or localhost. A reader skimming the tail, or an
# `if verify-production.sh; then`, would treat that as production evidence.
#
# These assertions are deterministic because a refused host is rejected BEFORE
# any network access, so the outcome does not depend on connectivity, on the
# live database, or on any external service being up.
#
# Run: bash tests/platform/productionCertificationHostGate.sh
set -u

SCRIPT="scripts/verify-production.sh"
PASS=0
FAIL=0

ok   () { PASS=$((PASS+1)); printf 'PASS  %s\n' "$1"; }
bad  () { FAIL=$((FAIL+1)); printf 'FAIL  %s\n' "$1"; }

# One invocation. Returns "exit=<code>|<verdict line or empty>".
run_gate() {
  local script="$1" url="$2" out rc
  out=$(APP_URL="$url" bash "$script" 2>&1); rc=$?
  printf 'exit=%s|%s' "$rc" "$(printf '%s' "$out" | grep -E 'RESULT:' | tail -1)"
}

# A host that must NEVER be able to certify.
assert_refused() {
  local url="$1" desc="$2" res rc verdict
  res=$(run_gate "$SCRIPT" "$url"); rc="${res%%|*}"; verdict="${res#*|}"
  if [ "$rc" = "exit=0" ]; then
    bad "$desc ($url) — exited 0, a non-production host could certify"
    return
  fi
  if printf '%s' "$verdict" | grep -qE 'PRODUCTION READY|E2E READY'; then
    bad "$desc ($url) — printed a READY verdict: $verdict"
    return
  fi
  ok "$desc ($url) — refused (${rc#exit=})"
}

# The same host rules must apply to the E2E journey gate, which previously
# printed "RESULT: E2E READY" for any host.
E2E_SCRIPT="scripts/e2e-production.sh"
assert_refused_e2e() {
  local url="$1" desc="$2" res rc verdict
  res=$(run_gate "$E2E_SCRIPT" "$url"); rc="${res%%|*}"; verdict="${res#*|}"
  if [ "$rc" = "exit=0" ]; then
    bad "e2e: $desc ($url) — exited 0 (E2E gate would certify)"
    return
  fi
  if printf '%s' "$verdict" | grep -q 'E2E READY'; then
    bad "e2e: $desc ($url) — printed E2E READY: $verdict"
    return
  fi
  ok "e2e: $desc ($url) — refused (${rc#exit=})"
}

# A host that must pass the allowlist check (may still fail on network — that is
# a different, non-certifying outcome).
assert_approved() {
  local url="$1" rc
  APP_URL="$url" bash "$SCRIPT" --check-host-only >/dev/null 2>&1; rc=$?
  if [ "$rc" = "0" ]; then ok "approved host accepted ($url)"; else bad "approved host rejected ($url) exit=$rc"; fi
}

echo "── production certification host gate ──"

# The exact host that produced the original false certification.
assert_refused "https://fabric-eta.vercel.app"            "Vercel deployment"
# Other Vercel shapes.
assert_refused "https://avenize.vercel.app"               "Vercel subdomain"
# Cloudflare preview / workers shapes.
assert_refused "https://avenize-pr-142.workers.dev"       "Cloudflare preview worker"
assert_refused "https://avenize-pr-1.workers.dev"         "Cloudflare preview worker (pr-1)"
# Local development.
assert_refused "http://localhost:3000"                    "localhost with port"
assert_refused "http://127.0.0.1:5173"                    "loopback IP"
# The CI fallback host — neither of the other two, and not production.
assert_refused "https://avenize.riverwayse.com"           "CI fallback host"
# Arbitrary / unknown hosts must not be approvable by default.
assert_refused "https://example.com"                      "arbitrary unknown host"
assert_refused "https://staging.avenize.com"              "staging (not approved)"
# Suffix / prefix spoofing must not satisfy the allowlist.
assert_refused "https://app.avenize.com.evil.net"         "suffix-spoofed host"
assert_refused "https://evil-app.avenize.com.evil.com"    "prefix-spoofed host"
assert_refused "https://app.avenize.com.attacker.io"      "app.avenize.com as a label"
assert_refused "http://app.avenize.com.evil.net"          "spoof over http"

# The same host must be refused by the E2E journey gate.
assert_refused_e2e "https://fabric-eta.vercel.app"        "Vercel deployment"
assert_refused_e2e "http://localhost:3000"                "localhost with port"
assert_refused_e2e "https://avenize.riverwayse.com"       "CI fallback host"
assert_refused_e2e "https://app.avenize.com.evil.net"     "suffix-spoofed host"

# The shared definition must be the single source: both gates must agree.
assert_approved "https://app.avenize.com"
# Same host, harmless variations that must still resolve to the approved host.
assert_approved "https://app.avenize.com/"
assert_approved "https://APP.AVENIZE.COM"
assert_approved "https://app.avenize.com:443"
assert_approved "https://app.avenize.com/?utm_source=test"
# A bare hostname (no scheme) must resolve correctly too.
assert_approved "app.avenize.com"
# Credentials in the URL must not change the resolved host.
assert_approved "https://user:pass@app.avenize.com"

# An explicit approved-hosts override is the auditable escape hatch: it must be
# able to approve a new host AND must not leak approval to unrelated hosts.
if AVENIZE_APPROVED_HOSTS="new.example.com" APP_URL="https://new.example.com" \
   bash "$SCRIPT" --check-host-only >/dev/null 2>&1; then
  ok "override approves an explicitly listed host"
else
  bad "override failed to approve an explicitly listed host"
fi
if AVENIZE_APPROVED_HOSTS="new.example.com" APP_URL="https://fabric-eta.vercel.app" \
   bash "$SCRIPT" --check-host-only >/dev/null 2>&1; then
  bad "override leaked approval to a host not listed"
else
  ok "override does not leak approval to unlisted hosts"
fi
# The override must not resurrect the original defect by accident: the default
# host is gone when the list is replaced, and that is the intended behaviour.
if AVENIZE_APPROVED_HOSTS="new.example.com" APP_URL="https://app.avenize.com" \
   bash "$SCRIPT" --check-host-only >/dev/null 2>&1; then
  bad "override ignored its own list (app.avenize.com should not be approved)"
else
  ok "override replaces rather than appends the allowlist"
fi

# ── divergence guards ────────────────────────────────────────────────────────
# The approved host was previously defined in five places with three different
# values, so one script could certify a host another considered non-production.
# These guards fail if that divergence returns.

CANONICAL_HOST="$(sed -nE 's/^AVENIZE_APPROVED_HOSTS="\$\{AVENIZE_APPROVED_HOSTS:-([^}]+)\}"$/\1/p' scripts/lib/production-hosts.sh | head -1)"
if [ "$CANONICAL_HOST" = "app.avenize.com" ]; then
  ok "canonical host declared in scripts/lib/production-hosts.sh"
else
  bad "canonical host not declared as expected (got '${CANONICAL_HOST:-empty}')"
fi

# Both certification gates must source the shared definition.
for gate in scripts/verify-production.sh scripts/e2e-production.sh; do
  if grep -q 'lib/production-hosts.sh' "$gate"; then
    ok "$gate sources the shared host definition"
  else
    bad "$gate does not source the shared host definition"
  fi
done

# No script may hardcode a production-looking default that the allowlist refuses.
# A stale default is how a probe silently measures the wrong environment.
for f in scripts/engineering_health.py scripts/governance/edge_inventory_probe.py \
         scripts/governance/production_certification.py scripts/avenize_control_plane.py; do
  [ -f "$f" ] || continue
  if grep -qE "https://avenize\.riverwayse\.com" "$f" \
     && ! grep -qiE "redirect|legacy|refuse" "$f"; then
    bad "$f still defaults to a non-approved host"
  else
    ok "$f does not default to a non-approved host"
  fi
done

# The scheduled sentinel's workflow fallback must not point at a refused host.
if grep -A4 'Resolve app URL' .github/workflows/contract-sentinel.yml 2>/dev/null \
   | grep -q 'avenize.riverwayse.com'; then
  bad "contract-sentinel.yml falls back to a non-approved host"
else
  ok "contract-sentinel.yml falls back to the approved host"
fi

# ── The READY verdict must require zero unverified checks ──
# A gate that prints "PRODUCTION READY" while a check was skipped is making a
# claim without evidence. These assertions lock the verdict to evidence, and are
# deterministic because they read the script's own verdict logic.
if grep -q 'WARN:-0}" = "0"' scripts/verify-production.sh; then
  ok "READY verdict requires zero unconfirmed checks"
else
  bad "READY verdict does not require zero unconfirmed checks"
fi

if grep -q 'unconfirmed — not certified' scripts/verify-production.sh; then
  ok "unconfirmed checks produce a distinct, non-READY verdict"
else
  bad "unconfirmed checks do not produce a distinct verdict"
fi

# A Cloudflare challenge must be reported as environmental, never as a deploy
# defect and never as a pass (the host sits behind a managed challenge).
if grep -q 'cf-mitigated' scripts/verify-deployment-revision.mjs \
   && grep -q 'BLOCKED_EXTERNAL' scripts/verify-production.sh; then
  ok "a Cloudflare challenge is reported as BLOCKED_EXTERNAL, not a stale deploy"
else
  bad "a Cloudflare challenge is not distinguished from a stale deploy"
fi

echo ""
echo "assertions passed: $PASS | failed: $FAIL"
if [ "$FAIL" = "0" ]; then
  echo "RESULT: HOST GATE HOLDS"
  exit 0
fi
echo "RESULT: HOST GATE BROKEN"
exit 1
