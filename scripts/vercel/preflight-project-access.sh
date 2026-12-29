#!/usr/bin/env bash
set -euo pipefail

: "${VERCEL_TOKEN:?VERCEL_TOKEN is required}"
: "${VERCEL_PROJECT_ID:?VERCEL_PROJECT_ID is required}"
: "${VERCEL_TEAM_ID:?VERCEL_TEAM_ID is required}"

response_file="$(mktemp)"
trap 'rm -f "$response_file"' EXIT

status="$(curl --silent --show-error --output "$response_file" --write-out '%{http_code}' \
  --max-time 20 \
  --header "Authorization: Bearer ${VERCEL_TOKEN}" \
  --header "Accept: application/json" \
  "https://api.vercel.com/v9/projects/${VERCEL_PROJECT_ID}?teamId=${VERCEL_TEAM_ID}")"

if [[ "$status" != "200" ]]; then
  echo "::error::The Vercel token cannot read project settings (HTTP ${status}). Replace GitHub Actions secret VERCEL_TOKEN with a token from an account that has access to the Apped team and the fabric project. Never paste the token into chat."
  exit 1
fi

node - "$response_file" "$VERCEL_PROJECT_ID" "$VERCEL_TEAM_ID" <<'NODE'
const fs = require('node:fs');
const project = JSON.parse(fs.readFileSync(process.argv[2], 'utf8'));
const expectedId = process.argv[3];
const teamId = process.argv[4];
if (project.id !== expectedId) {
  process.stderr.write('::error::Vercel API returned a different project than the verified fabric project.\\n');
  process.exit(1);
}
fs.rmSync('.vercel', { recursive: true, force: true });
fs.mkdirSync('.vercel', { recursive: true });
fs.writeFileSync('.vercel/project.json', JSON.stringify({ projectId: expectedId, orgId: teamId }) + '\\n', { mode: 0o600 });
NODE

echo "PASS: Vercel token can read the verified fabric project."
