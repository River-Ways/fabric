#!/usr/bin/env python3
"""Avenize Brand Constitution v4 — enforce the current runtime identity."""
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
        lock = json.loads(read("package-lock.json"))
        vercel = json.loads(read("vercel.json"))
    except (OSError, json.JSONDecodeError) as exc:
        print(f"ERROR: cannot read required configuration: {exc}")
        return 1

    main_ts = read("src/main.tsx")
    brand_css = read("src/styles/avenize-brand-final.css")
    app_css = read("src/styles/app-brand-overrides.css")
    token_css = read("src/styles/avenize-brand.css")
    index_html = read("index.html")
    css_entry = read("src/styles/avenize.css")
    wrangler = read("wrangler.jsonc")
    workflow = read_if_exists(".github/workflows/cloudflare-production.yml")

    required = {
        "forest primary": "--av-primary: #12372A",
        "parchment surface": "--av-surface: #F5F1E6",
        "obsidian text": "--av-text: #101614",
        "emerald status": "--av-success: #0F7A55",
        "solar gold accent": "--av-accent: #D9A21B",
        "display typography": '--av-font-display: "Fraunces Variable", "Newsreader"',
        "product typography": '--av-font-sans: "Plus Jakarta Sans Variable", "Plus Jakarta Sans", Inter',
        "technical typography": '--av-font-numeric: "JetBrains Mono Variable", "JetBrains Mono"',
    }
    for label, fragment in required.items():
        if fragment not in brand_css:
            failures.append(f"canonical brand layer is missing {label}: {fragment}")

    for retired_token in ("--av-brand-navy", "--av-mark-blue", "--av-mark-cyan"):
        if retired_token in brand_css + app_css + token_css:
            failures.append(f"retired brand token remains in canonical CSS: {retired_token}")

    for path, content in {
        "src/styles/avenize-brand-final.css": brand_css,
        "src/styles/app-brand-overrides.css": app_css,
    }.items():
        for retired in ("#0B1F44", "#086CFF", "#0ED7FF", "#D4AF37", "Hanken Grotesk", "Geist"):
            if retired.lower() in content.lower():
                failures.append(f"retired identity value {retired} remains in {path}")

    if "@fontsource-variable/hanken-grotesk" in package.get("dependencies", {}):
        failures.append("package.json still depends on retired Hanken Grotesk")
    if "node_modules/@fontsource-variable/hanken-grotesk" in lock.get("packages", {}):
        failures.append("package-lock.json still contains retired Hanken Grotesk")
    if "hanken-grotesk" in main_ts.lower() or "geist" in main_ts.lower():
        failures.append("src/main.tsx still imports a retired runtime font")
    for font_package in (
        "@fontsource-variable/fraunces",
        "@fontsource-variable/plus-jakarta-sans",
        "@fontsource-variable/jetbrains-mono",
    ):
        if package.get("dependencies", {}).get(font_package) != "6.0.0":
            failures.append(f"approved self-hosted font package missing or wrong version: {font_package}")
        if font_package not in main_ts:
            failures.append(f"approved self-hosted font stylesheet is not imported: {font_package}")
    if re.search(r"fonts\.(?:googleapis|gstatic)\.com", brand_css + app_css + index_html, re.I):
        failures.append("third-party font network loading is prohibited")

    if 'import "../index.css"' not in css_entry or 'import "./avenize-brand-final.css"' not in css_entry:
        failures.append("canonical stylesheet entrypoint must load foundation before final brand overrides")
    if "The Avenue for Business" in index_html:
        failures.append("retired public brand line remains in index.html")
    if 'content="#12372A"' not in index_html:
        failures.append("index.html theme-color must use Forest #12372A")
    if "avenize" not in read("AVENIZE-BRAND-CONSTITUTION.md"):
        failures.append("governing constitution must define the lowercase wordmark")
    if vercel.get("git", {}).get("deploymentEnabled") is not False:
        failures.append("vercel.json must keep Git deployments disabled")
    if vercel.get("github", {}).get("autoAlias") is not False:
        failures.append("vercel.json must keep automatic aliases disabled")
    if package.get("scripts", {}).get("deploy") != "npm run deploy:cloudflare":
        failures.append("deploy script must target Cloudflare")
    if '"name": "avenize"' not in wrangler or '"main": "./cloudflare/worker.ts"' not in wrangler:
        failures.append("Wrangler must retain the canonical Avenize Worker entrypoint")
    if workflow and (
        "workflow_dispatch:" not in workflow
        or "inputs.confirm" not in workflow
        or "github.ref == 'refs/heads/main'" not in workflow
        or "inputs.confirm == 'PROMOTE'" not in workflow
    ):
        failures.append("Cloudflare production promotion must remain explicit and manual")

    print("=== Avenize Brand Constitution v4 ===")
    print("identity: lowercase avenize")
    print("palette: forest / parchment / obsidian / slate / emerald / solar gold")
    print("typography: Fraunces / Newsreader · Plus Jakarta Sans / Inter · JetBrains Mono")
    print("release path: explicit Cloudflare promotion; Vercel Git deployments disabled")
    if failures:
        print("\nBRAND CONSTITUTION VIOLATIONS:")
        for failure in failures:
            print(f"  ✗ {failure}")
        return 1
    print("PASS: current Avenize identity is enforced.")
    return 0

if __name__ == "__main__":
    sys.exit(main())
