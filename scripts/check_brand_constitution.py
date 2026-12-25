#!/usr/bin/env python3
"""Avenize Brand Constitution v4 — enforce the approved forest-led identity."""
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


def fail(message: str, failures: list[str]) -> None:
    failures.append(message)


def check_runtime_identity() -> list[str]:
    failures: list[str] = []
    runtime_dirs = [ROOT / "src/pages", ROOT / "src/components", ROOT / "src/lib", ROOT / "src/hooks"]
    prohibited = (
        "#8B5CF6", "#6366F1", "bg-purple-", "text-purple-", "border-purple-",
        "from-purple-", "via-purple-", "to-purple-", "bg-violet-", "text-violet-",
        "border-violet-", "from-violet-", "via-violet-", "to-violet-",
    )
    for base in runtime_dirs:
        if not base.exists():
            continue
        for path in sorted(base.rglob("*.tsx")) + sorted(base.rglob("*.ts")):
            content = path.read_text(encoding="utf-8", errors="ignore")
            for token in prohibited:
                if token.lower() in content.lower():
                    failures.append(f"retired runtime identity token {token} found in {path.relative_to(ROOT)}")
            if re.search(r"Google Sans|Geist(?: Sans| Mono)?|Hanken Grotesk", content, re.IGNORECASE):
                failures.append(f"retired font runtime reference found in {path.relative_to(ROOT)}")
    return sorted(set(failures))


