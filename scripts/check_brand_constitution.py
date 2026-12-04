#!/usr/bin/env python3
"""Avenize Brand Constitution — runtime identity and release-route gate.

This gate protects the v3 Avenize identity:
- The Avenue for Business
- Hanken Grotesk Variable typography
- neutral-first brand treatment
- no purple/violet AI identity treatment in the canonical layer
- Cloudflare as the production serving path
- Vercel Git deployments disabled

It deliberately checks effective brand files instead of historical design notes
or agent skills, which may contain retired references for provenance.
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
    """Read an optional file.

    Production promotion moved to Cloudflare Workers Builds, so the manual
    PROMOTE workflow may legitimately be absent. When it is present it is still
    validated, but its absence must not crash the gate.
    """
    try:
        return read(path)
    except OSError:
        return ""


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
            if re.search(r"Google Sans|Geist(?: Sans| Mono)?", text, re.IGNORECASE):
                failures.append(f"retired Google Sans/Geist runtime reference found in {path.relative_to(ROOT)}")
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

    main_ts = read("src/main.tsx")
    css_entry = read("src/styles/avenize.css")
    brand_css = read("src/styles/avenize-brand-final.css")
    app_css = read("src/styles/app-brand-overrides.css")
    branding_context = read("src/lib/BrandingContext.tsx")
    branding_settings = read("src/pages/BrandingSettings.tsx")
    brand_mark = read("src/components/AvenizeMark.tsx")
    brand_svg = read("public/logo.svg")
    brand_mark_spec = read("docs/design/AVENIZE_BRAND_MARK_SYSTEM.md")
    static_marketing_css = read("public/discovery.css")
    brand_constitution = read("AVENIZE-BRAND-CONSTITUTION.md")
    index_html = read("index.html")
    marketing_html = read("public/marketing/index.html")
    manifest = json.loads(read("public/manifest.json"))
    route_meta = read("src/components/RouteMeta.tsx")
    marketing_footer = read("src/components/MarketingFooter.tsx")
    landing = read("src/pages/LandingCanonical.tsx")
    cloudflare_workflow = read_if_exists(".github/workflows/cloudflare-production.yml")
    wrangler = read("wrangler.jsonc")

    deps = package.get("dependencies", {})
    if deps.get("@fontsource-variable/hanken-grotesk") != "5.3.0":
        fail("package.json must pin @fontsource-variable/hanken-grotesk to 5.3.0", failures)
    if "@fontsource-variable/hanken-grotesk/wght.css" not in main_ts:
        fail("src/main.tsx must load the self-hosted Hanken Grotesk Variable font", failures)
    if "--av-font-sans:" not in brand_css or "Hanken Grotesk Variable" not in brand_css:
        fail("the canonical brand CSS must define Hanken Grotesk Variable as --av-font-sans", failures)
    for path, text in {
        "src/main.tsx": main_ts,
        "src/styles/avenize-brand-final.css": brand_css,
        "src/styles/app-brand-overrides.css": app_css,
        "index.html": index_html,
    }.items():
        if re.search(r"Google Sans", text, re.IGNORECASE):
            fail(f"retired Google Sans runtime reference found in {path}", failures)

    if "The Avenue for Business" not in index_html:
        fail("index.html must expose the canonical brand line: The Avenue for Business", failures)
    if "The Business Operating System" not in index_html:
        fail("index.html should retain Business Operating System as the descriptive category", failures)
    for palette_token in ("Avenize Obsidian", "#08070C", "Avenize Electric Lime", "#C9FA00"):
        if palette_token not in brand_constitution:
            fail(f"brand constitution is missing canonical palette token: {palette_token}", failures)
    for path, content, tokens in (
        ("src/components/AvenizeMark.tsx", brand_mark, ("var(--av-mark-obsidian)", "var(--av-mark-lime)")),
        ("public/logo.svg", brand_svg, ("#08070C", "#C9FA00")),
        ("docs/design/AVENIZE_BRAND_MARK_SYSTEM.md", brand_mark_spec, ("#08070C", "#C9FA00")),
        ("public/discovery.css", static_marketing_css, ("--ink: #08070C", "--accent: #C9FA00")),
    ):
        if any(token not in content for token in tokens):
            fail(f"{path} must use the canonical Obsidian + Electric Lime identity", failures)
    if "linearGradient" in brand_mark:
        fail("the canonical Avenize mark must use the solid Electric Lime accent, not a gradient", failures)

    public_brand_surfaces = {
        "public/marketing/index.html": marketing_html,
        "src/components/RouteMeta.tsx": route_meta,
        "src/components/MarketingFooter.tsx": marketing_footer,
        "src/pages/LandingCanonical.tsx": landing,
    }
    for path, content in public_brand_surfaces.items():
        if "The Avenue for Business" not in content:
            fail(f"{path} must use the canonical Avenize brand line", failures)
    if manifest.get("name") != "Avenize — The Avenue for Business":
        fail("the app manifest must use the canonical Avenize brand name", failures)
    if manifest.get("theme_color") != "#08070C":
        fail("the app manifest theme colour must use Obsidian", failures)

    required_css_fragments = [
        "--av-primary: #111111",
        "--av-surface: #FFFFFF",
        "--av-surface-2: #F5F5F5",
        "--av-gradient: none",
        "--av-atmosphere: none",
        "--av-glass-blur: 0px",
        "backdrop-filter: none",
    ]
    for fragment in required_css_fragments:
        if fragment not in brand_css:
            fail(f"canonical brand CSS missing required neutral-first rule: {fragment}", failures)
    for retired in ("#8B5CF6", "#6366F1", "from-purple-", "via-purple-", "to-purple-"):
        if retired.lower() in brand_css.lower() or retired.lower() in app_css.lower():
            fail(f"retired AI/gradient identity token remains in canonical app brand CSS: {retired}", failures)

    required_brand_tokens = (
        "--av-brand-obsidian: #08070C",
        "--av-brand-electric-lime: #C9FA00",
        "--av-accent: #5A6E00",
        "--av-accent-fill: #C9FA00",
        "--av-accent-ink: var(--av-brand-obsidian)",
    )
    for fragment in required_brand_tokens:
        if fragment not in brand_css:
            fail(f"canonical brand CSS missing Avenize identity token: {fragment}", failures)
    for fragment in (
        "--av-theme-primary: #111111",
        "--av-theme-accent: #5A6E00",
        "--av-theme-accent-fill: #C9FA00",
        ".dark {",
    ):
        if fragment not in brand_css:
            fail(f"canonical CSS theme source is missing token: {fragment}", failures)

    app_surface_match = re.search(r'\[data-avenize-surface="app"\]\s*\{([^}]*)\}', brand_css)
    if app_surface_match and any(
        token in app_surface_match.group(1)
        for token in ("--av-primary:", "--av-accent:", "--av-text:", "--av-surface:", "--av-home-bg:")
    ):
        fail("the app shell must inherit runtime theme tokens instead of forcing a light-only palette", failures)

    for fragment in (
        "const themeTokenMap: Record<string, string>",
        "root.classList.toggle('dark', dark)",
        "window.getComputedStyle(root)",
        "root.style.setProperty('--av-tenant-primary', tenantPrimary)",
        "root.style.setProperty('--av-tenant-accent', tenantAccent)",
        "'--av-primary': '--av-theme-primary'",
        "'--av-accent': '--av-theme-accent'",
        "'--av-accent-fill': '--av-theme-accent-fill'",
    ):
        if fragment not in branding_context:
            fail(f"workspace branding must preserve product/tenant token separation: {fragment}", failures)
    if "root.style.setProperty('--av-primary', primary)" in branding_context:
        fail("tenant primary colour must not overwrite the canonical Avenize product primary", failures)
    for fragment in (
        "const brandingRef = useRef<Branding>",
        "businessIdRef.current !== businessId",
        "Persist the exact latest snapshot",
        "const businessId = businessIdRef.current",
    ):
        if fragment not in branding_context:
            fail(f"workspace branding persistence is missing tenant-safe update handling: {fragment}", failures)
    if "Hanken Grotesk Variable is the canonical Avenize typeface" not in branding_settings:
        fail("workspace branding settings must preserve the canonical Hanken Grotesk Variable typeface", failures)

    if "import './styles/avenize.css'" not in main_ts:
        fail("src/main.tsx must use the single canonical stylesheet entrypoint", failures)
    if 'import "../index.css"' not in css_entry or 'import "./avenize-brand-final.css"' not in css_entry or css_entry.find('import "../index.css"') > css_entry.find('import "./avenize-brand-final.css"'):
        fail("the canonical stylesheet entrypoint must load index.css before runtime overrides", failures)

    if vercel.get("git", {}).get("deploymentEnabled") is not False:
        fail("vercel.json must set git.deploymentEnabled=false", failures)
    if vercel.get("github", {}).get("autoAlias") is not False:
        fail("vercel.json must set github.autoAlias=false", failures)
    if package.get("scripts", {}).get("deploy") != "npm run deploy:cloudflare":
        fail("package.json deploy script must target Cloudflare", failures)
    if '"name": "fabric"' not in wrangler or '"main": "./cloudflare/worker.ts"' not in wrangler:
        fail("wrangler.jsonc must target the live routed Worker (legacy name: fabric) and preserve the Avenize Worker entrypoint", failures)
    if '"pattern": "avenize.com/*"' not in wrangler or '"pattern": "app.avenize.com/*"' not in wrangler:
        fail("wrangler.jsonc must preserve both canonical Avenize production routes", failures)
    if cloudflare_workflow:
        if "workflow_dispatch:" not in cloudflare_workflow or "inputs.confirm" not in cloudflare_workflow:
            fail("Cloudflare production promotion must remain explicit/manual", failures)
        if "github.ref == 'refs/heads/main'" not in cloudflare_workflow or "inputs.confirm == 'PROMOTE'" not in cloudflare_workflow:
            fail("Cloudflare production promotion must remain restricted to main + PROMOTE", failures)

    print("=== Avenize Brand Constitution gate ===")
    print("brand: The Avenue for Business")
    print("typeface: Hanken Grotesk Variable (self-hosted)")
    print("visual identity: neutral-first, human, non-AI")
    print("production route: Cloudflare; Vercel Git deployments disabled")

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
