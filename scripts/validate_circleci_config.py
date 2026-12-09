#!/usr/bin/env python3
"""Static safety contract for the initial CircleCI pipeline.

This is deliberately not represented as CircleCI's own schema validator. The
CircleCI service validates schema when the project is connected; this local
guard protects the intended job set and prevents accidental deploy/secret steps
while that connection is pending.
"""
from pathlib import Path
import yaml

CONFIG = Path(".circleci/config.yml")
required_commands = {
    "npm ci --no-audit --no-fund",
    "npm run typecheck",
    "npm run lint",
    "npm run test:unit",
    "npm run test:ui-contract",
    "npm run test:ui-legacy",
    "npm run avenize:localization:format-gate",
    "npm run avenize:harness",
    "npm run avenize:anti-slop",
    "npm run avenize:store-readiness",
    "npm run verify:cloudflare-config",
    "npm run build",
    "npm run verify:cloudflare-build",
}

if not CONFIG.is_file():
    raise SystemExit("FAIL: .circleci/config.yml is missing")

config = yaml.safe_load(CONFIG.read_text(encoding="utf-8"))
if config.get("version") != 2.1:
    raise SystemExit("FAIL: CircleCI config must use version 2.1")

jobs = config.get("jobs") or {}
if set(jobs) != {"verify"}:
    raise SystemExit("FAIL: initial CircleCI pipeline must contain only the non-deploying verify job")
workflows = config.get("workflows") or {}
if set(workflows) != {"avenize-ci"}:
    raise SystemExit("FAIL: initial CircleCI config must contain only the avenize-ci workflow")
verify = jobs.get("verify") or {}
docker = (verify.get("docker") or [])
if not docker or docker[0].get("image") != "cimg/node:24.18.0":
    raise SystemExit("FAIL: verify job must use the repository Node 24.18.0 image")

steps = verify.get("steps") or []
commands = {
    step.get("run", {}).get("command")
    for step in steps
    if isinstance(step, dict) and isinstance(step.get("run"), dict)
}
missing = sorted(required_commands - commands)
if missing:
    raise SystemExit("FAIL: required CI commands missing: " + ", ".join(missing))

workflow_jobs = (config.get("workflows") or {}).get("avenize-ci", {}).get("jobs", [])
if not any((item if isinstance(item, str) else next(iter(item), None)) == "verify" for item in workflow_jobs):
    raise SystemExit("FAIL: avenize-ci workflow must run the verify job")

serialized = CONFIG.read_text(encoding="utf-8").lower()
for forbidden in ("wrangler deploy", "wrangler versions upload", "npm run deploy", "cloudflare_api_token", "supabase_service_role_key", "promote:"):
    if forbidden in serialized:
        raise SystemExit(f"FAIL: CircleCI core pipeline must not contain production deploy/secret material ({forbidden})")

print("PASS: CircleCI config safety contract — required non-deploying validation steps present; no production credentials or deploy commands.")
