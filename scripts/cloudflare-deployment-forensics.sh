#!/usr/bin/env bash
# Read-only Cloudflare deployment forensics.
#
# Answers, without modifying anything:
#   - which Worker version is live and when it was created;
#   - deployment history around the 2026-10-08 artifact-gate correction;
#   - whether the live artifact predates or postdates that correction;
#   - which of the two read permissions the token actually holds.
#
# Permissions are probed SEPARATELY: Workers Scripts:Read does not imply
# Account Audit Logs:Read, and a combined probe would hide that.
set -euo pipefail

: "${CLOUDFLARE_API_TOKEN:?CLOUDFLARE_API_TOKEN is required (read-only)}"
: "${CLOUDFLARE_ACCOUNT_ID:?CLOUDFLARE_ACCOUNT_ID is required}"
WORKER="${WORKER_NAME:-avenize}"
GATE_FIX="2026-10-08T00:00:00Z"
API="https://api.cloudflare.com/client/v4/accounts/$CLOUDFLARE_ACCOUNT_ID"
BODY=$(mktemp); trap 'rm -f "$BODY"' EXIT

probe() { curl -sS -o "$BODY" -w '%{http_code}' --max-time 30 \
  -H "Authorization: Bearer $CLOUDFLARE_API_TOKEN" "$1" || echo 000; }

echo "== permission: Workers Scripts:Read =="
code=$(probe "$API/workers/scripts/$WORKER/deployments")
if [ "$code" = "200" ]; then
  echo "PASS: Workers Scripts read"
  python3 - "$BODY" "$GATE_FIX" <<'PYIN'
import json, sys
data = json.load(open(sys.argv[1])); gate = sys.argv[2]
rows = (data.get("result") or {})
if isinstance(rows, dict): rows = rows.get("deployments") or []
if not rows: print("  no deployments returned"); raise SystemExit
for d in rows[:12]:
    ts = d.get("created_on") or d.get("created_at") or "unknown"
    versions = d.get("versions") or []
    vid = versions[0].get("version_id") if versions else d.get("version_id")
    verdict = ("predates gate fix" if ts < gate else "postdates gate fix") if ts != "unknown" else "unknown"
    print("  %s  version=%s  %s" % (ts, str(vid)[:16], verdict))
PYIN
else
  echo "DENIED ($code) for Workers Scripts:Read"
fi

echo
echo "== permission: Account Audit Logs:Read =="
code2=$(probe "$API/audit_logs?per_page=20")
if [ "$code2" = "200" ]; then
  echo "PASS: Audit Logs read"
  python3 - "$BODY" <<'PYIN'
import json, sys
rows = json.load(open(sys.argv[1])).get("result") or []
hits = [r for r in rows if "worker" in json.dumps(r).lower()]
print("  audit entries: %d; worker-related: %d" % (len(rows), len(hits)))
for r in hits[:10]:
    a = r.get("action", {}) or {}; act = r.get("actor", {}) or {}
    print("  %s  %s  actor=%s  ip=%s" % (r.get("when","?"), a.get("type","?"), act.get("email","?"), act.get("ip","?")))
if not hits:
    print("  NOTE: no worker entries in this window; retention may be shorter than the event")
PYIN
else
  echo "DENIED ($code2) for Account Audit Logs:Read"
fi

echo
echo "Nothing above modifies anything."
