#!/usr/bin/env python3
"""Avenize Brand Constitution — runtime identity and release-route gate.

This gate protects the v4 Avenize identity:
- The Avenue for Business
- Hanken Grotesk Variable typography
- Obsidian (#171D20) + Electric Lime (#C6F36A), applied with neutral-first restraint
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
    branding_context = read("src/lib/BrandingContext.tsx")
    index_css = read("src/index.css")
    dark_theme_css = read("src/styles/dark-theme-overrides.css")
    css_entry = read("src/styles/avenize.css")
    brand_css = read("src/styles/avenize-brand-final.css")
    visual_css = read("src/styles/avenize-visual-system.css")
    constitution_css = read("src/styles/avenize-design-constitution.css")
    app_css = read("src/styles/app-brand-overrides.css")
    marketing_css = read("src/styles/avenize-marketing-site-refinement.css")
    index_html = read("index.html")
    public_marketing_html = read("public/marketing/index.html")
    cloudflare_workflow = read_if_exists(".github/workflows/cloudflare-production.yml")
    wrangler = read("wrangler.jsonc")

    if "root.style.setProperty('--av-tenant-primary', branding.primary_color)" not in branding_context or "root.style.setProperty('--av-tenant-accent', branding.accent_color)" not in branding_context:
        fail("tenant brand colours must be isolated to --av-tenant-* tokens", failures)
    if "root.style.setProperty('--av-primary', palette.primary)" not in branding_context or "primary: '#171D20'" not in branding_context or "primary: '#C6F36A'" not in branding_context:
        fail("Avenize product primary must remain invariant across tenant branding", failures)
    if "root.style.setProperty('--av-accent', '#C6F36A')" not in branding_context:
        fail("Avenize product accent must remain Electric Lime across tenant branding", failures)
    if "root.style.setProperty('--av-primary', branding.primary_color)" in branding_context or "root.style.setProperty('--av-accent', branding.accent_color)" in branding_context:
        fail("tenant palette values must never feed Avenize product tokens", failures)
    if "root.style.setProperty('--av-tenant-dark-primary', branding.dark_primary_color)" not in branding_context:
        fail("dark tenant colours must remain available only through tenant-scoped tokens", failures)
    if "Hanken Grotesk Variable" not in branding_context:
        fail("workspace branding provider must enforce Hanken Grotesk Variable", failures)

    deps = package.get("dependencies", {})
    if deps.get("@fontsource-variable/hanken-grotesk") != "5.3.0":
        fail("package.json must pin @fontsource-variable/hanken-grotesk to 5.3.0", failures)
    if "@fontsource-variable/hanken-grotesk/wght.css" not in main_ts:
        fail("src/main.tsx must load the self-hosted Hanken Grotesk Variable font", failures)
    if "--av-font-sans:" not in brand_css or "Hanken Grotesk Variable" not in brand_css:
        fail("the canonical brand CSS must define Hanken Grotesk Variable as --av-font-sans", failures)
    if not re.search(r"--av-font-editorial:\s*var\(--av-font-product\)", visual_css):
        fail("editorial hierarchy must use the canonical Hanken product font, not a second typeface", failures)
    home_css = (ROOT / "src/styles/avenize-homepage-excellence.css").read_text(encoding="utf-8")
    if any(token in home_css for token in ("--av-home-gold", "--av-home-blue", "rgba(212,175,55")):
        fail("public homepage must not retain legacy gold/blue accent tokens", failures)
    if "html.dark .av-home-excellence" not in dark_theme_css:
        fail("public homepage must define the dark theme surface", failures)

    if 'button, [role="button"] { min-height: 44px; }' not in index_css:
        fail("mobile interactive controls must preserve the 44px touch-target baseline", failures)
    if "@custom-variant dark (&:where(.dark, .dark *));" not in index_css or 'html.dark [data-avenize-surface="app"]' not in dark_theme_css:
        fail("light/dark mode must be controlled by the selected theme and map authenticated surfaces to semantic tokens", failures)
    if "#product .feature-visual span{font-family:var(--av-font-product)!important}" not in constitution_css:
        fail("public product feature labels must use the canonical Hanken product font", failures)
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
    if "The Avenue for Business" not in public_marketing_html:
        fail("public marketing entrypoint must visibly carry the canonical brand line: The Avenue for Business", failures)
    if 'property="og:site_name" content="Avenize — The Avenue for Business"' not in public_marketing_html:
        fail("public marketing metadata must identify Avenize and its canonical brand line", failures)

    required_css_fragments = [
        "--av-primary: #171D20",
        "--av-surface: #FFFFFF",
        "--av-surface-2: #F4F6F1",
        "--av-surface-3: #E7EBE2",
        "--av-text: #171D20",
        "--av-border: #E1E7DE",
        "--av-accent: #C6F36A",
        "--av-gradient: none",
        "--av-atmosphere: none",
        "--av-glass-blur: 0px",
        "backdrop-filter: none",
    ]
    for fragment in required_css_fragments:
        if fragment not in brand_css:
            fail(f"canonical brand CSS missing required v4 identity rule: {fragment}", failures)

    required_app_fragments = [
        "--av-primary: #171D20",
        "--av-text: #171D20",
        "--av-surface-2: #F4F6F1",
        "--av-border: #E1E7DE",
    ]
    for fragment in required_app_fragments:
        if fragment not in app_css:
            fail(f"authenticated app override missing canonical v4 token: {fragment}", failures)

    required_marketing_fragments = [
        "background: var(--av-home-bg)",
        "border-bottom: 1px solid var(--av-border)",
        "background: var(--av-surface-2)",
        "outline: 2px solid var(--av-primary)",
    ]
    for fragment in required_marketing_fragments:
        if fragment not in marketing_css:
            fail(f"public marketing refinement missing shared design token: {fragment}", failures)

    # The final runtime layer is imported after the compatibility layer. Guard
    # against the exact cascade regression that previously reintroduced the
    # retired black/gray palette after the constitution had been updated.
    retired_palette = ("#111111", "#F5F5F5", "#E7E7E7", "#71717A", "#52525B")
    for retired in retired_palette:
        if retired.lower() in brand_css.lower() or retired.lower() in app_css.lower():
            fail(f"retired palette token remains in active brand override: {retired}", failures)
    for retired in ("#8B5CF6", "#6366F1", "from-purple-", "via-purple-", "to-purple-"):
        if retired.lower() in brand_css.lower() or retired.lower() in app_css.lower():
            fail(f"retired AI/gradient identity token remains in canonical app brand CSS: {retired}", failures)

    if "import './styles/avenize.css'" not in main_ts:
        fail("src/main.tsx must use the single canonical stylesheet entrypoint", failures)
    if 'import "../index.css"' not in css_entry or 'import "./avenize-brand-final.css"' not in css_entry or css_entry.find('import "../index.css"') > css_entry.find('import "./avenize-brand-final.css"'):
        fail("the canonical stylesheet entrypoint must load index.css before runtime overrides", failures)

    # Core brand tokens are owned by the final brand layer. Later layers may
    # consume them and define surface-specific tokens, but must not silently
    # redefine the global or authenticated-app palette after the owner layer.
    imports = re.findall(r"""@import\s+[\"']([^\"']+)[\"']""", css_entry)
    try:
        brand_index = imports.index("./avenize-brand-final.css")
    except ValueError:
        brand_index = -1
    if brand_index < 0:
        fail("canonical brand owner layer is missing from stylesheet import order", failures)
    else:
        protected_tokens = ("--av-primary", "--av-primary-hover", "--av-text", "--av-text-secondary", "--av-text-muted", "--av-border", "--av-surface-2", "--av-accent")
        for raw_import in imports[brand_index + 1:]:
            later_path = (ROOT / "src/styles" / raw_import).resolve()
            if not later_path.exists():
                fail(f"stylesheet import cannot be resolved: {raw_import}", failures)
                continue
            later_source = later_path.read_text(encoding="utf-8", errors="ignore")
            if raw_import == "./dark-theme-overrides.css":
                # Dark mode is the one intentional, explicit theme layer allowed
                # to override brand tokens, and only beneath html.dark.
                for match in re.finditer(r"([^{}]+)\{([^{}]*)\}", later_source, re.S):
                    selector, declarations = match.group(1).strip(), match.group(2)
                    if any(re.search(re.escape(token) + r"\s*:", declarations) for token in protected_tokens) and "html.dark" not in selector:
                        fail("dark theme token overrides must be scoped to html.dark", failures)
                continue
            for match in re.finditer(r"([^{}]+)\{([^{}]*)\}", later_source, re.S):
                selector, declarations = match.group(1).strip(), match.group(2)
                if ":root" not in selector and '[data-avenize-surface="app"]' not in selector:
                    continue
                for token in protected_tokens:
                    if re.search(re.escape(token) + r"\s*:", declarations):
                        fail(f"{raw_import} redefines protected brand token {token} after the canonical brand layer", failures)

    if vercel.get("git", {}).get("deploymentEnabled") is not False:
        fail("vercel.json must set git.deploymentEnabled=false", failures)
    if vercel.get("github", {}).get("autoAlias") is not False:
        fail("vercel.json must set github.autoAlias=false", failures)
    if package.get("scripts", {}).get("deploy") != "npm run deploy:cloudflare":
        fail("package.json deploy script must target Cloudflare", failures)
    if '"name": "fabric"' not in wrangler or '"main": "./cloudflare/worker.ts"' not in wrangler:
        fail("wrangler.jsonc must keep the canonical Avenize Worker entrypoint", failures)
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
