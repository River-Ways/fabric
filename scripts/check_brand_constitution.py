#!/usr/bin/env python3
"""Avenize Brand Constitution — runtime identity and release-route gate.

This gate protects the v5 Avenize identity:
- Business, in sync.
- Hanken Grotesk Variable typography
- Obsidian (#08070C) + Electric Lime (#C9FA00), applied with neutral-first restraint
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


def last_css_declaration(css: str, selector: str, property_name: str) -> str | None:
    """Return the final source-order declaration for a selector/property pair.

    A later rule that omits the property (for example a responsive
    display:none rule) must not erase an earlier color declaration.
    Grouped selectors are supported. This is a narrow source-level check,
    not a replacement for the browser's full CSS cascade.
    """
    source = re.sub(r"/\*.*?\*/", "", css, flags=re.DOTALL)
    rule_pattern = re.compile(r"(?ms)(?:^|\})([^{}]+)\{([^{}]*)\}")
    declaration_pattern = re.compile(
        rf"(?:^|;)\s*{re.escape(property_name)}\s*:\s*([^;}}]*)",
        re.IGNORECASE,
    )
    last_value: str | None = None
    for selector_source, declarations in rule_pattern.findall(source):
        selectors = [candidate.strip() for candidate in selector_source.split(",")]
        if selector not in selectors:
            continue
        matches = declaration_pattern.findall(declarations)
        if matches:
            last_value = matches[-1].strip()
    if last_value is None:
        return None
    return re.sub(r"\s*!important\s*$", "", last_value, flags=re.IGNORECASE).strip()


def check_runtime_identity() -> list[str]:
    """Scan shipped application source for retired visual identity patterns."""
    failures: list[str] = []
    runtime_dirs = [ROOT / "src/pages", ROOT / "src/components", ROOT / "src/lib", ROOT / "src/hooks"]
    prohibited = ("#155BB4", "#1247A0", "#8B5CF6", "#6366F1", "bg-purple-", "text-purple-", "border-purple-", "from-purple-", "via-purple-", "to-purple-", "bg-violet-", "text-violet-", "border-violet-", "from-violet-", "via-violet-", "to-violet-")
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


def check_runtime_css_identity() -> list[str]:
    """Scan the complete canonical stylesheet import graph, not just TSX."""
    failures: list[str] = []
    entrypoints = [ROOT / "src" / "styles" / "avenize.css"]
    visited: set[Path] = set()
    prohibited = re.compile(
        r"#(?:0b1f44|d4af37|155bb4|1247a0|8b5cf6|6366f1|086cff|0ed7ff)\b|rgba?\(\s*(?:72\s*,\s*101\s*,\s*185|11\s*,\s*31\s*,\s*68)\b|\b(?:Google Sans|Geist(?: Sans| Mono)?)\b",
        re.IGNORECASE,
    )

    while entrypoints:
        path = entrypoints.pop()
        if path in visited or not path.is_file():
            continue
        visited.add(path)
        source = path.read_text(encoding="utf-8", errors="ignore")
        for match in prohibited.finditer(source):
            line = source.count("\n", 0, match.start()) + 1
            failures.append(
                f"retired visual identity token {match.group(0)!r} found in "
                f"{path.relative_to(ROOT)}:{line}"
            )
        for imported in re.findall(r"""@import\s+["']([^"']+)["']""", source):
            if imported.startswith(("http://", "https://", "//", "data:")):
                continue
            resolved = (path.parent / imported.split("?", 1)[0]).resolve()
            if resolved.is_relative_to(ROOT):
                entrypoints.append(resolved)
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
    index_css = read("src/index.css")
    landing = read("src/pages/LandingCanonical.tsx")
    login_page = read("src/pages/Login.tsx")
    onboarding = read("src/pages/Onboarding.tsx")
    image_utils = read("src/lib/images.ts")
    cookie_consent = read("src/components/CookieConsent.tsx")
    onboarding = read("src/pages/Onboarding.tsx")
    avatar_images = read("src/lib/images.ts")
    signup_entry = read("src/components/SignupEntryChoice.tsx")
    signup_page = read("src/pages/Signup.tsx")
    branding_context = read("src/lib/BrandingContext.tsx")
    foundation_brand_tokens = read("src/styles/avenize-brand.css")
    branding_settings = read("src/pages/BrandingSettings.tsx")
    discovery_css = read("public/discovery.css")
    design_refinement_css = read("src/styles/avenize-design-refinement.css")
    homepage_css = read("src/styles/avenize-homepage-excellence.css")
    css_entry = read("src/styles/avenize.css")
    brand_css = read("src/styles/avenize-brand-final.css")
    visual_css = read("src/styles/avenize-visual-system.css")
    foundation_css = read("src/styles/avenize-design-constitution.css")
    design_constitution = read("docs/constitution/AVENIZE_DESIGN_CONSTITUTION.md")
    brand_guidelines = read("Avenize-Brand-Guidelines.md")
    foundation_brand_css = read("src/styles/avenize-brand.css")
    app_css = read("src/styles/app-brand-overrides.css")
    index_html = read("index.html")
    marketing_html = read("public/marketing/index.html")
    homepage_js = read("public/marketing/homepage.js")
    arrival_js = read("public/brand-arrival.js")
    bootstrap_css = read("public/avenize-bootstrap.css")
    app_runtime = read("src/App.tsx")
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

    if "Business, in sync." not in index_html:
        fail("index.html must expose the canonical brand line: Business, in sync.", failures)
    if "the avenue for business" in index_html.lower():
        fail("public metadata must not present the retired brand line as the Avenize tagline", failures)
    for fragment in ("Business, in sync.", "#08070C", "#C9FA00", "#F5F5F0"):
        if fragment not in design_constitution:
            fail(f"design constitution is missing final v5 identity value: {fragment}", failures)
    if "The Avenue for Business" in design_constitution or "#171D20" in design_constitution.lower() or "#c6f36a" in design_constitution.lower():
        fail("design constitution contains a superseded brand line or palette", failures)
    for fragment in ("Business, in sync.", "#08070C", "#C9FA00", "#F5F5F0"):
        if fragment not in brand_guidelines:
            fail(f"brand guidelines are missing final v5 identity value: {fragment}", failures)
    if "The Avenue for Business" in brand_guidelines or "#111111" in brand_guidelines:
        fail("brand guidelines contain a superseded brand line or palette", failures)
    if "The Business Operating System" not in index_html:
        fail("index.html should retain Business Operating System as the descriptive category", failures)
    for fragment in (
        'name="title" content="Avenize — Business, in sync."',
        'property="og:title" content="Avenize — Business, in sync."',
        'name="twitter:title" content="Avenize — Business, in sync."',
    ):
        if fragment not in index_html:
            fail(f"public metadata is missing canonical brand title: {fragment}", failures)
    if "<title>Avenize — Business, in sync.</title>" not in marketing_html:
        fail("the static marketing surface must use the canonical brand title", failures)
    if "setupNavigation('.site-nav-toggle', '#site-primary-navigation')" not in homepage_js or ".site-navlinks.is-open" not in discovery_css:
        fail("public pricing navigation must be keyboard-accessible on mobile", failures)

    if 'src="/marketing/hero-team.webp"' not in marketing_html or not (ROOT / "public/marketing/hero-team.webp").is_file():
        fail("the marketing hero must use the committed human-centered collaboration photograph", failures)
    if '<span class="center-mark"><img src="/brand/avenize-master-mark.png"' not in marketing_html:
        fail("the marketing relationship map must use the supplied four-part master mark", failures)
    if re.search(r'class="(?:metric-icon|node-symbol|module-icon|role-symbol)">[↗↳◎₦◈▦⌁]</span>', marketing_html):
        fail("generic engineer-style glyphs must not be used as marketing category icons", failures)

    # The full-screen arrival is reserved for the initial app boot. Ordinary
    # route transitions stay on contextual skeletons and never replay the splash.
    for fragment in (
        '<link rel="stylesheet" href="/avenize-bootstrap.css" />',
        'class="av-boot-splash"',
        'src="/brand/avenize-master-mark.png"',
        '<script src="/brand-arrival.js" defer></script>',
    ):
        if fragment not in index_html:
            fail(f"initial brand arrival is missing required boot markup: {fragment}", failures)
    if not (ROOT / "public/brand/avenize-master-mark.png").is_file():
        fail("the supplied four-part Avenize master artwork is missing", failures)
    if "localStorage.getItem(seenKey)" not in arrival_js:
        fail("returning users must not replay the full brand arrival on every visit", failures)
    if "prefers-reduced-motion: reduce" not in arrival_js or "@media (prefers-reduced-motion: reduce)" not in bootstrap_css:
        fail("brand arrival must respect reduced-motion preferences", failures)
    if "av-intersection-reverb" not in bootstrap_css or "1.25s" not in bootstrap_css:
        fail("first-arrival must use the restrained Intersection Reverb sequence", failures)
    loader_start = app_runtime.find("function PageLoader")
    loader = app_runtime[loader_start:loader_start + 500] if loader_start >= 0 else ""
    if "<PageSkeleton />" not in loader or "av-boot-splash" in loader or "min-h-screen" in loader:
        fail("ordinary route loading must use contextual skeletons, not the full-screen arrival", failures)

    for fragment in (
        "--accent: #C9FA00",
        ".home-nav-cta",
        "background: #C9FA00 !important",
        "color: #08070C !important",
        'font-family: "Hanken Grotesk Variable"',
        'font-family: "Hanken Grotesk Variable";',
        "hanken-grotesk-latin-wght-normal-CaVRRdDk.woff2",
        "--av-static-accent: #08070C",
    ):
        if fragment not in discovery_css:
            fail(f"static marketing runtime is missing v5 brand rule: {fragment}", failures)
    for fragment in (
        "bg-[var(--av-primary)] text-[var(--av-action-text)]",
        "bg-[var(--av-primary)]",
        "text-[var(--av-primary)]",
    ):
        if fragment not in cookie_consent:
            fail(f"cookie consent controls are missing shared brand tokens: {fragment}", failures)

    for fragment in (
        "bg-[var(--av-primary)] text-[var(--av-action-text)]",
        "hover:bg-[var(--av-primary-hover)]",
    ):
        if fragment not in onboarding:
            fail(f"onboarding actions are missing theme-aware brand tokens: {fragment}", failures)
    if "#1247A0" in onboarding:
        fail("onboarding must not restore the retired blue action hover", failures)
    if "'#08070C'" not in avatar_images:
        fail("generated avatar palette must retain the canonical Obsidian brand anchor", failures)
    if "#155BB4" in avatar_images:
        fail("generated avatar palette must not use the retired blue brand anchor", failures)

    for fragment in (
        "bg-[var(--av-surface-elevated)]",
        "text-[var(--av-action-text)]",
        "text-[var(--av-text-secondary)]",
    ):
        if fragment not in signup_entry:
            fail(f"signup entry choice is missing shared theme tokens: {fragment}", failures)
    if "bg-white" in signup_entry or "text-white" in signup_entry:
        fail("signup entry choice must not use fixed white surfaces or fixed white action text", failures)
    for fragment in (
        "bg-[var(--av-primary)] text-[var(--av-action-text)] py-3.5",
        "bg-[var(--av-primary)] text-[var(--av-action-text)] text-xs",
    ):
        if fragment not in signup_page:
            fail(f"signup form actions are missing theme-aware action contrast: {fragment}", failures)
    for fragment in (
        "surface: 'var(--av-home-bg)'",
        "surface2: 'var(--av-surface-2)'",
        "text: 'var(--av-text)'",
        "border: 'var(--av-border)'",
        "color: 'var(--av-action-text, #FFFFFF)'",
    ):
        if fragment not in login_page:
            fail(f"login surface is not bound to the shared theme token: {fragment}", failures)
    for retired in ("#2A5DB0", "rgba(66, 133, 244", "#F8F9FA", "#202124", "#5F6368", "#E8EAED"):
        if retired.lower() in login_page.lower():
            fail(f"retired hardcoded auth surface token remains: {retired}", failures)

    for fragment in (
        "name: 'Obsidian', hex: '#08070C'",
        "name: 'Electric Lime', hex: '#C9FA00'",
        "name: 'Soft White', hex: '#F5F5F0'",
        "hover:bg-[var(--av-primary-hover)]",
        "bg-[var(--av-surface)]",
        "text-[var(--av-action-text)]",
    ):
        if fragment not in onboarding:
            fail(f"onboarding is missing canonical brand/theme behavior: {fragment}", failures)
    if "bg-white" in onboarding or "hover:bg-[#1247A0]" in onboarding:
        fail("onboarding must not ship fixed white surfaces or retired blue hover actions", failures)
    for fragment in (
        "const AVATAR_COLORS = [",
        "'#08070C'", "'#68716C'", "'#657B56'", "'#9B7741'",
        "'#A66F56'", "'#A66F78'", "'#607C83'", "'#8B9185'",
    ):
        if fragment not in image_utils:
            fail(f"generated avatar palette is missing the canonical neutral palette entry: {fragment}", failures)

    for fragment in (
        "primary: '#08070C'",
        "actionText: '#FFFFFF'",
        "primary: '#C9FA00'",
        "actionText: '#08070C'",
        "root.dataset.theme = branding.theme_mode",
        "root.classList.toggle('dark', dark)",
        "--av-tenant-primary",
        "root.style.setProperty('--av-accent', '#C9FA00')",
    ):
        if fragment not in branding_context:
            fail(f"branding provider is not enforcing canonical theme behavior: {fragment}", failures)
    if "rgba(11,31,68,.12)" in foundation_brand_tokens:
        fail("retired navy remains in the shared primary hover token", failures)
    if "root.style.setProperty('--av-primary-soft-hover'" not in branding_context:
        fail("theme provider must set a theme-aware primary hover token", failures)
    if "Inter'" in branding_settings or "Poppins" in branding_settings or "Roboto" in branding_settings:
        fail("branding settings must not offer non-canonical product typefaces", failures)
    for mode in ("value: 'light'", "value: 'dark'", "value: 'system'"):
        if mode not in branding_settings:
            fail(f"branding settings must expose explicit and system theme mode: {mode}", failures)
    if 'name="theme-color" content="#08070C"' not in index_html:
        fail("index.html theme-color must use canonical Obsidian", failures)
    if '<p className="av-home-kicker">Business, in sync.</p>' not in landing:
        fail("the public homepage must lead with the canonical Avenize brand line", failures)
    if re.search(r"Acme Industries|₦(?:2\.4m|480k)|Owner · Ada", landing, re.IGNORECASE):
        fail("the public homepage must not present fictional customer or financial records as real", failures)
    if "Not real customer data" not in landing or "Skip to main content" not in landing:
        fail("the public homepage must disclose illustrative workflow content and expose a skip link", failures)
    if re.search(r"Geist|Google Sans", index_css, re.IGNORECASE):
        fail("src/index.css must not identify a retired runtime typeface", failures)

    required_css_fragments = [
        "--av-primary: #08070C",
        "--av-action-text: #FFFFFF",
        "--av-accent: #C9FA00",
        "--av-surface: #FFFFFF",
        "--av-surface-2: #F5F5F0",
        "--av-surface-3: #E7EBE2",
        "--av-text-muted: #5F6963",
        "--av-gradient: none",
        "--av-atmosphere: none",
        "--av-glass-blur: 0px",
        "backdrop-filter: none",
    ]
    for fragment in required_css_fragments:
        if fragment not in brand_css:
            fail(f"canonical brand CSS missing required neutral-first rule: {fragment}", failures)

    if "input::placeholder,\ntextarea::placeholder" not in brand_css:
        fail("light-theme form placeholders must use the readable shared text-muted token", failures)
    dark_theme_fragments = [
        ':root:is(.dark,[data-theme="dark"],[data-color-scheme="dark"])',
        '--av-surface: #08070C',
        '--av-surface-2: #1B1920',
        '--av-text: #F5F5F0',
        '--av-primary: #C9FA00',
        '--av-action-text: #08070C',
        '--av-primary-soft-hover: rgba(201,250,0,.12)',
        'prefers-color-scheme: dark',
        'background: #C9FA00 !important',
        'color: #08070C !important',
        ':not([data-theme="light"])',
        '[class~="bg-white"]',
        '[class~="text-black"]',
        'prefers-color-scheme: dark',
        'background-color: var(--av-surface-elevated) !important',
        'outline-color: #C9FA00',
        '[class~=\"border-black/5\"]',
        '[class~=\"bg-black/[0.02]\"]',
        '[class~=\"bg-[var(--av-primary)]\"]',
        'color: var(--av-action-text) !important',
    ]
    for fragment in dark_theme_fragments:
        if fragment not in brand_css:
            fail(f"canonical dark theme is missing required rule: {fragment}", failures)

    app_dark_fragments = (
        ':root:is(.dark,[data-theme="dark"],[data-color-scheme="dark"])[data-avenize-surface="app"]',
        '--av-text: #F5F5F0',
        '--av-surface: #08070C',
        '--av-surface-2: #1B1920',
        '--av-action-text: #08070C',
        'prefers-color-scheme: dark',
    )
    for fragment in app_dark_fragments:
        if fragment not in brand_css:
            fail(f"authenticated app dark theme is missing required token: {fragment}", failures)

    required_app_fragments = [
        "--av-primary: #08070C",
        "--av-accent: #C9FA00",
        "--av-surface-2: #F5F5F0",
    ]
    for fragment in required_app_fragments:
        if fragment not in app_css:
            fail(f"authenticated app palette missing v5 token: {fragment}", failures)
    required_foundation_fragments = [
        "--av-brand-obsidian: #08070C",
        "--av-brand-lime: #C9FA00",
        "--av-mark-obsidian: #08070C",
        "--av-mark-lime: #C9FA00",
        "--av-brand-navy: var(--av-brand-obsidian)",
        "--av-brand-gold: var(--av-brand-lime)",
        "--av-mark-navy: var(--av-mark-obsidian)",
        "--av-mark-cyan: var(--av-mark-lime)",
    ]
    for fragment in required_foundation_fragments:
        if fragment not in foundation_css:
            fail(f"design foundation missing v5 brand token or compatibility alias: {fragment}", failures)
    for fragment in ("--av-primary:var(--av-brand-obsidian)", "--av-accent:var(--av-brand-lime)", "--av-gradient:none", "--av-glass-blur:0px"):
        if fragment not in foundation_brand_css:
            fail(f"base brand stylesheet missing v5 cascade rule: {fragment}", failures)
    for retired in ("#0B1F44", "#D4AF37", "#086CFF", "#0ED7FF"):
        if retired.lower() in foundation_css.lower() or retired.lower() in foundation_brand_css.lower():
            fail(f"retired navy/gold/blue/cyan identity token remains in foundation CSS: {retired}", failures)
    if "--av-font-editorial:" not in visual_css or "Hanken Grotesk Variable" not in visual_css:
        fail("the visual system must use Hanken Grotesk Variable for editorial and product typography", failures)
    if re.search(r"Georgia|Times New Roman|Playfair Display", visual_css, re.IGNORECASE):
        fail("secondary editorial typefaces are not permitted in the Avenize visual system", failures)
    if re.search(r"font\s*:[^;{}]*\bsystem-ui\b|font-family\s*:\s*system-ui\b", foundation_css, re.IGNORECASE):
        fail("the design foundation must route display typography through the Hanken brand token", failures)
    for fragment in ("--av-home-ink:#08070C", "--av-home-gold:#C9FA00", "--av-home-dark:#08070C", ".av-skip-link:focus"):
        if fragment not in homepage_css:
            fail(f"homepage runtime is missing v5 identity/accessibility rule: {fragment}", failures)

    for fragment in (
        ".av-home-nav__cta{display:inline-flex;align-items:center;justify-content:center;gap:9px;align-self:stretch;padding:0 22px;background:#C9FA00;color:#08070C",
        ".av-home-primary{background:#C9FA00;color:#08070C",
        ".av-home-primary:hover{transform:translateY(-2px);background:#D7FF45",
        ".av-home-nav__mobile-actions a:last-child{background:#C9FA00;color:#08070C}",
    ):
        if fragment not in homepage_css:
            fail(f"homepage primary actions must use Electric Lime with Obsidian text: {fragment}", failures)

    # Check the final declaration for each property independently. Responsive
    # rules may later hide a CTA without redefining its brand colors.
    if last_css_declaration(homepage_css, ".av-home-primary", "background") != "#C9FA00" or last_css_declaration(homepage_css, ".av-home-primary", "color") != "#08070C":
        fail("the final effective homepage hero action must be Electric Lime with Obsidian text", failures)
    if last_css_declaration(homepage_css, ".av-home-primary:hover", "background") != "#D7FF45":
        fail("the final effective homepage hero action hover must remain Electric Lime", failures)
    if last_css_declaration(homepage_css, ".av-home-nav__cta", "background") != "#C9FA00" or last_css_declaration(homepage_css, ".av-home-nav__cta", "color") != "#08070C":
        fail("the final effective homepage navigation action must be Electric Lime with Obsidian text", failures)
    if re.search(r"\b(?:Inter|Poppins|Roboto)\b", discovery_css, re.IGNORECASE):
        fail("static marketing typography must resolve through Hanken Grotesk Variable, not Inter/Poppins/Roboto", failures)
    if "#0b1f44" in design_refinement_css.lower() or "--av-home-blue" in design_refinement_css:
        fail("public interaction focus states must not fall back to the retired navy identity", failures)
    for fragment in ("var(--av-accent, #C9FA00)",):
        if fragment not in design_refinement_css:
            fail("public interaction focus states must use the canonical Electric Lime accent", failures)

    if "rgba(72,101,185,.10)" in homepage_css:
        fail("homepage hero must not retain the retired blue atmospheric accent", failures)
    for retired in ("#0b1f44", "#d4af37", "#3659e8", "#8a43c7"):
        if retired in homepage_css.lower():
            fail(f"retired homepage identity colour remains: {retired}", failures)
    for retired in ("#8B5CF6", "#6366F1", "from-purple-", "via-purple-", "to-purple-"):
        if retired.lower() in brand_css.lower() or retired.lower() in app_css.lower():
            fail(f"retired AI/gradient identity token remains in canonical app brand CSS: {retired}", failures)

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
    if '"name": "avenize"' not in wrangler or '"main": "./cloudflare/worker.ts"' not in wrangler:
        fail("wrangler.jsonc must keep the canonical Avenize Worker entrypoint", failures)
    if cloudflare_workflow:
        if "workflow_dispatch:" not in cloudflare_workflow or "inputs.confirm" not in cloudflare_workflow:
            fail("Cloudflare production promotion must remain explicit/manual", failures)
        if "github.ref == 'refs/heads/main'" not in cloudflare_workflow or "inputs.confirm == 'PROMOTE'" not in cloudflare_workflow:
            fail("Cloudflare production promotion must remain restricted to main + PROMOTE", failures)

    print("=== Avenize Brand Constitution gate ===")
    print("brand: Business, in sync.")
    print("typeface: Hanken Grotesk Variable (self-hosted)")
    print("visual identity: Obsidian + Electric Lime, neutral-first restraint, human, non-AI")
    print("production route: Cloudflare; Vercel Git deployments disabled")

    failures.extend(check_runtime_identity())
    failures.extend(check_runtime_css_identity())

    if failures:
        print("\nBRAND CONSTITUTION VIOLATIONS:")
        for failure in failures:
            print(f"  ✗ {failure}")
        return 1

    print("PASS: Avenize Brand Constitution is enforced.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
