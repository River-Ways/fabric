#!/usr/bin/env bash
set -euo pipefail

# Emit package-level advisory evidence without hiding the install-time summary.
# npm audit returns non-zero when advisories exist, so capture its report first.
AUDIT_FILE="${TMPDIR:-/tmp}/avenize-npm-audit.json"
if npm audit --json > "$AUDIT_FILE"; then
  :
else
  audit_status=$?
  echo "npm audit returned status $audit_status; reporting findings without masking the build gates."
fi

node -e '
const fs = require("node:fs");
try {
  const report = JSON.parse(fs.readFileSync(process.argv[1], "utf8"));
  const vulnerabilities = report.vulnerabilities || {};
  for (const [name, item] of Object.entries(vulnerabilities)) {
    const via = (item.via || []).map((entry) => typeof entry === "string"
      ? entry
      : [entry.name, entry.title, entry.range].filter(Boolean).join(" "));
    console.log("[npm-audit]", JSON.stringify({
      name,
      severity: item.severity,
      range: item.range,
      fixAvailable: item.fixAvailable,
      via,
      nodes: item.nodes,
    }));
  }
  console.log("[npm-audit] summary", JSON.stringify(report.metadata?.vulnerabilities || {}));
} catch (error) {
  console.error("[npm-audit] report unavailable:", error.message);
}
' "$AUDIT_FILE"

export AVENIZE_CLOUDFLARE_BUILD=1
python3 scripts/check_brand_constitution.py
python3 scripts/check_ui_constitution.py
npm run lint
npm run test:unit
npm run avenize:localization:gate
npm run avenize:localization:format-gate
npm run avenize:design:skill-stack
npm run avenize:anti-slop
npm run test:ui-contract
npm run build

set +e
npm run avenize:ads-readiness
status=$?
set -e
if [ "$status" -eq 2 ]; then
  echo "ADS_GATE_NO_GO: external evidence remains"
  exit 0
fi
exit "$status"
