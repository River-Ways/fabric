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
    deploy_wrapper = read("scripts/deploy-cloudflare.mjs")
    wrangler = read("wrangler.jsonc")
    index_html = read("index.html")
    manifest = json.loads(read("public/manifest.json"))
    wordmark_component = read("src/components/AvenizeMark.tsx")

    if manifest.get("theme_color") != "#12372A":
        failures.append("PWA theme color must use the approved forest token")
    if manifest.get("background_color") != "#F5F1E6":
        failures.append("PWA background color must use the approved parchment token")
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
    static_homepage = read("public/marketing/index.html")
    if "The Home of<br><span>Human Progress.</span>" not in static_homepage:
        failures.append("served static marketing homepage must visibly use The Home of Human Progress")
    if "MAKE MORE POSSIBLE" not in static_homepage:
        failures.append("served static marketing homepage must visibly use the Make More Possible tagline")
    if '<span class="brand-symbol">A</span>' in static_homepage or "AVENIZE<small>" in static_homepage or "brand-symbol" in static_homepage or ">AVENIZE<" in static_homepage:
        failures.append("served static marketing homepage must use the lowercase text-only Avenize wordmark")
    if '<a class="brand home-brand" href="/" aria-label="avenize home">avenize</a>' not in static_homepage:
        failures.append("served static marketing header must use the lowercase text-only Avenize wordmark")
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
            runtime_sources.append(source_path.read_text(encoding="utf-8"))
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
        '--av-font-display: "Newsreader"',
        '--av-font-sans: "Plus Jakarta Sans"',
        '--av-font-mono: "JetBrains Mono"',
        'prefers-reduced-motion: reduce',
        ':focus-visible',
    ]
    for token in required_tokens:
        if token not in token_css:
            failures.append(f"canonical runtime token layer missing: {token}")

    if "The Home of Human Progress" not in index_html:
        failures.append("index.html must preserve The Home of Human Progress")
    if vercel.get("git", {}).get("deploymentEnabled", {}).get("main") is not True:
        failures.append("vercel.json must enable Vercel Git deployment from main")
    if package.get("scripts", {}).get("deploy") != "vercel deploy --prod":
        failures.append("manual deploy command must target Vercel primary")
    if "deploy-cloudflare.mjs" not in package.get("scripts", {}).get("deploy:cloudflare", "") or "wrangler" not in deploy_wrapper or "PROMOTE" not in deploy_wrapper or "--var" not in deploy_wrapper:
        failures.append("Cloudflare fallback deploy script must remain explicitly available")
    if '"name": "avenize"' not in wrangler or '"main": "./cloudflare/worker.ts"' not in wrangler:
        failures.append("canonical Cloudflare Worker identity/entrypoint changed unexpectedly")

    # Detect retired family declarations in shipped runtime TS/TSX/CSS. Historical
    # docs and tests are intentionally outside this runtime scan.
    runtime_dirs = [ROOT / "src/pages", ROOT / "src/components", ROOT / "src/lib", ROOT / "src/hooks", ROOT / "src/styles", ROOT / "public/discovery.css"]
    retired_font = re.compile(r"Hanken Grotesk|Manrope Variable|Google Sans|Geist(?: Sans| Mono)?", re.IGNORECASE)
    for base in runtime_dirs:
        if not base.exists():
            continue
        candidates = [base] if base.is_file() else list(base.rglob("*.tsx")) + list(base.rglob("*.ts")) + list(base.rglob("*.css"))
        for path in candidates:
            if path.name in {"avenize-brand-final.css"}:
                continue
            source = path.read_text(encoding="utf-8", errors="ignore")
            if retired_font.search(source):
                failures.append(f"retired brand font reference in runtime file: {path.relative_to(ROOT)}")

    discovery_css = read("public/discovery.css")
    for token in ("#12372A", "#F5F1E6", "#101614", "#55615C", "#0F7A55", "#D9A21B"):
        if token not in discovery_css:
            failures.append(f"public marketing stylesheet is missing constitution token: {token}")
    if "Hanken Grotesk" in discovery_css:
        failures.append("public marketing stylesheet must not use the retired Hanken font")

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
