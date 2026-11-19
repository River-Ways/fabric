#!/usr/bin/env python3
"""Avenize brand accessibility and identity-boundary gate.

Deterministic source-level checks; browser-based axe, keyboard and visual QA
remain separate acceptance evidence.
"""
from __future__ import annotations
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MINIMUM_CONTRAST = 4.5
CONTRAST_PAIRS = (
    ("light primary text on white", "#08070C", "#FFFFFF"),
    ("light primary text on Soft White", "#08070C", "#F5F5F0"),
    ("light primary text on stone", "#08070C", "#E7EBE2"),
    ("light secondary text on Soft White", "#454D4D", "#F5F5F0"),
    ("light muted text on Soft White", "#5F6963", "#F5F5F0"),
    ("light muted text on white", "#5F6963", "#FFFFFF"),
    ("light action text on obsidian", "#FFFFFF", "#08070C"),
    ("dark primary text on obsidian", "#F5F5F0", "#08070C"),
    ("dark primary text on dark surface", "#F5F5F0", "#1B1920"),
    ("dark secondary text on dark surface", "#D9D9D2", "#1B1920"),
    ("dark muted text on obsidian", "#A7A79F", "#08070C"),
    ("dark action text on electric lime", "#08070C", "#C9FA00"),
    ("dark body text on dark background", "#F5F5F0", "#0D0B12"),
)

def channel(value: int) -> float:
    value /= 255
    return value / 12.92 if value <= 0.04045 else ((value + 0.055) / 1.055) ** 2.4

def relative_luminance(hex_color: str) -> float:
    if not re.fullmatch(r"#[0-9a-fA-F]{6}", hex_color):
        raise ValueError(f"Expected a six-digit hex colour, got {hex_color!r}")
    red, green, blue = (int(hex_color[index:index + 2], 16) for index in (1, 3, 5))
    return 0.2126 * channel(red) + 0.7152 * channel(green) + 0.0722 * channel(blue)

def contrast_ratio(foreground: str, background: str) -> float:
    first, second = sorted((relative_luminance(foreground), relative_luminance(background)), reverse=True)
    return (first + 0.05) / (second + 0.05)

def read(path: str) -> str:
    target = ROOT / path
    if not target.is_file():
        raise FileNotFoundError(f"Required brand source is missing: {path}")
    return target.read_text(encoding="utf-8", errors="ignore")

def check_contrast() -> list[str]:
    failures = []
    for label, foreground, background in CONTRAST_PAIRS:
        ratio = contrast_ratio(foreground, background)
        if ratio < MINIMUM_CONTRAST:
            failures.append(f"{label}: {ratio:.2f}:1 is below WCAG AA 4.5:1 ({foreground} on {background})")
    return failures

def check_source_contracts() -> list[str]:
    failures = []
    try:
        branding = read("src/lib/BrandingContext.tsx")
        app_css = read("src/styles/app-brand-overrides.css")
        brand_css = read("src/styles/avenize-brand-final.css")
        homepage_css = read("src/styles/avenize-homepage-excellence.css")
        landing = read("src/pages/LandingCanonical.tsx")
        brand_settings = read("src/pages/BrandingSettings.tsx")
        brand_mark = read("src/components/AvenizeMark.tsx")
    except (OSError, FileNotFoundError) as error:
        return [str(error)]

    tenant_contracts = (
        "root.style.setProperty('--av-tenant-primary', branding.primary_color)",
        "root.style.setProperty('--av-tenant-accent', branding.accent_color)",
        "root.style.setProperty('--av-primary', palette.primary)",
        "root.style.setProperty('--av-accent', '#C9FA00')",
    )
    for fragment in tenant_contracts:
        if fragment not in branding:
            failures.append(f"tenant/master identity boundary is missing: {fragment}")

    # Branding must follow the selected subsidiary and persist the latest edit,
    # not the stale React render captured before the debounce timer fires.
    for fragment in (
        "useActiveBusinessId(staff)",
        ".eq('business_id', businessId)",
        "const snapshot = brandingRef.current",
        "upsert({ ...snapshot, business_id: targetBusinessId",
        "branding.favicon_url || '/favicon.svg'",
    ):
        if fragment not in branding:
            failures.append(f"active-business branding contract is missing: {fragment}")
    if "primary: '#08070C', accent: '#C9FA00'" not in brand_settings:
        failures.append("Avenize Default preset must persist concrete canonical colour values")
    if "Used in business-branded exports and customer-facing assets" not in brand_settings:
        failures.append("tenant colour controls must not claim to override Avenize app chrome")
    forbidden = (
        "root.style.setProperty('--av-primary', branding.primary_color)",
        "root.style.setProperty('--av-accent', branding.accent_color)",
        "root.style.setProperty('--av-surface', branding.background_color)",
        "root.style.setProperty('--av-text', branding.text_color)",
    )
    for fragment in forbidden:
        if fragment in branding:
            failures.append(f"tenant branding must not override Avenize product chrome: {fragment}")
    if "variant = 'mono'" not in brand_mark or "var(--av-mark-filter" not in brand_mark or "--av-mark-filter: brightness(0) invert(1)" not in brand_css:
        failures.append("Avenize master mark must use adaptive high-contrast monochrome artwork on light/dark surfaces")

    if ":focus-visible" not in app_css:
        failures.append("authenticated app must provide visible keyboard focus")
    if ":focus-visible" not in homepage_css:
        failures.append("public marketing surface must provide visible keyboard focus")
    reduced = re.compile(r"@media\s*\(prefers-reduced-motion:\s*reduce\)", re.IGNORECASE)
    if not reduced.search(brand_css):
        failures.append("authenticated app must respect prefers-reduced-motion")
    if not reduced.search(homepage_css):
        failures.append("public marketing surface must respect prefers-reduced-motion")
    if "Skip to main content" not in landing or ".av-skip-link:focus" not in homepage_css:
        failures.append("public marketing surface must expose a keyboard-operable skip link")

    for label, source in (("BrandingContext", branding), ("runtime brand CSS", brand_css)):
        for token in ("#08070C", "#C9FA00", "#F5F5F0", "#E7EBE2", "#68716C"):
            if token not in source:
                failures.append(f"{label} is missing canonical brand token {token}")
    return failures

def main() -> int:
    failures = check_contrast() + check_source_contracts()
    print("=== Avenize Brand Accessibility & Identity Boundary ===")
    print(f"WCAG AA contrast pairs checked: {len(CONTRAST_PAIRS)} (minimum 4.5:1)")
    print("Surfaces checked: authenticated app + public marketing")
    print("Identity boundary: tenant colours isolated from Avenize product chrome")
    if failures:
        print("\nBRAND ACCESSIBILITY VIOLATIONS:")
        for failure in failures:
            print(f"  ✗ {failure}")
        return 1
    print("PASS: source-level brand accessibility and identity-boundary checks passed.")
    return 0

if __name__ == "__main__":
    sys.exit(main())
