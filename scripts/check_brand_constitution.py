#!/usr/bin/env python3
"""Avenize brand constitution gate.

The active identity is forest green, obsidian/slate and warm parchment, with
emerald positive states and restrained solar-gold accents. Historical material
may retain retired names for provenance; shipped runtime sources may not.
"""
from __future__ import annotations

import json
import re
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
    visual_css = read("src/styles/avenize-visual-system.css")
    index_html = read("index.html")
    app_css = read("src/styles/app-brand-overrides.css")
    cloudflare_workflow = read_if_exists(".github/workflows/cloudflare-production.yml")
    wrangler = read("wrangler.jsonc")

    required_tokens = (
        "--av-primary: #15382c",
        "--av-primary-hover: #1e4d3d",
        "--av-surface: #fcfbf8",
        "--av-surface-2: #f0eee7",
        "--av-home-bg: #f6f3ec",
        "--av-text: #111615",
        "--av-text-secondary: #3d4845",
        "--av-success: #1b7f5c",
        "--av-accent: #c9972c",
        '--av-font-sans: "Plus Jakarta Sans"',
        "--av-font-display: Fraunces",
        '--av-font-numeric: "JetBrains Mono"',
    )
    for token in required_tokens:
        if token not in brand_css:
            failures.append(f"authoritative brand CSS is missing token: {token}")

    if "Hanken Grotesk" in main_ts or "Hanken Grotesk" in brand_css or "Hanken Grotesk" in visual_css:
        failures.append("retired Hanken Grotesk font remains in the active runtime typography")
    if "The Avenue for Business" in index_html or "the avenue for business" in index_html.lower():
        failures.append("retired 'The Avenue for Business' positioning remains in shipped metadata")
    if "#0B1F44" in index_html or "#0b1f44" in index_html.lower():
        failures.append("retired navy theme colour remains in index.html")
    if "import './styles/avenize.css'" not in main_ts:
        failures.append("src/main.tsx must use the single canonical stylesheet entrypoint")
    if 'import "../index.css"' not in css_entry and 'import "../index.css";' not in css_entry:
        failures.append("canonical stylesheet entrypoint must import index.css")
    if 'import "./avenize-brand-final.css"' not in css_entry and 'import "./avenize-brand-final.css";' not in css_entry:
        failures.append("canonical stylesheet entrypoint must load the authoritative brand layer")
    if "The Business Operating System" not in index_html:
        failures.append("public metadata must retain the Business Operating System category")
    if "var(--av-font-display)" not in visual_css or "var(--av-font-numeric)" not in visual_css:
        failures.append("visual system must consume the canonical display and numeric font tokens")

    if vercel.get("git", {}).get("deploymentEnabled") is not False:
        failures.append("vercel.json must keep Git deployments disabled")
    if vercel.get("github", {}).get("autoAlias") is not False:
        failures.append("vercel.json must keep automatic Git aliases disabled")
    if package.get("scripts", {}).get("deploy") != "npm run deploy:cloudflare":
        failures.append("package.json deploy script must target Cloudflare")
    if '"name": "avenize"' not in wrangler or '"main": "./cloudflare/worker.ts"' not in wrangler:
        failures.append("wrangler.jsonc must keep the canonical Avenize Worker entrypoint")
    if cloudflare_workflow:
        if "workflow_dispatch:" not in cloudflare_workflow or "inputs.confirm" not in cloudflare_workflow:
            failures.append("Cloudflare production promotion must remain explicit/manual")
        if "github.ref == 'refs/heads/main'" not in cloudflare_workflow or "inputs.confirm == 'PROMOTE'" not in cloudflare_workflow:
            failures.append("Cloudflare production promotion must remain restricted to main + PROMOTE")

    prohibited = ("#8B5CF6", "#6366F1", "bg-purple-", "text-purple-", "border-purple-", "bg-violet-", "text-violet-", "border-violet-")
    for base in (ROOT / "src/pages", ROOT / "src/components", ROOT / "src/lib", ROOT / "src/hooks"):
        if not base.exists():
            continue
        for path in sorted(base.rglob("*.tsx")) + sorted(base.rglob("*.ts")):
            source = path.read_text(encoding="utf-8", errors="ignore")
            for token in prohibited:
                if token.lower() in source.lower():
                    failures.append(f"retired runtime identity token {token} found in {path.relative_to(ROOT)}")

    print("=== Avenize Brand Constitution gate ===")
    print("identity: forest / obsidian / parchment")
    print("status: emerald; precision accent: solar gold")
    print("type system: Plus Jakarta Sans / Fraunces / JetBrains Mono")
    print("deployment guard: Cloudflare explicit promotion; Vercel Git disabled")
    if failures:
        print("\nBRAND CONSTITUTION VIOLATIONS:")
        for failure in failures:
            print(f"  ✗ {failure}")
        return 1
    print("PASS: active brand tokens and release boundaries are enforced.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
