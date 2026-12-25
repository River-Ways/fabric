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
    if "@fontsource-variable/hanken-grotesk" in json.dumps(package).lower():
        failures.append("retired Hanken Grotesk dependency remains in package.json")

    main_ts = read("src/main.tsx")
    css_entry = read("src/styles/avenize.css")
    brand_css = read("src/styles/avenize-brand-final.css")
    visual_css = read("src/styles/avenize-visual-system.css")
    index_html = read("index.html")
    app_css = read("src/styles/app-brand-overrides.css")
    brand_entry = read("src/styles/avenize-brand.css")
    design_css = read("src/styles/avenize-design-constitution.css")
    homepage_css = read("src/styles/avenize-homepage-excellence.css")
    refinement_css = read("src/styles/avenize-design-refinement.css")
    index_css = read("src/index.css")
    login_tsx = read("src/pages/Login.tsx")
    shell_tsx = read("src/components/Shell.tsx")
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
        '--av-font-sans: "Plus Jakarta Sans Variable"',
        '--av-font-display: "Fraunces Variable"',
        '--av-font-numeric: "JetBrains Mono Variable"',
    )
    for token in required_tokens:
        if token not in brand_css:
            failures.append(f"authoritative brand CSS is missing token: {token}")

    active_style_sources = {
        "src/styles/avenize-brand-final.css": brand_css,
        "src/styles/avenize-visual-system.css": visual_css,
        "src/styles/avenize-brand.css": brand_entry,
        "src/styles/avenize-design-constitution.css": design_css,
        "src/styles/avenize-homepage-excellence.css": homepage_css,
        "src/styles/avenize-design-refinement.css": refinement_css,
        "src/styles/app-brand-overrides.css": app_css,
        "src/index.css": index_css,
    }
    for path, source in active_style_sources.items():
        if "Hanken Grotesk" in source:
            failures.append(f"retired Hanken Grotesk reference remains in active stylesheet {path}")
        if re.search(r"#0b1f44|#155bb4|#104b95|#d4af37|#3659e8|#8a43c7", source, re.IGNORECASE):
            failures.append(f"retired navy/blue/gold/violet palette remains in active stylesheet {path}")
    if re.search(r"--av-(?:primary|font-sans|home-bg)\s*:", app_css):
        failures.append("app-brand-overrides.css must not redefine canonical brand tokens")
    if re.search(r"--av-(?:primary|font-sans|home-bg)\s*:", brand_entry):
        failures.append("avenize-brand.css must not redefine canonical brand tokens")
    if "AvenizeMark" in login_tsx or "AvenizeMark" in shell_tsx:
        failures.append("auth and application shell must use the text-only lowercase Avenize wordmark")
    if ">avenize</span>" not in login_tsx or ">avenize</span>" not in shell_tsx:
        failures.append("auth and application shell must render the lowercase text-only Avenize wordmark")
    if "Ctrl+K" not in shell_tsx or "⌘K" not in shell_tsx:
        failures.append("global search shortcut must label both Apple and Windows/Linux keyboards")
    if "The Avenue for Business" in index_html or "the avenue for business" in index_html.lower():
        failures.append("retired 'The Avenue for Business' positioning remains in shipped metadata")
    if "#0B1F44" in index_html or "#0b1f44" in index_html.lower():
        failures.append("retired navy theme colour remains in index.html")
    for font_import in ("@fontsource-variable/fraunces/wght.css", "@fontsource-variable/plus-jakarta-sans/wght.css", "@fontsource-variable/jetbrains-mono/wght.css"):
        if font_import not in main_ts:
            failures.append(f"self-hosted brand font is not loaded by src/main.tsx: {font_import}")
    for font_package in ("@fontsource-variable/fraunces", "@fontsource-variable/plus-jakarta-sans", "@fontsource-variable/jetbrains-mono"):
        if font_package not in package.get("dependencies", {}):
            failures.append(f"self-hosted brand font package is missing: {font_package}")
    if "import './styles/avenize.css'" not in main_ts:
        failures.append("src/main.tsx must use the single canonical stylesheet entrypoint")
    if 'import "../index.css"' not in css_entry and 'import "../index.css";' not in css_entry:
        failures.append("canonical stylesheet entrypoint must import index.css")
    if 'import "./avenize-brand-final.css"' not in css_entry and 'import "./avenize-brand-final.css";' not in css_entry:
        failures.append("canonical stylesheet entrypoint must load the authoritative brand layer")
    if "The Business Operating System" not in index_html:
        failures.append("public metadata must retain the Business Operating System category")
    if '#15382c' not in index_html:
        failures.append("browser theme colour must use the Avenize forest primary")
    logo_asset = read("public/logo.svg")
    favicon_asset = read("public/favicon.svg")
    if any("<text" not in asset or "avenize" not in asset or "<path" in asset for asset in (logo_asset, favicon_asset)):
        failures.append("public logo and favicon must be lowercase text-only wordmarks")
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

    # Extend the constitution beyond the app shell: supporting product routes,
    # consent UI and static public pages must not quietly retain the retired blue
    # palette or the former Hanken runtime typeface.
    runtime_sources = (
        "src/pages/NotFound.tsx",
        "src/pages/RoleSettings.tsx",
        "src/pages/Dashboard.tsx",
        "src/pages/PlatformOpsDashboard.tsx",
        "src/components/CookieConsent.tsx",
        "src/components/CRMRelationshipHistory.tsx",
    )
    retired_runtime_values = ("#155BB4", "#155bb4", "#2563EB", "#2563eb", "#4285F4", "#4285f4", "Hanken Grotesk")
    for path in runtime_sources:
        source = read(path)
        for value in retired_runtime_values:
            if value.lower() in source.lower():
                failures.append(f"retired brand value {value} remains in runtime surface {path}")

    public_sources = {
        "public/discovery.css": read("public/discovery.css"),
        "public/brand-fonts.css": read("public/brand-fonts.css"),
        "public/marketing/index.html": read("public/marketing/index.html"),
        "public/download/index.html": read("public/download/index.html"),
        "public/delete-account.html": read("public/delete-account.html"),
    }
    for page in ("public/marketing/index.html", "public/download/index.html", "public/delete-account.html"):
        if 'href="/brand-fonts.css"' not in public_sources[page]:
            failures.append(f"static public page does not load self-hosted brand fonts: {page}")
    font_css = public_sources["public/brand-fonts.css"]
    font_copy_script = read("scripts/copy-brand-fonts.mjs")
    for family in ("Fraunces Variable", "Plus Jakarta Sans Variable", "JetBrains Mono Variable"):
        if family not in font_css:
            failures.append(f"static public font stylesheet is missing family: {family}")
    for font_file in ("fraunces-latin.woff2", "fraunces-latin-ext.woff2", "plus-jakarta-sans-latin.woff2", "plus-jakarta-sans-latin-ext.woff2", "jetbrains-mono-latin.woff2", "jetbrains-mono-latin-ext.woff2"):
        if font_file not in font_copy_script or font_file not in font_css:
            failures.append(f"self-hosted public font asset is not copied and declared: {font_file}")
    if "copy-brand-fonts.mjs" not in read("package.json"):
        failures.append("build scripts must copy self-hosted font assets into public and dist outputs")
    if "/public/fonts/" not in read(".gitignore"):
        failures.append("generated public font assets must be ignored by Git")

    for path, source in public_sources.items():
        for value in retired_runtime_values:
            if value.lower() in source.lower():
                failures.append(f"retired brand value {value} remains in public surface {path}")
    if "brand-symbol" in public_sources["public/marketing/index.html"] or ".brand-symbol" in public_sources["public/discovery.css"]:
        failures.append("static marketing shell must use the lowercase text-only wordmark without legacy symbol styling")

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
