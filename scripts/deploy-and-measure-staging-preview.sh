#!/usr/bin/env bash
# Deploy an isolated Cloudflare Worker Preview, then measure its public routes.
# Uses only the preview config and unauthenticated GET navigations. No Supabase
# writes, production routes, or production Worker deployment are performed.
set -euo pipefail

PREVIEW_OUTPUT="/tmp/avenize-staging-preview.json"
CI=1 npx --yes wrangler@4.168.0 preview \
  --config wrangler.staging.jsonc \
  --name avenize-staging \
  --json > "$PREVIEW_OUTPUT"

PREVIEW_URL="$(node -e '
  const fs = require("node:fs");
  const data = JSON.parse(fs.readFileSync(process.argv[1], "utf8"));
  const url = data.preview?.urls?.[0];
  if (!url || !url.startsWith("https://")) {
    throw new Error("Wrangler did not return an HTTPS Preview URL.");
  }
  process.stdout.write(url);
' "$PREVIEW_OUTPUT")"

echo "STAGING_PREVIEW_URL=$PREVIEW_URL"
if [ "$(id -u)" -eq 0 ]; then
  npx playwright install --with-deps chromium
else
  npx playwright install chromium
fi

for profile in desktop mobile-emulated; do
  report="/tmp/avenize-performance-$profile.json"
  PERF_BASE_URL="$PREVIEW_URL" PERF_SAMPLES=5 PERF_PROFILE="$profile" \
    npm run perf:baseline > "$report"
  node -e '
    const fs = require("node:fs");
    const report = JSON.parse(fs.readFileSync(process.argv[1], "utf8"));
    console.log(JSON.stringify({
      commit: report.commit,
      tree: report.tree,
      profile: report.environment.profile,
      page_errors: report.page_errors,
      failed_navigations: report.failed_navigations,
      routes: report.routes.map(route => ({
        path: route.path,
        successes: route.successes,
        failures: route.failures,
        ttfb: route.metrics.ttfb_ms,
        fcp: route.metrics.fcp_ms,
        lcp: route.metrics.lcp_ms,
        navigation: route.metrics.wall_navigation_ms
      }))
    }, null, 2));
  ' "$report"
done
