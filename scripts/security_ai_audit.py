#!/usr/bin/env python3
"""Deterministic checks for Avenize AI/Sarah security invariants."""
from __future__ import annotations

import json
import re
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
POLICY = ROOT / "supabase/contract/ai_security_policy.json"
TEXT_EXTS = {".ts", ".tsx", ".js", ".jsx", ".mjs", ".cjs", ".sql"}
EXCLUDED = {"node_modules", ".git", "dist", "coverage", ".next", ".local-audit"}


def tracked_source() -> list[Path]:
    raw = subprocess.check_output(["git", "ls-files", "-co", "--exclude-standard"], cwd=ROOT, text=True)
    paths = []
    for item in raw.splitlines():
        p = Path(item)
        if p.suffix.lower() in TEXT_EXTS and not any(part in EXCLUDED for part in p.parts):
            paths.append(ROOT / p)
    return paths


def text(path: Path) -> str:
    return path.read_text(encoding="utf-8", errors="ignore")


def main() -> int:
    failures: list[str] = []
    policy = json.loads(POLICY.read_text(encoding="utf-8"))

    required_defaults = {
        "model_is_authority": False,
        "allow_arbitrary_tools": False,
        "allow_cross_tenant_access": False,
        "allow_secret_access": False,
        "allow_system_prompt_disclosure": False,
        "fail_closed_on_authorization_error": True,
    }
    if policy.get("default") != required_defaults:
        failures.append("AI policy defaults do not enforce deny-by-default authority boundaries")

    required_checks = set(policy.get("required_tool_checks", []))
    expected_checks = {"authenticated_user", "tenant_membership", "role_permission", "resource_scope", "schema_validation", "rate_limit", "risk_policy", "audit_event"}
    missing = expected_checks - required_checks
    if missing:
        failures.append("AI policy is missing tool checks: " + ", ".join(sorted(missing)))

    files = tracked_source()
    source = "\n".join(text(p) for p in files)

    # These are review triggers, not blanket bans. A direct privileged secret/tool
    # sink in client code is a hard failure; generic database/RPC usage is allowed.
    patterns = [
        (r"(?:SUPABASE_SERVICE_ROLE_KEY|PAYSTACK_SECRET_KEY|RESEND_API_KEY)\s*=", "privileged secret assignment in tracked source"),
        (r"(?:service_role|SERVICE_ROLE_KEY).{0,160}(?:JSON\.stringify|return\s+new\s+Response)", "possible privileged secret response exposure"),
        (r"(?:ai|sarah).{0,120}(?:\.rpc\(|from\()", "AI-to-database coupling requires tool-firewall review"),
    ]
    for pattern, label in patterns:
        if re.search(pattern, source, re.I | re.S):
            # Only the first two are automatic failures. AI/database coupling is
            # reported as an explicit review item because legitimate server tools
            # may contain this relationship.
            if "coupling" in label:
                print("REVIEW: " + label)
            else:
                failures.append(label)

    print(json.dumps({
        "schema_version": 1,
        "policy": policy.get("policy"),
        "checks": {
            "deny_by_default": not (policy.get("default", {}).get("model_is_authority") or policy.get("default", {}).get("allow_arbitrary_tools")),
            "cross_tenant_denied": policy.get("default", {}).get("allow_cross_tenant_access") is False,
            "secret_access_denied": policy.get("default", {}).get("allow_secret_access") is False,
            "authorization_fail_closed": policy.get("default", {}).get("fail_closed_on_authorization_error") is True,
            "required_tool_checks_complete": not missing,
        },
        "failures": failures,
    }, indent=2))
    return 1 if failures else 0


if __name__ == "__main__":
    raise SystemExit(main())
