#!/usr/bin/env python3
"""Avenize Constitution gate.

The single governing source is AVENIZE-CONSTITUTION.md. This check rejects
retired constitution files and verifies that the canonical runtime token layer
is wired last in the one global stylesheet entrypoint.
"""
from __future__ import annotations

import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

def read(path: str) -> str:
    return (ROOT / path).read_text(encoding="utf-8", errors="ignore")

def main() -> int:
    failures: list[str] = []
    required_doc = ROOT / "AVENIZE-CONSTITUTION.md"
    if not required_doc.is_file():
        failures.append("AVENIZE-CONSTITUTION.md is missing")
        constitution = ""
    else:
        constitution = required_doc.read_text(encoding="utf-8")

    required_sections = [
        "Lagos Kinetic Engine", "Colour constitution", "Typography constitution",
        "Component law", "Signature verification seal", "Engineering enforcement",
        "Definition of done", "FIX → VERIFY → INDEPENDENT VALIDATE → CERTIFY → CLOSE",
    ]
    for item in required_sections:
        if item not in constitution:
            failures.append(f"canonical constitution is missing required rule/section: {item}")

    retired_docs = [
        "AVENIZE-BRAND-CONSTITUTION.md",
        "AVENIZE-DESIGN-CONSTITUTION.md",
        "docs/constitution/AVENIZE_DESIGN_CONSTITUTION.md",
        "src/styles/avenize-design-constitution.css",
        "src/styles/avenize-brand-final.css",
        "src/styles/app-brand-overrides.css",
    ]
    for path in retired_docs:
        if (ROOT / path).exists():
            failures.append(f"superseded constitution must be deleted: {path}")

    main_ts = read("src/main.tsx")
    css_entry = read("src/styles/avenize.css")
    token_css = read("src/styles/avenize-constitution.css")
    package = json.loads(read("package.json"))
    vercel = json.loads(read("vercel.json"))
    wrangler = read("wrangler.jsonc")
    index_html = read("index.html")
    manifest = json.loads(read("public/manifest.json"))
    wordmark_component = read("src/components/AvenizeMark.tsx")
    favicon = read("public/favicon.svg")
    static_home = read("public/marketing/index.html")
    static_css = read("public/discovery.css")
    static_fonts = read("public/marketing-fonts.css")
    static_consent_js = read("public/marketing-consent.js")
    bootstrap_css = read("public/avenize-bootstrap.css")
    worker_source = read("cloudflare/worker.ts")
    vite_config = read("vite.config.ts")
    package_lock = json.loads(read("package-lock.json"))
    deno_lock = json.loads(read("deno.lock"))

    if manifest.get("theme_color") != "#12372A":
        failures.append("PWA theme color must use the approved forest token")
    if manifest.get("background_color") != "#F5F1E6":
        failures.append("PWA background color must use the approved parchment token")
    if manifest.get("name") != "avenize — The Home of Human Progress" or manifest.get("short_name") != "avenize":
        failures.append("PWA name must use the lowercase wordmark and approved master line")
    if "<text" not in favicon or "avenize</text>" not in favicon or "#12372A" not in favicon or "<path" in favicon or "linearGradient" in favicon:
        failures.append("favicon must use the lowercase text-only forest wordmark, not a standalone A mark")
    for path in ("public/logo.svg", "public/brand/avenize-mark.svg"):
        asset = read(path)
        if "<text" not in asset or "avenize</text>" not in asset or "#12372A" not in asset:
            failures.append(f"{path} must render the lowercase forest wordmark")
        if "linearGradient" in asset or "<path" in asset:
            failures.append(f"{path} must remain a text-only wordmark without a separate symbol or gradient")
    if "var(--av-color-forest, #12372A)" not in wordmark_component or "linearGradient" in wordmark_component or "<path" in wordmark_component:
        failures.append("AvenizeMark must render the lowercase text-only wordmark in forest")
    signup_entry = read("src/components/SignupEntryChoice.tsx")
    if "bg-[var(--av-color-parchment)]" not in signup_entry or "bg-[var(--av-color-aged-paper)]" not in signup_entry:
        failures.append("signup entry surfaces must use parchment and aged-paper tokens")
    onboarding_gate = read("src/components/OnboardingGate.tsx")
    if "AvenizeMark" not in onboarding_gate or 'font-bold text-lg">A</span>' in onboarding_gate:
        failures.append("onboarding gate must use the text-only Avenize wordmark")
    onboarding_page = read("src/pages/Onboarding.tsx")
    if "BRAND_COLORS" in onboarding_page or "setSelectedColor" in onboarding_page or "Choose your theme" in onboarding_page:
        failures.append("onboarding must not offer alternate brand palettes")
    if 'AvenizeMark variant="mono"' not in onboarding_page or "var(--av-color-forest)" not in onboarding_page:
        failures.append("onboarding must preview the fixed Avenize wordmark and forest identity")
    homepage_css = read("src/styles/avenize-homepage-excellence.css")
    if re.search(r"#[0-9A-Fa-f]{3,8}\b", homepage_css):
        failures.append("public homepage CSS must use canonical tokens rather than raw hex colours")
    for token in (
        "--av-home-ink:var(--av-color-obsidian)",
        "--av-home-muted:var(--av-color-midnight-slate)",
        "--av-home-paper:var(--av-color-parchment)",
        "--av-home-dark:var(--av-color-forest)",
        "--av-home-gold:var(--av-color-solar-gold)",
        ".av-home-nav__cta{display:inline-flex",
        "background:var(--av-color-forest);color:var(--av-color-parchment)",
    ):
        if token not in homepage_css:
            failures.append(f"public homepage must use approved brand token: {token}")
    landing_page = read("src/pages/LandingCanonical.tsx")
    if 'className="av-home-nav__brand-mark"' in landing_page or ">AVENIZE</span>" in landing_page:
        failures.append("public homepage header must use the lowercase text-only Avenize wordmark")
    if "The Home of Human Progress" not in landing_page:
        failures.append("public homepage must visibly use The Home of Human Progress master line")

    marketing_css = read("src/styles/avenize-marketing-site-refinement.css")
    marketing_consent_css = read("public/marketing-consent.css")
    if not all(colour in marketing_consent_css for colour in ("#12372A", "#F5F1E6", "#101614", "#55615C", "#0F7A55", "#D9A21B")):
        failures.append("static marketing consent UI must use the six approved Avenize colours")
    if any(colour in marketing_consent_css for colour in ("#C9FA00", "#08070C", "#101311", "#19D889", "#E6B957", "#D4AF37", "#4285F4")):
        failures.append("static marketing consent UI contains a retired brand colour")
    if 'class="brand-wordmark">avenize</span>' not in static_home or "THE HOME OF HUMAN PROGRESS" not in static_home:
        failures.append("public static homepage must show the lowercase wordmark and master brand line")
    if "brand-symbol" in static_home or ">AVENIZE<" in static_home or ">A</span>" in static_home:
        failures.append("public static homepage must not use a standalone A mark or uppercase wordmark")
    if re.search(r"\bAvenize\b|\bAVENIZE\b", static_home):
        failures.append("public static homepage must use lowercase avenize in all brand references")
    for path in (ROOT / "public").rglob("*.html"):
        source = path.read_text(encoding="utf-8", errors="ignore")
        if re.search(r"\bAvenize\b|\bAVENIZE\b", source):
            failures.append(f"public HTML must use lowercase avenize: {path.relative_to(ROOT)}")
    if re.search(r"(?:radial|linear)-gradient\(", static_css) or "backdrop-filter" in static_css:
        failures.append("public discovery pages must not use gradients or glassmorphism")
    if any(value in static_css for value in ("#C9FA00", "#08070C", "#101311", "#19D889", "#E6B957", "#4285F4", "Hanken Grotesk", "Inter,")):
        failures.append("public discovery CSS contains a retired palette or font")
    if not all(value in static_fonts for value in ("Newsreader Variable", "Plus Jakarta Sans Variable", "JetBrains Mono Variable", "/fonts/")):
        failures.append("static marketing pages must load all three self-hosted Avenize font families")
    if "fonts.googleapis.com" in static_fonts or "fonts.gstatic.com" in static_fonts:
        failures.append("static marketing typography must remain self-hosted")
    if "/marketing-fonts.css" not in worker_source:
        failures.append("Cloudflare Worker must inject self-hosted fonts into static marketing pages")
    if "function loadMetaPixel()" not in static_consent_js or "if (p.marketing) loadMetaPixel()" not in static_consent_js:
        failures.append("static marketing Pixel must load only after marketing consent")
    if "ad_storage: 'denied'" not in static_consent_js or "ad_user_data: 'denied'" not in static_consent_js or "ad_personalization: 'denied'" not in static_consent_js:
        failures.append("static marketing Google advertising signals must remain denied")
    if "Plus Jakarta Sans Variable" not in bootstrap_css or "#F5F1E6" not in bootstrap_css or "#101614" not in bootstrap_css:
        failures.append("pre-app bootstrap must use the approved font, parchment and obsidian")
    for path, source in (("homepage", homepage_css), ("marketing", marketing_css)):
        if re.search(r"#[0-9A-Fa-f]{3,8}\b", source):
            failures.append(f"{path} styles must use canonical tokens rather than raw hex colours")
        for legacy in ("17,24,39", "72,101,185", "212,175,55", "53,169,108", "84,201,139"):
            if legacy in source:
                failures.append(f"{path} styles contain a retired off-palette RGB value: {legacy}")

    funnel_paths = (
        "src/pages/Pricing.tsx",
        "src/pages/LeadCapture.tsx",
        "src/pages/Signup.tsx",
        "src/pages/Login.tsx",
        "src/pages/Join.tsx",
        "src/pages/AuthCallback.tsx",
        "src/pages/Onboarding.tsx",
        "src/pages/ForgotPassword.tsx",
        "src/pages/UpdatePassword.tsx",
        "src/components/SignupEntryChoice.tsx",
        "src/components/OnboardingGate.tsx",
        "src/components/Shell.tsx",
        "src/components/MarketingFooter.tsx",
        "src/components/CookieConsent.tsx",
        "src/components/ui/button.tsx",
        "src/components/ui/badge.tsx",
        "src/App.tsx",
        "src/pages/Contact.tsx",
        "src/pages/IndustryPage.tsx",
        "src/pages/PublicCompare.tsx",
        "src/pages/PublicAnswers.tsx",
        "src/pages/GrowthResources.tsx",
        "src/pages/GrowthTools.tsx",
    )
    retired_brand_literals = ("#F8F9FA", "#4285F4", "#2A5DB0", "#101311", "#19D889", "#C9FA00", "#E6B957", "bg-white", "text-white", "text-black", "border-black")
    for path in funnel_paths:
        source = read(path)
        if any(value in source for value in retired_brand_literals):
            failures.append(f"{path} contains an unaligned legacy colour or text class")

    runtime_sources = []
    for source_path in (ROOT / "src").rglob("*"):
        if source_path.is_file() and source_path.suffix in {".tsx", ".ts", ".css"}:
            source = source_path.read_text(encoding="utf-8")
            runtime_sources.append(source)
            if source_path.name == "BrandingSettings.tsx":
                if "linear-gradient(" in source and "Tenant-owned brand preview only" not in source:
                    failures.append("customer brand previews must be explicitly separated from Avenize's global identity")
                if "avenize-gradient" in source:
                    failures.append("tenant branding controls must use solid Avenize controls, not the retired gradient")
            elif "linear-gradient(" in source or "radial-gradient(" in source or "backdrop-filter" in source:
                failures.append(f"runtime gradients/glass effects are prohibited by the Avenize constitution: {source_path.relative_to(ROOT)}")
    runtime_source = re.sub(r"/\*.*?\*/", "", "\n".join(runtime_sources), flags=re.S)
    declared_tokens = set(re.findall(r"--(av-[a-zA-Z0-9_-]+)\s*:", runtime_source))
    referenced_tokens = set()
    for match in re.finditer(r"var\(\s*--(av-[a-zA-Z0-9_-]+)\s*([,)])", runtime_source):
        if match.group(2) != ",":
            referenced_tokens.add(match.group(1))
    missing_tokens = sorted(referenced_tokens - declared_tokens)
    if missing_tokens:
        failures.append("unresolved Avenize CSS tokens: " + ", ".join(missing_tokens))

    if "import './styles/avenize.css'" not in main_ts:
        failures.append("src/main.tsx must import the single canonical stylesheet entrypoint")
    if "hanken-grotesk" in main_ts.lower():
        failures.append("retired Hanken Grotesk runtime font import remains")
    font_imports = (
        "@fontsource-variable/newsreader/wght.css",
        "@fontsource-variable/plus-jakarta-sans/wght.css",
        "@fontsource-variable/jetbrains-mono/wght.css",
    )
    for font_import in font_imports:
        if font_import not in main_ts:
            failures.append(f"self-hosted typography import missing: {font_import}")
    font_dependencies = package.get("dependencies", {})
    expected_fonts = {
        "@fontsource-variable/newsreader": "5.3.1",
        "@fontsource-variable/plus-jakarta-sans": "5.3.1",
        "@fontsource-variable/jetbrains-mono": "5.3.1",
    }
    for name, version in expected_fonts.items():
        if font_dependencies.get(name) != version or package_lock.get("packages", {}).get("node_modules/" + name, {}).get("version") != version:
            failures.append(f"self-hosted font dependency/lock mismatch: {name}@{version}")
    if "@fontsource-variable/hanken-grotesk" in font_dependencies or "npm:@fontsource-variable/hanken-grotesk@5.3.0" in deno_lock.get("specifiers", {}):
        failures.append("retired Hanken Grotesk dependency remains in package or Deno lock")
    if not re.search(r"assetFileNames\(assetInfo\)[\s\S]*fonts/\[name\]\[extname\]", vite_config):
        failures.append("Vite must emit self-hosted font assets at stable /fonts paths")
    if '@import "./avenize-constitution.css";' not in css_entry:
        failures.append("canonical constitution token stylesheet is not imported")
    if css_entry.rfind('@import "./avenize-constitution.css";') != css_entry.rfind("@import"):
        failures.append("constitution token stylesheet must be the final global stylesheet import")
    if "avenize-brand-final.css" in css_entry:
        failures.append("retired neutral-first brand stylesheet remains in the runtime stack")

    required_tokens = [
        '--av-color-forest: #12372A',
        '--av-color-obsidian: #101614',
        '--av-color-midnight-slate: #55615C',
        '--av-color-parchment: #F5F1E6',
        '--av-color-electric-emerald: #0F7A55',
        '--av-color-solar-gold: #D9A21B',
        '--av-primary: var(--av-color-forest)',
        '--av-canvas: var(--av-color-parchment)',
        '--av-surface: var(--av-color-parchment)',
        '--av-surface-raised: var(--av-color-aged-paper)',
        '--av-surface-2: var(--av-color-aged-paper)',
        '--av-surface-3: var(--av-color-parchment)',
        '--av-surface-elevated: var(--av-color-aged-paper)',
        '--av-text: var(--av-color-obsidian)',
        '--av-primary-contrast: var(--av-color-parchment)',
        '--av-on-primary: var(--av-color-parchment)',
        '--av-primary-active: var(--av-color-obsidian)',
        '--av-surface-muted: var(--av-color-aged-paper)',
        '--av-text-disabled: var(--av-color-midnight-slate)',
        '--av-border-strong: var(--av-color-stone-line)',
        '--av-info-soft: rgba(85, 97, 92, 0.12)',
        '--av-shadow-float:',
        '--av-radius-full: 9999px',
        '--av-sales: var(--av-primary)',
        '--av-module-crm: var(--av-primary)',
        '--av-font-display: "Newsreader Variable", "Newsreader"',
        '--av-font-sans: "Plus Jakarta Sans Variable", "Plus Jakarta Sans"',
        '--av-font-mono: "JetBrains Mono Variable", "JetBrains Mono"',
        'prefers-reduced-motion: reduce',
        ':focus-visible',
    ]
    for token in required_tokens:
        if token not in token_css:
            failures.append(f"canonical runtime token layer missing: {token}")

    if "The Home of Human Progress" not in index_html:
        failures.append("index.html must preserve The Home of Human Progress")
    if vercel.get("git", {}).get("deploymentEnabled") is not False:
        failures.append("vercel.json must keep Vercel Git deployments disabled")
    if vercel.get("github", {}).get("autoAlias") is not False:
        failures.append("vercel.json must keep GitHub auto-alias disabled")
    if package.get("scripts", {}).get("deploy") != "npm run deploy:cloudflare":
        failures.append("deployment must remain Cloudflare-only")
    if '"name": "avenize"' not in wrangler or '"main": "./cloudflare/worker.ts"' not in wrangler:
        failures.append("canonical Cloudflare Worker identity/entrypoint changed unexpectedly")

    # Detect retired family declarations in shipped runtime TS/TSX/CSS. Historical
    # docs and tests are intentionally outside this runtime scan.
    runtime_dirs = [ROOT / "src/pages", ROOT / "src/components", ROOT / "src/lib", ROOT / "src/hooks", ROOT / "src/styles"]
    retired_font = re.compile(r"Hanken Grotesk|Manrope Variable|Google Sans|Geist(?: Sans| Mono)?", re.IGNORECASE)
    for base in runtime_dirs:
        if not base.exists():
            continue
        for path in list(base.rglob("*.tsx")) + list(base.rglob("*.ts")) + list(base.rglob("*.css")):
            if path.name in {"avenize-brand-final.css"}:
                continue
            source = path.read_text(encoding="utf-8", errors="ignore")
            if retired_font.search(source):
                failures.append(f"retired brand font reference in runtime file: {path.relative_to(ROOT)}")

    # Brand palette and primary font role declarations have exactly one owner.
    # Semantic aliases are allowed; redefining the canonical brand tokens elsewhere is not.
    canonical_token_file = (ROOT / "src/styles/avenize-constitution.css").resolve()
    owned_tokens = re.compile(
        r"(--av-color-(?:forest|obsidian|midnight-slate|basalt|stone-line|parchment|aged-paper|ink|soft-chalk|muted-chalk|electric-emerald|deep-emerald|solar-gold)|--av-font-(?:display|sans|mono))\s*:"
    )
    for base in runtime_dirs:
        if not base.exists():
            continue
        for path in list(base.rglob("*.tsx")) + list(base.rglob("*.ts")) + list(base.rglob("*.css")):
            if path.resolve() == canonical_token_file:
                continue
            source = path.read_text(encoding="utf-8", errors="ignore")
            if owned_tokens.search(source):
                failures.append(
                    f"duplicate brand token owner in {path.relative_to(ROOT)}; "
                    "only src/styles/avenize-constitution.css may define canonical palette/type tokens"
                )

    print("=== Avenize Constitution gate ===")
    print("authority: AVENIZE-CONSTITUTION.md")
    print("visual direction: Lagos Kinetic Engine — Archival Sahelian Synthesis")
    print("runtime palette: forest / parchment / obsidian / slate / emerald / solar gold")
    print("typography roles: Newsreader / Plus Jakarta Sans / JetBrains Mono")
    if failures:
        print("\nCONSTITUTION VIOLATIONS:")
        for failure in sorted(set(failures)):
            print(f"  ✗ {failure}")
        return 1
    print("PASS: single Avenize Constitution and canonical runtime tokens are wired.")
    return 0

if __name__ == "__main__":
    sys.exit(main())
