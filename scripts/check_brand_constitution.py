#!/usr/bin/env python3
"""Avenize Brand Constitution — runtime identity and release-route gate.

This gate protects the approved Avenize identity:
- Internal ambition only: The Home of Human Progress
- Public tagline: Your business, in clear view.
- Forest / parchment / obsidian / slate / emerald / solar-gold palette
- Fraunces / Plus Jakarta Sans / JetBrains Mono typography
- lowercase text-only avenize wordmark; no standalone icon
- Cloudflare Worker as the primary production serving path
- Vercel deployments disabled until an isolated preview backend exists

It deliberately checks effective brand files instead of historical design notes
or agent skills, which may contain retired references for provenance.
"""
from __future__ import annotations

import json
import re
import sys
from pathlib import Path
from urllib.parse import urlsplit

ROOT = Path(__file__).resolve().parent.parent


def read(path: str) -> str:
    return (ROOT / path).read_text(encoding="utf-8", errors="ignore")


def read_if_exists(path: str) -> str:
    """Read an optional file.

    Cloudflare Worker is the primary production host. Its manual main + PROMOTE
    workflow is required for release. Vercel deployments remain disabled until an isolated preview backend exists.
    """
    try:
        return read(path)
    except OSError:
        return ""


def csp_allows_origin(policy: str, directive: str, expected_origin: str) -> bool:
    expected = urlsplit(expected_origin)
    for entry in policy.split(";"):
        parts = entry.strip().split()
        if not parts or parts[0] != directive:
            continue
        for source in parts[1:]:
            parsed = urlsplit(source)
            if (
                parsed.scheme == expected.scheme == "https"
                and parsed.netloc == expected.netloc
                and parsed.path in ("", "/")
                and not parsed.query
                and not parsed.fragment
                and not parsed.username
                and not parsed.password
            ):
                return True
    return False


def fail(message: str, failures: list[str]) -> None:
    failures.append(message)


def check_runtime_identity() -> list[str]:
    """Scan shipped application source for retired visual identity patterns."""
    failures: list[str] = []
    runtime_dirs = [ROOT / "src/pages", ROOT / "src/components", ROOT / "src/lib", ROOT / "src/hooks"]
    prohibited = ("#8B5CF6", "#6366F1", "bg-purple-", "text-purple-", "border-purple-", "from-purple-", "via-purple-", "to-purple-", "bg-violet-", "text-violet-", "border-violet-", "from-violet-", "via-violet-", "to-violet-")
    for base in runtime_dirs:
        if not base.exists():
            continue
        for path in sorted(base.rglob("*.tsx")) + sorted(base.rglob("*.ts")):
            text = path.read_text(encoding="utf-8", errors="ignore")
            for token in prohibited:
                if token.lower() in text.lower():
                    failures.append(f"retired runtime identity token {token} found in {path.relative_to(ROOT)}")
            if re.search(r"Hanken Grotesk|Google Sans|Geist(?: Sans| Mono)?", text, re.IGNORECASE):
                failures.append(f"retired typeface reference found in {path.relative_to(ROOT)}")
            if re.search(r'<AvenizeMark[^>]*/>\s*<span[^>]*>\s*Avenize\s*</span>', text):
                failures.append(f"duplicate Avenize wordmark lockup found in {path.relative_to(ROOT)}")
    return sorted(set(failures))


