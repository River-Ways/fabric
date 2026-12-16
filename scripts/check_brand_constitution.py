#!/usr/bin/env python3
"""Avenize brand governance and production-route gate.

This gate protects the current approved strategic/design governance and
production safeguards without freezing an unapproved visual identity.

It checks:
- semantic brand token roles and one canonical stylesheet entrypoint;
- the presence of a single font-token abstraction (not a specific typeface);
- current Avenize Brand Standard references in design governance;
- Cloudflare as the production serving path;
- Vercel Git deployments disabled.

It intentionally does not hard-code a proposed tagline, palette, logo or
typeface. Those become enforceable only after explicit identity approval.
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def read(path: str) -> str:
    return (ROOT / path).read_text(encoding="utf-8", errors="ignore")


def read_if_exists(path: str) -> str:
    try:
        return read(path)
    except OSError:
        return ""


def fail(message: str, failures: list[str]) -> None:
    failures.append(message)


def main() -> int:
    failures: list[str] = []

    try:
        package = json.loads(read("package.json"))
        vercel = json.loads(read("vercel.json"))
    except (OSError, json.JSONDecodeError) as exc:
        print(f"ERROR: cannot read required configuration: {exc}")
        return 1

    main_ts = read("src/main.tsx")
    css_entry = read("src/styles/avenize.css")
    brand_css = read("src/styles/avenize-brand-final.css")
    design_constitution = read("docs/constitution/AVENIZE_DESIGN_CONSTITUTION.md")
    brand_standard = read("docs/brand/AVENIZE_BRAND_STANDARD_1.0.md")
    cloudflare_workflow = read_if_exists(".github/workflows/cloudflare-production.yml")
    wrangler = read("wrangler.jsonc")

    # The typeface and palette remain open for research. Components must
    # consume semantic roles, while the actual values remain replaceable.
    required_tokens = (
        "--av-font-sans:",
        "--av-primary:",
        "--av-surface:",
        "--av-text:",
        "--av-border:",
        "--av-success:",
        "--av-warning:",
        "--av-danger:",
        "--av-info:",
    )
    for token in required_tokens:
        if token not in brand_css:
            fail(f"canonical brand CSS is missing semantic token role {token}", failures)

    if "@fontsource-variable/hanken-grotesk/wght.css" not in main_ts:
        fail("current self-hosted font entrypoint is missing; preserve a valid font loading strategy during identity research", failures)

    if "import './styles/avenize.css'" not in main_ts:
        fail("src/main.tsx must use the single canonical stylesheet entrypoint", failures)
    if (
        'import "../index.css"' not in css_entry
        or 'import "./avenize-brand-final.css"' not in css_entry
        or css_entry.find('import "../index.css"') > css_entry.find('import "./avenize-brand-final.css"')
    ):
        fail("canonical stylesheet entrypoint must load index.css before runtime brand overrides", failures)

    if "AVENIZE_BRAND_STANDARD_1.0.md" not in design_constitution:
        fail("design constitution must defer strategic authority to Avenize Brand Standard 1.0", failures)
    if "The Home of Human Progress" not in brand_standard:
        fail("Avenize Brand Standard must define The Home of Human Progress", failures)

    if vercel.get("git", {}).get("deploymentEnabled") is not False:
        fail("vercel.json must set git.deploymentEnabled=false", failures)
    if vercel.get("github", {}).get("autoAlias") is not False:
        fail("vercel.json must set github.autoAlias=false", failures)
    if package.get("scripts", {}).get("deploy") != "npm run deploy:cloudflare":
        fail("package.json deploy script must target Cloudflare", failures)
    if '"name": "avenize"' not in wrangler or '"main": "./cloudflare/worker.ts"' not in wrangler:
        fail("wrangler.jsonc must keep the canonical Avenize Worker entrypoint", failures)

    if cloudflare_workflow:
        if "workflow_dispatch:" not in cloudflare_workflow or "inputs.confirm" not in cloudflare_workflow:
            fail("Cloudflare production promotion must remain explicit/manual", failures)
        if "github.ref == 'refs/heads/main'" not in cloudflare_workflow or "inputs.confirm == 'PROMOTE'" not in cloudflare_workflow:
            fail("Cloudflare production promotion must remain restricted to main + PROMOTE", failures)

    print("=== Avenize Brand Governance gate ===")
    print("strategy: The Home of Human Progress")
    print("visual identity: open pending evidence and explicit approval")
    print("implementation: semantic tokens and canonical stylesheet entrypoint")
    print("production route: Cloudflare; Vercel Git deployments disabled")

    if failures:
        print("\nBRAND GOVERNANCE VIOLATIONS:")
        for failure in failures:
            print(f"  ✗ {failure}")
        return 1

    print("PASS: Avenize brand governance and production safeguards are present.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
