#!/usr/bin/env bash
# Publish an isolated Cloudflare Worker Preview and measure public routes.
# The branch preview uses only fake Supabase placeholders; it is not connected
# to customer or staging data. All browser actions are read-only GET navigations.
set -euo pipefail

PREVIEW_OUTPUT="/tmp/avenize-x-preview.json"
CI=1 npx --yes wrangler@4.168.0 preview \
  --config wrangler.jsonc 2>&1 | tee "$PREVIEW_OUTPUT"

PREVIEW_URL="$(node -e '
  const fs = require("node:fs");
  const output = fs.readFileSync(process.argv[1], "utf8");
  const matches = [...output.matchAll(/^Preview URL:\s*(https:\/\/\S+)/gm)];
  const url = matches.at(-1)?.[1];
  if (!url || !url.startsWith("https://")) {
    throw new Error("Wrangler did not print an HTTPS Preview URL.");
  }
  process.stdout.write(url);
' "$PREVIEW_OUTPUT")"
echo "AVENIZE_X_PREVIEW_URL=$PREVIEW_URL"
mkdir -p /tmp/avenize-chromium
printf '{"private":true}\n' > /tmp/avenize-chromium/package.json
npm install --prefix /tmp/avenize-chromium --no-save --no-package-lock --no-audit --no-fund --ignore-scripts @sparticuz/chromium@153.0.0

for profile in desktop mobile-emulated; do
  report="/tmp/avenize-x-performance-$profile.json"
  AVENIZE_PERF_BROWSER=sparticuz AVENIZE_CHROMIUM_ROOT=/tmp/avenize-chromium PERF_BASE_URL="$PREVIEW_URL" PERF_SAMPLES=5 PERF_PROFILE="$profile" \
    npm run perf:baseline > "$report"
  node -e '
    const fs = require("node:fs");
    const report = JSON.parse(fs.readFileSync(process.argv[1], "utf8"));
    console.log(JSON.stringify({
      commit: report.commit,
      tree: report.tree,
      measured_at: report.measured_at,
      profile: report.environment.profile,
      viewport: report.environment.viewport,
      samples_per_route: report.samples_per_route,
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