def main() -> int:
    failures: list[str] = []

    try:
        package = json.loads(read("package.json"))
    except (OSError, json.JSONDecodeError) as exc:
        print(f"ERROR: cannot read package.json: {exc}")
        return 1

    try:
        vercel = json.loads(read("vercel.json"))
    except (OSError, json.JSONDecodeError) as exc:
        print(f"ERROR: cannot read vercel.json: {exc}")
        return 1

    brand_doc = read("docs/constitution/AVENIZE_BRAND_CONSTITUTION.md")
    main_ts = read("src/main.tsx")
    css_entry = read("src/styles/avenize.css")
    brand_css = read("src/styles/avenize-brand-final.css")
    app_css = read("src/styles/app-brand-overrides.css")
    index_html = read("index.html")
    wordmark_component = read("src/components/AvenizeMark.tsx")
    logo_svg = read("public/logo.svg")
    brand_mark_svg = read("public/brand/avenize-mark.svg")
    brand_mark_mono_svg = read("public/brand/avenize-mark-mono.svg")
    favicon_svg = read("public/favicon.svg")
    manifest = read("public/manifest.json")
    public_css = read("public/discovery.css")
    base_brand_css = read("src/styles/avenize-brand.css")
    homepage_css = read("src/styles/avenize-homepage-excellence.css")
    base_index_css = read("src/index.css")
    marketing_html = read("public/marketing/index.html")
    cloudflare_workflow = read_if_exists(".github/workflows/cloudflare-production.yml")
    wrangler = read("wrangler.jsonc")

    for token in ("The Home of Human Progress", "#12372A", "#F5F1E6", "#101614", "#55615C", "#0F7A55", "#D9A21B", "lowercase text-only", "Fraunces Variable", "Plus Jakarta Sans Variable", "JetBrains Mono Variable"):
        if token.lower() not in brand_doc.lower():
            fail(f"active Brand Constitution v4 is missing {token}", failures)
    if "do not use" not in brand_doc.lower() or "the avenue for business" not in brand_doc.lower():
        fail("active Brand Constitution must explicitly reject the legacy Avenue for Business positioning", failures)
    for retired_path in ("AVENIZE-BRAND-CONSTITUTION.md", "Avenize-Brand-Guidelines.md", "docs/constitution/AVENIZE_VISUAL_SYSTEM_V1.md"):
        if (ROOT / retired_path).exists():
            fail(f"superseded legacy brand authority must be deleted: {retired_path}", failures)

    deps = package.get("dependencies", {})
    required_fonts = {
        "@fontsource-variable/fraunces": "5.3.2",
        "@fontsource-variable/plus-jakarta-sans": "5.3.1",
        "@fontsource-variable/jetbrains-mono": "5.3.1",
    }
    for font_package, version in required_fonts.items():
        if deps.get(font_package) != version:
            fail(f"package.json must pin {font_package} to {version}", failures)
    required_font_imports = (
        "@fontsource-variable/fraunces/wght.css",
        "@fontsource-variable/plus-jakarta-sans/wght.css",
        "@fontsource-variable/jetbrains-mono/wght.css",
    )
    for font_import in required_font_imports:
        if font_import not in main_ts:
            fail(f"src/main.tsx must load the self-hosted font: {font_import}", failures)
    for token in (
        "Plus Jakarta Sans Variable",
        "Fraunces Variable",
        "JetBrains Mono Variable",
    ):
        if token not in brand_css:
            fail(f"the canonical brand CSS must define the approved typeface token: {token}", failures)
    for path, text in {
        "src/main.tsx": main_ts,
        "src/styles/avenize-brand-final.css": brand_css,
        "src/styles/app-brand-overrides.css": app_css,
        "index.html": index_html,
    }.items():
        if re.search(r"Google Sans", text, re.IGNORECASE):
            fail(f"retired Google Sans runtime reference found in {path}", failures)

    if "<svg" in wordmark_component.lower() or "<path" in wordmark_component.lower() or "avenize" not in wordmark_component:
        fail("AvenizeMark compatibility component must render only the lowercase text wordmark", failures)
    if "<text" not in logo_svg or ">avenize</text>" not in logo_svg or "<path" in logo_svg:
        fail("public/logo.svg must be a text-only lowercase avenize wordmark", failures)
    for retired_selector in ("av-home-nav__brand-mark", "av-home-nav__brand-name", "av-home-nav__brand-type", "brand-symbol"):
        if retired_selector in homepage_css:
            fail(f"retired icon/uppercase lockup selector remains in homepage CSS: {retired_selector}", failures)
    if ".avenize-wordmark" not in brand_css or "var(--av-font-display)" not in brand_css:
        fail("canonical lowercase wordmark must use the Fraunces display token", failures)
    if "Your business, in clear view." not in index_html:
        fail("index.html must expose the approved public tagline: Your business, in clear view.", failures)
    if "The Home of Human Progress" in index_html:
        fail("the internal ambition must not appear in public index metadata", failures)
    if "The Business Operating System" not in index_html:
        fail("index.html should retain Business Operating System as the descriptive category", failures)
    if "the avenue for business" in index_html.lower():
        fail("index.html must not use the rejected Avenue for Business positioning", failures)

    required_css_fragments = [
        "--av-primary: #12372A",
        "--av-surface: #F5F1E6",
        "--av-text: #101614",
        "--av-text-secondary: #55615C",
        "--av-success: #0F7A55",
        "--av-accent: #D9A21B",
        "--av-font-sans:",
        "--av-font-display:",
        "--av-font-mono:",
        "--av-gradient: none",
        "--av-atmosphere: none",
        "--av-glass-blur: 0px",
        "backdrop-filter: none",
    ]
    for fragment in required_css_fragments:
        if fragment not in brand_css:
            fail(f"canonical brand CSS missing required Avenize v4 rule: {fragment}", failures)
    for retired in ("#8B5CF6", "#6366F1", "from-purple-", "via-purple-", "to-purple-"):
        if retired.lower() in brand_css.lower() or retired.lower() in app_css.lower():
            fail(f"retired AI/gradient identity token remains in canonical app brand CSS: {retired}", failures)

    if "import './styles/avenize.css'" not in main_ts:
        fail("src/main.tsx must use the single canonical stylesheet entrypoint", failures)
    if 'import "../index.css"' not in css_entry or 'import "./avenize-brand-final.css"' not in css_entry or css_entry.find('import "../index.css"') > css_entry.find('import "./avenize-brand-final.css"'):
        fail("the canonical stylesheet entrypoint must load index.css before runtime overrides", failures)

    deployment_enabled = vercel.get("git", {}).get("deploymentEnabled", {})
    if deployment_enabled.get("main") is not False:
        fail("vercel.json must disable Vercel production deployment from main", failures)
    if deployment_enabled.get("release/*") is not False or deployment_enabled.get("hotfix/*") is not False:
        fail("Vercel release/hotfix branches must not be production deployment paths", failures)
    if deployment_enabled.get("*") is not False:
        fail("Vercel deployments must remain disabled until an isolated preview backend exists", failures)
    if vercel.get("framework") != "vite" or vercel.get("outputDirectory") != "dist":
        fail("vercel.json must configure the Vite dist build output", failures)
    if vercel.get("buildCommand") != "npm run build" or vercel.get("installCommand") != "npm ci":
        fail("vercel.json must use reproducible npm build/install commands", failures)
    vercel_headers = [header for entry in vercel.get("headers", []) for header in entry.get("headers", [])]
    csp = next((header.get("value", "") for header in vercel_headers if header.get("key", "").lower() == "content-security-policy"), "")
    if not csp_allows_origin(csp, "script-src", "https://connect.facebook.net"):
        fail("Vercel CSP must permit the exact consent-gated Meta Pixel origin", failures)
    if not csp_allows_origin(csp, "script-src", "https://www.googletagmanager.com"):
        fail("Vercel CSP must permit the exact consent-gated Google tag origin", failures)
    if package.get("scripts", {}).get("deploy") != "node scripts/deploy-guard.mjs":
        fail("the generic deploy command must block unreviewed direct production deployment", failures)
    deploy_guard = read_if_exists("scripts/deploy-guard.mjs")
    if "cloudflare-production.yml" not in deploy_guard or "PROMOTE" not in deploy_guard:
        fail("the generic deploy guard must direct operators to the main + PROMOTE Cloudflare workflow", failures)
    cloudflare_deploy = package.get("scripts", {}).get("deploy:cloudflare", "")
    cloudflare_deploy_guard = read_if_exists("scripts/deploy-cloudflare-guard.mjs")
    if cloudflare_deploy != "node scripts/deploy-cloudflare-guard.mjs":
        fail("Cloudflare production deploy command must pass through the explicit release guard", failures)
    if "GITHUB_REF" not in cloudflare_deploy_guard or "CLOUDFLARE_PRODUCTION_CONFIRM" not in cloudflare_deploy_guard or "PROMOTE" not in cloudflare_deploy_guard or "wrangler" not in cloudflare_deploy_guard:
        fail("Cloudflare deploy guard must require main + PROMOTE before invoking Wrangler", failures)
    if '"name": "avenize"' not in wrangler or '"main": "./cloudflare/worker.ts"' not in wrangler:
        fail("wrangler.jsonc must keep the canonical Avenize Worker entrypoint", failures)
    if '"workers_dev": false' not in wrangler or '"pattern": "avenize.com"' not in wrangler or '"pattern": "app.avenize.com"' not in wrangler or wrangler.count('"custom_domain": true') < 2:
        fail("wrangler.jsonc must keep the custom-domain Worker routes attached to apex and app hosts", failures)
    if '"binding": "ASSETS"' not in wrangler or '"directory": "./dist"' not in wrangler:
        fail("wrangler.jsonc must bind the built dist directory as Worker assets", failures)
    if not cloudflare_workflow:
        fail("Cloudflare production promotion workflow must exist", failures)
    else:
        if "workflow_dispatch:" not in cloudflare_workflow or "inputs.confirm" not in cloudflare_workflow:
            fail("Cloudflare production promotion must remain explicit/manual", failures)
        if "github.ref == 'refs/heads/main'" not in cloudflare_workflow or "inputs.confirm == 'PROMOTE'" not in cloudflare_workflow:
            fail("Cloudflare production promotion must remain restricted to main + PROMOTE", failures)

    active_surfaces = {
        "src/index.css": base_index_css,
        "src/styles/avenize-brand.css": base_brand_css,
        "src/styles/avenize-brand-final.css": brand_css,
        "src/styles/app-brand-overrides.css": app_css,
        "src/styles/avenize-homepage-excellence.css": homepage_css,
        "src/styles/avenize-visual-system.css": read("src/styles/avenize-visual-system.css"),
        "src/styles/avenize-design-constitution.css": read("src/styles/avenize-design-constitution.css"),
        "public/discovery.css": public_css,
        "public/marketing/index.html": marketing_html,
        "index.html": index_html,
        "src/components/RouteMeta.tsx": read("src/components/RouteMeta.tsx"),
        "src/pages/LandingCanonical.tsx": read("src/pages/LandingCanonical.tsx"),
        "src/components/MarketingFooter.tsx": read("src/components/MarketingFooter.tsx"),
        "src/lib/LocaleContext.tsx": read("src/lib/LocaleContext.tsx"),
        "public/llms.txt": read("public/llms.txt"),
        "public/llms-full.txt": read("public/llms-full.txt"),
    }
    retired_palette = ("#0B1F44", "#081833", "#06142B", "#086CFF", "#0ED7FF", "#B6FF00", "#D4AF37", "#155BB4", "#3659E8", "#8A43C7")
    for path, content in active_surfaces.items():
        if re.search(r"Hanken Grotesk|Google Sans|Geist(?: Sans| Mono)?", content, re.IGNORECASE):
            fail(f"retired typeface remains in active runtime surface: {path}", failures)
        if "the avenue for business" in content.lower():
            fail(f"rejected brand positioning remains in active runtime surface: {path}", failures)
        if "the home of human progress" in content.lower():
            fail(f"internal ambition leaked into public/runtime surface: {path}", failures)
        for token in retired_palette:
            if token.lower() in content.lower():
                fail(f"retired brand colour {token} remains in active runtime surface: {path}", failures)

    for asset in (
        "public/fonts/plus-jakarta-sans-latin-wght-normal.woff2",
        "public/fonts/fraunces-latin-wght-normal.woff2",
        "public/fonts/jetbrains-mono-latin-wght-normal.woff2",
        "public/fonts/PLUS-JAKARTA-SANS-OFL.txt",
        "public/fonts/FRAUNCES-OFL.txt",
        "public/fonts/JETBRAINS-MONO-OFL.txt",
    ):
        if not (ROOT / asset).is_file() or (ROOT / asset).stat().st_size == 0:
            fail(f"self-hosted font or licence asset missing: {asset}", failures)
    for family, filename in (
        ("Plus Jakarta Sans Variable", "plus-jakarta-sans-latin-wght-normal.woff2"),
        ("Fraunces Variable", "fraunces-latin-wght-normal.woff2"),
        ("JetBrains Mono Variable", "jetbrains-mono-latin-wght-normal.woff2"),
    ):
        if family not in public_css or filename not in public_css:
            fail(f"static marketing CSS must load self-hosted {family}", failures)

    if 'content="#12372A"' not in index_html or '"theme_color": "#12372A"' not in manifest:
        fail("browser and PWA theme colours must use forest green", failures)
    for path, asset in (
        ("public/logo.svg", logo_svg),
        ("public/favicon.svg", favicon_svg),
        ("public/brand/avenize-mark.svg", brand_mark_svg),
        ("public/brand/avenize-mark-mono.svg", brand_mark_mono_svg),
    ):
        if "<text" not in asset or ">avenize</text>" not in asset or "<path" in asset:
            fail(f"{path} must be a lowercase text-only wordmark asset", failures)
    if "AVENIZE" in marketing_html:
        fail("static marketing shell must use lowercase avenize wordmark", failures)

    print("=== Avenize Brand Constitution gate ===")
    print("internal ambition (not public-facing): The Home of Human Progress")
    print("public tagline: Your business, in clear view.")
    print("typeface: Fraunces + Plus Jakarta Sans + JetBrains Mono (self-hosted)")
    print("visual identity: forest-led, human, connected progress")
    print("production route: Cloudflare Worker primary; Vercel deployments disabled")

    failures.extend(check_runtime_identity())

    if failures:
        print("\nBRAND CONSTITUTION VIOLATIONS:")
        for failure in failures:
            print(f"  ✗ {failure}")
        return 1

    print("PASS: Avenize Brand Constitution is enforced.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
