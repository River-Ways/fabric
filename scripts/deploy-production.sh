#!/usr/bin/env bash
# The ONLY supported production deployment. CI and operators share this path.
#
# Why this exists: docs previously documented a bare `npx wrangler deploy`,
# which publishes whatever is in dist/ with no build and no verification. That
# is how a placeholder build reached production while every gate reported
# success.
set -euo pipefail

: "${VITE_SUPABASE_URL:?VITE_SUPABASE_URL is required}"
: "${VITE_SUPABASE_ANON_KEY:?VITE_SUPABASE_ANON_KEY is required}"
: "${CLOUDFLARE_API_TOKEN:?CLOUDFLARE_API_TOKEN is required}"
: "${CLOUDFLARE_ACCOUNT_ID:?CLOUDFLARE_ACCOUNT_ID is required}"

# Digest of every byte that will be uploaded. Recorded before and after the
# deploy so the published artifact is provably the verified one.
# Covers the COMPLETE deployable artifact, not just dist/: wrangler uploads the
# static assets, the bundled Worker entrypoint and the configuration that
# decides routing. Hashing only dist/ would let a Worker change slip through.
artifact_digest() {
  { find dist cloudflare -type f; echo wrangler.jsonc; } \
    | sort | xargs sha256sum | sha256sum | cut -d' ' -f1
}

if [ "${DRY_RUN:-0}" = "1" ]; then
  echo "[dry-run] REQUIRE_DEPLOY_ENV=1 npm run verify:deploy-env"
  echo "[dry-run] npm run build"
  echo "[dry-run] npm run verify:cloudflare-build"
  echo "[dry-run] npm run verify:cloudflare-config"
  echo "[dry-run] npx --yes wrangler@4.133.0 deploy --config wrangler.jsonc"
  echo "[dry-run] verify dist digest unchanged across the deploy"
  exit 0
fi

REQUIRE_DEPLOY_ENV=1 npm run verify:deploy-env
npm run build
npm run verify:cloudflare-build
npm run verify:cloudflare-config

before=$(artifact_digest)
echo "artifact digest (verified): $before"

npx --yes wrangler@4.133.0 deploy --config wrangler.jsonc

after=$(artifact_digest)
if [ "$before" != "$after" ]; then
  echo "FAIL: dist changed during the deploy ($before -> $after); the published artifact is not the verified one" >&2
  exit 1
fi
echo "artifact digest (published): $after"
echo "Deployed. Now run: bash scripts/verify-production-artifact.sh"
