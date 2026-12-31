#!/usr/bin/env python3
"""Avenize brand constitution gate.

Checks the currently approved public/runtime identity. Infrastructure release
policy is intentionally outside this visual identity gate.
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
    try:
        constitution = read("AVENIZE-BRAND-CONSTITUTION.md")
        tokens = read("src/styles/avenize-constitution.css")
        homepage = read("src/styles/avenize-homepage-excellence.css")
        accessibility_css = read("src/styles/accessibility-overrides.css")
        design_refinement_css = read("src/styles/avenize-design-refinement.css")
        css_entry = read("src/styles/avenize.css")
        design_foundation = read("src/styles/avenize-design-constitution.css")
        if r".md\\:hidden" in design_foundation:
            failures.append("Responsive Tailwind selectors must not contain a double-escaped class separator.")
        shared_button = read("src/components/ui/button.tsx")
        shared_input = read("src/components/ui/input.tsx")
        shared_select = read("src/components/ui/select.tsx")
        shared_checkbox = read("src/components/ui/checkbox.tsx")
        shared_switch = read("src/components/ui/switch.tsx")
        shared_alert = read("src/components/ui/alert.tsx")
        main_ts = read("src/main.tsx")
        landing = read("src/pages/LandingCanonical.tsx")
        index_html = read("index.html")
        manifest = json.loads(read("public/manifest.json"))
        package = json.loads(read("package.json"))
        favicon = read("public/favicon.svg")
        logo = read("public/logo.svg")
        mark_component = read("src/components/AvenizeMark.tsx")
        dark_mark = read("public/brand/avenize-mark-dark.svg")
        light_mark = read("public/brand/avenize-mark-light.svg")
        public_lockups = {path: read(path) for path in (
            "src/components/MarketingFooter.tsx", "src/pages/IndustryPage.tsx",
            "src/pages/Pricing.tsx", "src/pages/PublicCompare.tsx",
            "src/pages/PublicAnswers.tsx", "src/pages/GrowthTools.tsx",
            "src/pages/GrowthResources.tsx", "src/pages/Login.tsx", "src/pages/Signup.tsx",
        )}
        design_constitution = read("docs/constitution/AVENIZE_DESIGN_CONSTITUTION.md")
        ux_constitution = read("AVENIZE-DESIGN-CONSTITUTION.md")
        visual_system = read("docs/constitution/AVENIZE_VISUAL_SYSTEM_V1.md")
        index_css = read("src/index.css")
        brand_css = read("src/styles/avenize-brand.css")
        legacy_final_css = read("src/styles/avenize-brand-final.css")
        app_css = read("src/styles/app-brand-overrides.css")
        typography_doc = read("docs/constitution/AVENIZE_TYPOGRAPHY.md")
        static_marketing = read("public/marketing/index.html")
        discovery_css = read("public/discovery.css")
        static_tokens = read("public/avenize-static-tokens.css")
        font_copy_script = read("scripts/copy-public-brand-fonts.mjs")
        shell_normalizer = read("scripts/normalize-marketing-shells.mjs")
        mobile_assets = read("scripts/generate-mobile-assets.mjs")
        android_colors = read("android/app/src/main/res/values/colors.xml")
        android_strings = read("android/app/src/main/res/values/strings.xml")
        android_icon_bg = read("android/app/src/main/res/values/ic_launcher_background.xml")
        ios_info = read("ios/App/App/Info.plist")
        capacitor = read("capacitor.config.ts")
        mobile_build = read(".github/workflows/mobile-native-build.yml")
        mobile_materializer = read(".github/workflows/mobile-native.yml")
    except (OSError, json.JSONDecodeError) as exc:
        print(f"ERROR: cannot read required brand source: {exc}")
        return 1

    required_constitution = [
        "Avenize Kinetic Clarity", "Colour constitution", "Typography constitution",
        "#12372A", "#F5F1E6", "#101614", "#55615C", "#0F7A55", "#D9A21B",
        "Newsreader", "Plus Jakarta Sans", "JetBrains Mono",
        "Your business, in clear view",
        "internal only; never use as a public-facing brand line",
        "primary marketing identity", "secondary app mark", "lowercase `a` wave monogram",
    ]
    for value in required_constitution:
        if value not in constitution:
            failures.append(f"constitution missing approved rule: {value}")

    for value in (
        "--av-color-forest: #12372A",
        "--av-color-obsidian: #101614",
        "--av-color-parchment: #F5F1E6",
        "--av-color-midnight-slate: #55615C",
        "--av-color-electric-emerald: #0F7A55",
        "--av-color-solar-gold: #D9A21B",
        '--av-font-display: "Newsreader Variable"',
        '--av-font-sans: "Plus Jakarta Sans Variable"',
        '--av-font-mono: "JetBrains Mono Variable"',
    ):
        if value not in tokens:
            failures.append(f"runtime token layer missing: {value}")

    # Spatial and motion law must exist as executable runtime tokens, not documentation alone.
    required_foundation_tokens = {
        "--av-space-1: 4px", "--av-space-2: 8px", "--av-space-3: 12px",
        "--av-space-4: 16px", "--av-space-5: 24px", "--av-space-6: 32px",
        "--av-space-7: 48px", "--av-space-8: 64px", "--av-space-9: 96px",
        "--av-space-10: 128px",
        "--av-radius-control: 8px", "--av-radius-card: 12px",
        "--av-radius-panel: 16px", "--av-radius-architectural: 24px",
        "--av-motion-feedback: 100ms", "--av-motion-interaction: 200ms",
        "--av-motion-structural: 280ms", "--av-motion-emphasis: 360ms",
        "--av-transition-fast: var(--av-motion-feedback) var(--av-ease-standard)",
        "--av-transition-normal: var(--av-motion-interaction) var(--av-ease-standard)",
        "--av-transition-structural: var(--av-motion-structural) var(--av-ease-standard)",
        "--av-transition-emphasis: var(--av-motion-emphasis) var(--av-ease-standard)",
    }
    for value in required_foundation_tokens:
        if value not in tokens:
            failures.append(f"runtime foundation token missing: {value}")
    if "@media (prefers-reduced-motion: reduce)" not in tokens:
        failures.append("canonical token layer must enforce prefers-reduced-motion")
    if "animation-duration: 0.01ms !important" not in tokens or "transition-duration: 0.01ms !important" not in tokens:
        failures.append("reduced-motion override must suppress animation and transition duration")

    # Structural CSS may provide aliases, but must not redefine constitution-owned primitives.
    foundation_owned = re.compile(r"(--av-space-(?:[1-9]|10)|--av-radius-(?:control|card|panel|architectural)|--av-motion-(?:feedback|interaction|structural|emphasis)|--av-ease-(?:standard|enter|exit))\s*:")
    duplicate_foundation_tokens = sorted(set(foundation_owned.findall(design_foundation)))
    if duplicate_foundation_tokens:
        failures.append("structural stylesheet redefines foundation-owned tokens: " + ", ".join(duplicate_foundation_tokens))
    if "--av-control-min: 44px" not in design_foundation or "--av-touch-min: 44px" not in design_foundation:
        failures.append("shared structural layer must preserve 44px control and touch-target minimums")

    # Shared primitive controls must honour the 44px interaction floor and semantic geometry.
    for label, source in (("Button", shared_button), ("Input", shared_input), ("Select", shared_select)):
        if "min-h-11" not in source:
            failures.append(f"shared {label} primitive must enforce a minimum 44px control height")
    if "min-w-11" not in shared_button:
        failures.append("icon-only shared Button must enforce a minimum 44px width")
    for label, source in (("Checkbox", shared_checkbox), ("Switch", shared_switch)):
        if "h-11 w-11" not in source:
            failures.append(f"shared {label} primitive must expose a 44px minimum pointer target")
    if "bg-[var(--av-primary)] text-[var(--av-color-parchment)]" not in shared_button:
        failures.append("primary shared Button must pair the forest primary surface with parchment foreground")
    if "bg-[var(--av-danger)] text-[var(--av-color-obsidian)]" not in shared_button:
        failures.append("destructive shared Button must use high-contrast obsidian foreground")
    if "border-red-200" in shared_alert or "bg-red-50" in shared_alert or "text-red-900" in shared_alert:
        failures.append("shared Alert destructive variant must use semantic Avenize status tokens")

    # Keep the standards layered: no obsolete umbrella document or conflicting visual law.
    if "AVENIZE-BRAND-CONSTITUTION.md" not in design_constitution:
        failures.append("product design constitution must defer brand identity to the brand constitution")
    for family in ("Newsreader", "Plus Jakarta Sans", "JetBrains Mono"):
        if family not in design_constitution or family not in visual_system:
            failures.append(f"design/visual standards missing approved type role: {family}")
    for legacy in ("neutral-first", "#111111", "#F5F5F5", "#71717A", "The Avenue for Business", "Hanken Grotesk Variable"):
        if legacy in design_constitution or legacy in visual_system or legacy in ux_constitution:
            failures.append(f"legacy design direction remains in governing standards: {legacy}")
    if "AVENIZE-CONSTITUTION.md" in index_css or "AVENIZE-CONSTITUTION.md" in brand_css:
        failures.append("runtime CSS must reference the brand constitution, not the removed umbrella document")
    if "AVENIZE-BRAND-CONSTITUTION.md" not in index_css:
        failures.append("runtime foundation must identify the brand constitution as its source of identity")

    # Sweep all authenticated/public React page and component sources for retired identity.
    retired_runtime_values = (
        "#0B1F44", "#086CFF", "#0ED7FF", "#111111", "#F5F5F5", "#F8F9FA", "#71717A",
        "Hanken Grotesk Variable",
    )
    for surface in ("src/pages", "src/components"):
        surface_root = ROOT / surface
        if not surface_root.exists():
            failures.append(f"required UI surface directory missing: {surface}")
            continue
        for candidate in surface_root.rglob("*"):
            if candidate.suffix not in {".tsx", ".ts", ".jsx", ".js", ".css"}:
                continue
            source = candidate.read_text(encoding="utf-8", errors="ignore")
            for retired in retired_runtime_values:
                if retired in source:
                    failures.append(f"retired brand value {retired} remains in {candidate.relative_to(ROOT)}")
            if "The Home of Human Progress" in source:
                failures.append(f"internal ambition appears in public/product source: {candidate.relative_to(ROOT)}")
            if re.search(r"font-family\s*:\s*['\"]?(?:Inter|Hanken Grotesk)", source, re.IGNORECASE):
                failures.append(f"retired primary font family remains in {candidate.relative_to(ROOT)}")

    for candidate in (ROOT / "public").rglob("*.html"):
        source = candidate.read_text(encoding="utf-8", errors="ignore")
        if "The Home of Human Progress" in source or re.search(r">\s*AVENIZE\s*<", source) or re.search(r'<a[^>]*class="[^"]*brand[^"]*"[^>]*>\s*Avenize\s*</a>', source):
            failures.append(f"public static HTML exposes internal ambition or uppercase wordmark: {candidate.relative_to(ROOT)}")
    for retired in ("Hanken Grotesk Variable", "#111111", "#F5F5F5", "#71717A", "The Avenue for Business"):
        if retired in legacy_final_css:
            failures.append(f"retired palette/font remains in compatibility override: {retired}")
    if '@import "./avenize-constitution.css";' not in brand_css or '@import "./avenize-constitution.css";' not in legacy_final_css:
        failures.append("brand compatibility entrypoints must both resolve to the canonical token layer")
    if "Newsreader" not in typography_doc or "Plus Jakarta Sans" not in typography_doc or "JetBrains Mono" not in typography_doc or "Hanken Grotesk Variable" in typography_doc:
        failures.append("typography constitution must describe only the three approved self-hosted type roles")
    for retired in ("neutral-first", "#111111", "#F5F5F5", "#71717A", "Hanken Grotesk Variable"):
        if retired in app_css:
            failures.append(f"retired app palette/font remains in compatibility layer: {retired}")
    if 'font-family: var(--av-font-sans)' not in app_css:
        failures.append("authenticated app compatibility layer must use the canonical UI font token")
    if "Your business, in clear view" not in static_marketing or 'aria-label="avenize home"' not in static_marketing:
        failures.append("static marketing page must use the public tagline and lowercase wordmark")
    if "The Home of Human Progress" in static_marketing or "AVENIZE" in static_marketing:
        failures.append("static marketing page must not expose internal ambition or uppercase wordmark")
    if "body:not(.avenize-home)" not in discovery_css or "var(--av-forest" not in discovery_css or "Newsreader Variable" not in discovery_css:
        failures.append("shared static SEO stylesheet must apply the canonical palette and editorial typography to every route")
    if '@import url("/avenize-static-tokens.css")' not in discovery_css:
        failures.append("static SEO stylesheet must import the canonical static token layer")
    for value in ("--av-color-forest: #12372A", "--av-color-parchment: #F5F1E6", "--av-color-obsidian: #101614", "--av-color-midnight-slate: #55615C", "--av-color-electric-emerald: #0F7A55", "--av-color-solar-gold: #D9A21B"):
        if value not in static_tokens:
            failures.append(f"static token layer missing canonical palette value: {value}")
    for value in ('--av-font-display: "Newsreader Variable"', '--av-font-sans: "Plus Jakarta Sans Variable"', '--av-font-mono: "JetBrains Mono Variable"'):
        if value not in static_tokens:
            failures.append(f"static token layer missing canonical typography value: {value}")
    if re.search(r"#[0-9a-fA-F]{3,8}\b", discovery_css):
        failures.append("static SEO stylesheet contains raw hex colours instead of semantic tokens")
    if re.search(r"(?:radial|linear)-gradient\(", discovery_css) or "backdrop-filter" in discovery_css or "rgba(" in discovery_css:
        failures.append("static SEO stylesheet contains prohibited gradients, glass or raw alpha colours")
    if "brand-symbol" in static_marketing or ">AVENIZE<" in static_marketing:
        failures.append("static marketing page must not display a symbol-locked uppercase wordmark")
    if "@import url(\"/avenize-fonts.css\")" not in discovery_css or "Newsreader Variable" not in discovery_css or "Plus Jakarta Sans Variable" not in discovery_css:
        failures.append("static marketing CSS must load the self-hosted brand font stylesheet")
    if "node_modules" not in font_copy_script or "@fontsource-variable" not in font_copy_script or "avenize-fonts.css" not in font_copy_script:
        failures.append("build must copy pinned Fontsource assets for static marketing routes")
    if "path.join(root, 'dist', 'fonts')" not in font_copy_script or "path.join(root, 'dist', 'avenize-fonts.css')" not in font_copy_script:
        failures.append("self-hosted marketing fonts must be written to dist, never the tracked public source tree")
    build_command = package.get("scripts", {}).get("build", "")
    if "vite build" not in build_command or build_command.find("vite build") > build_command.find("copy-public-brand-fonts.mjs"):
        failures.append("self-hosted font copying must run after Vite build and stay out of the tracked source tree")
    if 'aria-label="avenize home">avenize</a>' not in shell_normalizer or "Your business, in clear view." not in shell_normalizer:
        failures.append("normalized static SEO shell must use the lowercase wordmark and public tagline")
    if "public/brand/avenize-mark-dark.svg" not in mobile_assets or "public/logo.svg" in mobile_assets:
        failures.append("native launcher assets must be generated from the approved secondary app mark, not the primary wordmark")
    if "#12372A" not in mobile_assets or "#F5F1E6" not in mobile_assets or "AppIcon-512@2x.png" not in mobile_assets or "Splash.imageset" not in mobile_assets:
        failures.append("native icon/splash generator must use the approved palette and generate iOS icon and splash assets")
    for value in ("#12372A", "#101614", "#0F7A55"):
        if value not in android_colors:
            failures.append(f"Android system theme is missing approved brand colour: {value}")
    if "#0B1F44" in android_colors or "#086CFF" in android_colors or "#26A69A" in android_icon_bg:
        failures.append("Android native resources still contain the retired blue/teal palette")
    if '<string name="app_name">avenize</string>' not in android_strings or "<string>avenize</string>" not in ios_info or "appName: 'avenize'" not in capacitor:
        failures.append("Android, iOS and Capacitor display names must use the lowercase Avenize name")
    if "node scripts/generate-mobile-assets.mjs" not in mobile_build or "node scripts/generate-mobile-assets.mjs" not in mobile_materializer:
        failures.append("both native verification and materialization workflows must generate the approved app mark assets")
    if package.get("scripts", {}).get("mobile:assets") != "node scripts/generate-mobile-assets.mjs" or "playwright install chromium" not in package.get("scripts", {}).get("mobile:assets:install", ""):
        failures.append("package scripts must expose the reproducible native brand-asset generator and browser setup")
    if 'aria-label="Avenize home">Avenize</a>' in shell_normalizer or "© 2026 Avenize." in shell_normalizer:
        failures.append("normalized static SEO footer must not use title-case wordmark copy")

    deps = package.get("dependencies", {})
    expected_fonts = {
        "@fontsource-variable/newsreader": "5.3.1",
        "@fontsource-variable/plus-jakarta-sans": "5.3.1",
        "@fontsource-variable/jetbrains-mono": "5.3.1",
    }
    for name, version in expected_fonts.items():
        if deps.get(name) != version or name not in main_ts:
            failures.append(f"self-hosted font missing or not pinned: {name}@{version}")
    if "@fontsource-variable/hanken-grotesk" in deps or "hanken-grotesk" in main_ts.lower():
        failures.append("retired Hanken font remains in runtime dependencies")

    if 'import "./avenize-constitution.css"' not in css_entry:
        failures.append("canonical stylesheet entrypoint must load constitution tokens")
    if css_entry.rfind('import "./avenize-constitution.css"') < css_entry.rfind('import "./avenize-homepage-excellence.css"'):
        failures.append("constitution token layer must load after homepage/runtime refinements")
    if 'import "./avenize-design-constitution.css"' not in css_entry:
        failures.append("product design structural foundation must be loaded by the canonical stylesheet entrypoint")
    if re.search(r"#[0-9a-fA-F]{3,8}\b", design_foundation) or re.search(r"(?:radial|linear)-gradient\(", design_foundation) or "backdrop-filter" in design_foundation:
        failures.append("structural design stylesheet must use canonical tokens without raw colours, gradients or glass blur")
    if "Hanken Grotesk" in design_foundation or "neutral-first" in design_foundation:
        failures.append("retired typography or neutral-first identity remains in the structural design stylesheet")
    for value in ('[class*="bg-white"]', '[class*="text-black"]', '[class*="border-black"]'):
        if value not in design_foundation:
            failures.append(f"legacy neutral utility is not mapped to Avenize tokens: {value}")

    if re.search(r"#[0-9a-fA-F]{3,8}\b", homepage):
        failures.append("homepage CSS contains raw hex colours instead of semantic tokens")
    if re.search(r"(?:radial|linear)-gradient\(", homepage):
        failures.append("homepage CSS contains prohibited decorative gradients")
    if "backdrop-filter" in homepage:
        failures.append("homepage CSS contains prohibited glass/blur treatment")
    for path, source in (("src/styles/accessibility-overrides.css", accessibility_css), ("src/styles/avenize-design-refinement.css", design_refinement_css)):
        if re.search(r"#[0-9a-fA-F]{3,8}\b", source):
            failures.append(f"{path} must use canonical focus/link tokens, not hard-coded colours")
    for value in (
        "--av-home-ink:var(--av-color-obsidian)",
        "--av-home-paper:var(--av-color-parchment)",
        "--av-home-dark:var(--av-color-forest)",
        "--av-home-gold:var(--av-color-solar-gold)",
    ):
        if value not in homepage:
            failures.append(f"homepage CSS missing semantic mapping: {value}")

    if 'className="av-home-nav__brand-name">avenize</span>' not in landing:
        failures.append("public header must use the lowercase text-only avenize wordmark")

    primary_wordmark_surfaces = (
        "src/pages/Login.tsx",
        "src/pages/ForgotPassword.tsx",
        "src/pages/UpdatePassword.tsx",
        "src/pages/Onboarding.tsx",
        "src/pages/LeadCapture.tsx",
        "src/pages/Signup.tsx",
        "src/pages/Join.tsx",
        "src/components/SignupEntryChoice.tsx",
    )
    for surface in primary_wordmark_surfaces:
        source = read(surface)
        if "AvenizeMark" in source or re.search(r">\s*A\s*</span>", source) or not re.search(r"<span[^>]*>\s*avenize\s*</span>", source):
            failures.append(f"primary auth/onboarding surface must use the lowercase text-only wordmark: {surface}")
    if "Your business, in clear view" not in landing:
        failures.append("public homepage must use the approved public tagline")
    if "The Home of Human Progress" in landing:
        failures.append("internal ambition must not appear as public homepage copy")
    if "Illustrative example only." not in landing or "not Avenize customers or measured business results" not in landing:
        failures.append("illustrative business examples must be clearly disclosed")
    if r'\n          <div className="av-business-map"' in landing:
        failures.append("literal escaped newline remains in JSX markup")

    if "Your business, in clear view" not in index_html:
        failures.append("HTML metadata must use the approved public tagline")
    if 'content="#12372A"' not in index_html:
        failures.append("HTML theme colour must use the forest token")
    if manifest.get("short_name") != "avenize" or manifest.get("theme_color") != "#12372A" or manifest.get("background_color") != "#F5F1E6":
        failures.append("PWA manifest must use lowercase wordmark and approved forest/parchment tokens")
    for path, source in public_lockups.items():
        if 'AvenizeMark' in source or '>Avenize</span>' in source or 'avenize' not in source:
            failures.append(f'{path} must use the lowercase text-only primary wordmark')
    if '/brand/avenize-mark-dark.svg' not in favicon or 'avenize app icon' not in favicon:
        failures.append('public/favicon.svg must use the approved lowercase a-wave app mark')
    if 'avenize' not in logo or 'AVENIZE' in logo or '#12372A' not in logo:
        failures.append('public/logo.svg must remain the lowercase forest text-only wordmark')
    for label, asset in (('dark', dark_mark), ('light', light_mark)):
        if 'data:image/jpeg;base64,' not in asset or 'viewBox="0 0 1024 1024"' not in asset:
            failures.append(f'approved {label} app mark asset is missing its original artwork')
    if '/brand/avenize-mark-dark.svg' not in mark_component or '/brand/avenize-mark-light.svg' not in mark_component:
        failures.append('AvenizeMark component must use the approved dark/light app mark assets')

    if failures:
        print("=== Avenize Brand Constitution: FAIL ===")
        for item in failures:
            print(f"  - {item}")
        return 1
    print("PASS: canonical Avenize identity, fonts, homepage and PWA brand checks")
    return 0

if __name__ == "__main__":
    sys.exit(main())
