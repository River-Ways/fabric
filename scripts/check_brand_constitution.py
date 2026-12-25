#!/usr/bin/env python3
"""Enforce Avenize Brand Constitution v4 on active first-party runtime surfaces."""
from __future__ import annotations
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CONSTITUTION = ROOT / "docs/constitution/AVENIZE_BRAND_CONSTITUTION.md"

def read(path: str) -> str:
    return (ROOT / path).read_text(encoding="utf-8", errors="ignore")

def main() -> int:
    failures: list[str] = []
    if not CONSTITUTION.exists():
        failures.append("active Brand Constitution v4 is missing")
        constitution = ""
    else:
        constitution = CONSTITUTION.read_text(encoding="utf-8")
    for token in ("#12372A", "#F5F1E6", "#101614", "#55615C", "#0F7A55", "#D9A21B", "lowercase text-only"):
        if token.lower() not in constitution.lower():
            failures.append(f"constitution missing {token}")

    for retired_path in ("AVENIZE-BRAND-CONSTITUTION.md", "Avenize-Brand-Guidelines.md"):
        if (ROOT / retired_path).exists():
            failures.append(f"retired root brand authority must stay deleted: {retired_path}")

    package_json = read("package.json")
    font_asset = ROOT / "public/fonts/inter-latin.woff2"
    if "@fontsource-variable/hanken-grotesk" in package_json.lower():
        failures.append("retired Hanken font package remains in package.json")
    if not font_asset.exists():
        failures.append("self-hosted Inter font asset is missing")

    surfaces = {
        "src/main.tsx": read("src/main.tsx"),
        "src/styles/avenize-brand.css": read("src/styles/avenize-brand.css"),
        "src/styles/app-brand-overrides.css": read("src/styles/app-brand-overrides.css"),
        "src/styles/avenize-brand-final.css": read("src/styles/avenize-brand-final.css"),
        "src/styles/avenize-visual-system.css": read("src/styles/avenize-visual-system.css"),
        "index.html": read("index.html"),
        "public/discovery.css": read("public/discovery.css"),
        "public/marketing/index.html": read("public/marketing/index.html"),
        "src/components/AvenizeMark.tsx": read("src/components/AvenizeMark.tsx"),
        "src/pages/LandingCanonical.tsx": read("src/pages/LandingCanonical.tsx"),
        "src/styles/avenize-homepage-excellence.css": read("src/styles/avenize-homepage-excellence.css"),
        "src/styles/avenize-design-constitution.css": read("src/styles/avenize-design-constitution.css"),
        "public/logo.svg": read("public/logo.svg"),
        "public/favicon.svg": read("public/favicon.svg"),
    }
    all_runtime = "\n".join(surfaces.values())
    for token in ("#12372A", "#F5F1E6", "#101614", "#55615C", "#0F7A55", "#D9A21B"):
        if token.lower() not in all_runtime.lower():
            failures.append(f"active runtime is missing canonical token {token}")

    retired = ("hanken-grotesk", "hanken grotesk", "#0b1f44", "#086cff", "#0ed7ff", "the avenue for business", "brand-symbol")
    for path, content in surfaces.items():
        for token in retired:
            if token in content.lower():
                failures.append(f"retired identity {token!r} remains in active surface {path}")

    if "font-family:inter" not in surfaces["src/styles/avenize-brand.css"].replace(" ", "").lower():
        failures.append("runtime must declare the self-hosted Inter product font")

    wordmark = surfaces["src/components/AvenizeMark.tsx"]
    if "avenize" not in wordmark or "<svg" in wordmark or "AvenizeMark" not in wordmark:
        failures.append("AvenizeMark must render the lowercase text-only wordmark")
    for path in ("public/logo.svg", "public/favicon.svg"):
        asset = surfaces[path].lower()
        if "<text" not in asset or "avenize" not in asset or "<path" in asset:
            failures.append(f"{path} must be a text-only lowercase wordmark asset")

    index = surfaces["index.html"]
    manifest = read("public/manifest.json")
    if 'content="#12372A"' not in index:
        failures.append("HTML theme colour must use forest green")
    if '"theme_color": "#12372A"' not in manifest:
        failures.append("PWA theme colour must use forest green")
    if "AVENIZE" in surfaces["public/marketing/index.html"]:
        failures.append("static marketing shell must use lowercase avenize wordmark")
    landing = surfaces["src/pages/LandingCanonical.tsx"]
    if "AVENIZE" in landing or "av-home-nav__brand-mark" in landing or "av-home-nav__brand-type" in landing:
        failures.append("React landing page must use the lowercase text-only wordmark without a legacy descriptor")
    for token in ("#0b1f44", "#086cff", "#0ed7ff", "#101114", "#111214", "av-home-nav__brand-mark", "av-home-nav__brand-type"):
        if token in surfaces["src/styles/avenize-homepage-excellence.css"].lower():
            failures.append(f"legacy landing identity token remains: {token}")
    for token in ("--av-brand-navy", "--av-mark-navy", "--av-mark-blue", "--av-mark-cyan"):
        if token in surfaces["src/styles/avenize-design-constitution.css"]:
            failures.append(f"obsolete brand compatibility token remains: {token}")

    wrangler = read("wrangler.jsonc")
    if '"name": "avenize"' not in wrangler:
        failures.append("Cloudflare Worker identity must remain avenize")

    try:
        vercel = json.loads(read("vercel.json"))
        if vercel.get("git", {}).get("deploymentEnabled") is not False:
            failures.append("Vercel Git deployments must remain disabled")
        if vercel.get("github", {}).get("autoAlias") is not False:
            failures.append("Vercel Git auto-aliasing must remain disabled")
    except Exception as exc:
        failures.append(f"cannot validate Vercel deployment guard: {exc}")

    print("=== Avenize Brand Constitution v4 ===")
    print("identity: forest / parchment / obsidian / emerald / solar gold")
    print("wordmark: lowercase text-only avenize")
    print("runtime: app + static marketing + PWA + mobile assets")
    if failures:
        print("\nBRAND CONSTITUTION VIOLATIONS:")
        for failure in failures:
            print(f"  ✗ {failure}")
        return 1
    print("PASS: Avenize Brand Constitution v4 is enforced.")
    return 0

if __name__ == "__main__":
    sys.exit(main())
