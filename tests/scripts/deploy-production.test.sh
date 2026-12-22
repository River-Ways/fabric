#!/usr/bin/env bash
# Failure-path, redaction and artifact-identity tests for scripts/deploy-production.sh
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
SCRIPT="$ROOT/scripts/deploy-production.sh"
pass=0; fail=0
ok(){ echo "  ok   $1"; pass=$((pass+1)); }
no(){ echo "  FAIL $1"; fail=$((fail+1)); }

setup(){ # fake npm/npx + a dist to digest
  T=$(mktemp -d); mkdir -p "$T/bin" "$ROOT/dist"
  cat > "$T/bin/npm" <<'EOF'
#!/usr/bin/env bash
echo "npm $*" >> "$FAKE_LOG"
case "$*" in *verify:deploy-env*) exit "${FAKE_PREFLIGHT_RC:-0}";; esac
exit 0
EOF
  cat > "$T/bin/npx" <<'EOF'
#!/usr/bin/env bash
echo "npx $*" >> "$FAKE_LOG"
if [ "${FAKE_MUTATE_DIST:-0}" = "1" ]; then echo tampered >> "$FAKE_DIST/tamper.txt"; fi
exit 0
EOF
  chmod +x "$T/bin/npm" "$T/bin/npx"
  export FAKE_LOG="$T/log"; : > "$FAKE_LOG"; export FAKE_DIST="$ROOT/dist"
  [ -f "$ROOT/dist/probe.txt" ] || echo probe > "$ROOT/dist/probe.txt"
}
run(){ PATH="$T/bin:$PATH" bash "$SCRIPT" "$@" 2>&1; }

echo "deploy-production.sh"

setup; out=$(env -u VITE_SUPABASE_URL -u VITE_SUPABASE_ANON_KEY bash "$SCRIPT" 2>&1); rc=$?
{ [ $rc -ne 0 ] && grep -q "VITE_SUPABASE_URL is required" <<<"$out"; } && ok "fails when VITE_SUPABASE_URL is missing" || no "missing VITE_SUPABASE_URL not rejected"

setup; out=$(env -u VITE_SUPABASE_ANON_KEY VITE_SUPABASE_URL=https://x.supabase.co bash "$SCRIPT" 2>&1); rc=$?
{ [ $rc -ne 0 ] && grep -q "VITE_SUPABASE_ANON_KEY is required" <<<"$out"; } && ok "fails when anon key is missing" || no "missing anon key not rejected"

setup; out=$(env -u CLOUDFLARE_API_TOKEN VITE_SUPABASE_URL=https://x.supabase.co VITE_SUPABASE_ANON_KEY=k CLOUDFLARE_ACCOUNT_ID=a bash "$SCRIPT" 2>&1); rc=$?
{ [ $rc -ne 0 ] && grep -q "CLOUDFLARE_API_TOKEN is required" <<<"$out"; } && ok "fails when Cloudflare token is missing" || no "missing token not rejected"

setup; out=$(DRY_RUN=1 VITE_SUPABASE_URL=https://x.supabase.co VITE_SUPABASE_ANON_KEY=SENTINEL_ANON_9f3 VITE_SUPABASE_URL2=SENTINEL_URL_9f3 CLOUDFLARE_API_TOKEN=SENTINEL_TOKEN_9f3 CLOUDFLARE_ACCOUNT_ID=acct bash "$SCRIPT" 2>&1)
{ ! grep -q "SENTINEL_ANON_9f3\|SENTINEL_TOKEN_9f3" <<<"$out"; } && ok "never prints secret values" || no "secret value appeared in output"

order=$(DRY_RUN=1 VITE_SUPABASE_URL=https://x.supabase.co VITE_SUPABASE_ANON_KEY=k CLOUDFLARE_API_TOKEN=t CLOUDFLARE_ACCOUNT_ID=a bash "$SCRIPT" 2>&1 | grep -oE "verify:deploy-env|npm run build|verify:cloudflare-build|verify:cloudflare-config|wrangler@[0-9.]+ deploy" | tr '\n' '|')
expected="verify:deploy-env|npm run build|verify:cloudflare-build|verify:cloudflare-config|wrangler@4.133.0 deploy|"
[ "$order" = "$expected" ] && ok "runs every gate in order" || no "gate order wrong: $order"

setup; out=$(FAKE_PREFLIGHT_RC=1 VITE_SUPABASE_URL=https://x.supabase.co VITE_SUPABASE_ANON_KEY=k CLOUDFLARE_API_TOKEN=t CLOUDFLARE_ACCOUNT_ID=a PATH="$T/bin:$PATH" bash "$SCRIPT" 2>&1); rc=$?
{ [ $rc -ne 0 ] && ! grep -q "npm run build" "$FAKE_LOG"; } && ok "stops immediately when the preflight fails" || no "continued past a failed preflight"

setup; out=$(FAKE_MUTATE_DIST=1 VITE_SUPABASE_URL=https://x.supabase.co VITE_SUPABASE_ANON_KEY=k CLOUDFLARE_API_TOKEN=t CLOUDFLARE_ACCOUNT_ID=a PATH="$T/bin:$PATH" bash "$SCRIPT" 2>&1); rc=$?
{ [ $rc -ne 0 ] && grep -q "dist changed during the deploy" <<<"$out"; } && ok "rejects an artifact that changed during deploy" || no "digest change not detected"

rm -rf "$T" "$ROOT/dist/probe.txt"
echo "deploy-production: $pass passed, $fail failed"
exit $([ $fail -eq 0 ] && echo 0 || echo 1)