def main() -> int:
    failures: list[str] = []
    try:
        package = json.loads(read("package.json"))
        vercel = json.loads(read("vercel.json"))
    except (OSError, json.JSONDecodeError) as exc:
        print(f"ERROR: required configuration cannot be read: {exc}")
        return 1

    main_ts = read("src/main.tsx")
    css_entry = read("src/styles/avenize.css")
    brand_css = read("src/styles/avenize-brand-final.css")
    index_html = read("index.html")
    wordmark_component = read("src/components/AvenizeMark.tsx")
    logo_asset = read("public/logo.svg")
    favicon_asset = read("public/favicon.svg")
    discovery_css = read("public/discovery.css")
    marketing_home = read("public/marketing/index.html")
    marketing_shell = read("scripts/normalize-marketing-shells.mjs")
    legacy_design_doc = read("docs/constitution/AVENIZE_DESIGN_CONSTITUTION.md")
    manifest = json.loads(read("public/manifest.json"))
    android_colors = read("android/app/src/main/res/values/colors.xml")
    android_strings = read("android/app/src/main/res/values/strings.xml")
    ios_info = read("ios/App/App/Info.plist")
    mobile_assets = read("scripts/generate-mobile-assets.mjs")
    mobile_workflow = read(".github/workflows/mobile-native-build.yml")
    cloudflare_workflow = read_if_exists(".github/workflows/cloudflare-production.yml")
    wrangler = read("wrangler.jsonc")

    if "@fontsource-variable/hanken-grotesk/wght.css" in main_ts:
        fail("src/main.tsx still loads the retired Hanken font", failures)
    if "@fontsource-variable/hanken-grotesk" in json.dumps(package):
        fail("package.json still depends on the retired Hanken font", failures)
    if "hanken-grotesk" in read("package-lock.json") or "hanken-grotesk" in read("deno.lock"):
        fail("a package lockfile still retains the retired Hanken font", failures)
    for fragment in (
        "--av-brand-forest: #12372A",
        "--av-brand-gold: #D9A21B",
        "--av-brand-obsidian: #101614",
        "--av-brand-slate: #55615C",
        "--av-brand-emerald: #0F7A55",
        '--av-font-display: "Fraunces"',
        '--av-font-sans: "Plus Jakarta Sans"',
        '--av-font-numeric: "JetBrains Mono"',
        "--av-primary: #12372A",
        "--av-surface: #F5F1E6",
        "--av-text: #101614",
        "--av-motion-structural: 280ms",
        "--av-motion-emphasis: 360ms",
    ):
        if fragment not in brand_css:
            fail(f"canonical brand CSS missing v4 token: {fragment}", failures)

    if "avenize — The Business Operating System" not in index_html:
        fail("index.html must use the lowercase avenize identity and approved category", failures)
    if "The Avenue for Business" in index_html or "the avenue for business" in index_html.lower():
        fail("retired Avenue for Business brand line remains in index.html", failures)
    if 'content="#12372A"' not in index_html:
        fail("index.html theme color must use the forest brand", failures)
    if "Text-only lowercase" not in wordmark_component or ">avenize</text>" not in wordmark_component:
        fail("AvenizeMark must render the lowercase text-only wordmark", failures)
    for label, asset in (("public/logo.svg", logo_asset), ("public/favicon.svg", favicon_asset)):
        if ">avenize</text>" not in asset or "<path" in asset or "<linearGradient" in asset:
            fail(f"{label} must be a text-only avenize wordmark without a symbol or gradient", failures)
    if manifest.get("short_name") != "avenize" or manifest.get("theme_color") != "#12372A":
        fail("PWA manifest must use lowercase avenize and the forest theme", failures)

    if "Hanken Grotesk" in discovery_css or "hanken-grotesk" in discovery_css:
        fail("public/discovery.css still references the retired Hanken font", failures)
    if '--av-public-accent: #12372A' not in discovery_css or '"Plus Jakarta Sans"' not in discovery_css:
        fail("static public stylesheet must use the forest accent and current interface font stack", failures)
    if '<span class="brand-symbol">' in marketing_home or "AVENIZE" in marketing_home or "Avenize" in marketing_home:
        fail("static marketing homepage must use a lowercase text-only wordmark", failures)
    if 'aria-label="avenize home">avenize</a>' not in marketing_shell:
        fail("static marketing shell must use the lowercase text-only wordmark", failures)
    if r"html.replace(/\\b(?:AVENIZE|Avenize)\\b/g, 'avenize')" not in marketing_shell:
        fail("static marketing shell must normalize legacy capitalization before publishing", failures)
    if "Superseded" not in legacy_design_doc or "AVENIZE_VISUAL_SYSTEM_V4.md" not in legacy_design_doc:
        fail("legacy design constitution must remain a superseded pointer to v4", failures)
    for public_page in sorted((ROOT / "public").rglob("*.html")):
        page_content = public_page.read_text(encoding="utf-8", errors="ignore")
        if re.search(r"\\b(?:AVENIZE|Avenize)\\b", page_content):
            fail(f"capitalized legacy brand reference remains in {public_page.relative_to(ROOT)}", failures)
    if "#12372A" not in android_colors or "#D9A21B" not in android_colors:
        fail("Android theme colors must use the forest and solar-gold identity", failures)
    if '<string name="app_name">avenize</string>' not in android_strings:
        fail("Android launcher name must use lowercase avenize", failures)
    if "<key>CFBundleDisplayName</key>\n  <string>avenize</string>" not in ios_info:
        fail("iOS display name must use lowercase avenize", failures)
    if "AppIcon-512@2x.png" not in mobile_assets or "splash-2732x2732.png" not in mobile_assets:
        fail("mobile asset generator must emit the iOS wordmark app icon and splash assets", failures)
    if mobile_workflow.count("node scripts/generate-mobile-assets.mjs") < 2:
        fail("Android and iOS native build jobs must regenerate text-only wordmark assets", failures)

    if "import './styles/avenize.css'" not in main_ts:
        fail("src/main.tsx must use the single canonical stylesheet entrypoint", failures)
    if 'import "./avenize-brand-final.css"' not in css_entry:
        fail("canonical stylesheet entrypoint must load the final brand layer", failures)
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

    print("=== Avenize Brand Constitution v4 ===")
    print("identity: lowercase avenize")
    print("palette: forest / parchment / obsidian / slate / emerald / solar gold")
    print("type: Fraunces / Plus Jakarta Sans / JetBrains Mono stacks")
    print("motion: deliberate, reduced-motion aware")
    print("production route: Cloudflare; Vercel Git deployments disabled")

    failures.extend(check_runtime_identity())
    if failures:
        print("\nBRAND CONSTITUTION VIOLATIONS:")
        for failure in failures:
            print(f"  ✗ {failure}")
        return 1
    print("PASS: Avenize Brand Constitution v4 is enforced.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
