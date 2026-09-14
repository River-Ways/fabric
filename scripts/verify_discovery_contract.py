#!/usr/bin/env python3
"""Verify Avenize's public SEO/AEO/GEO discovery contract."""
from __future__ import annotations

import re
import sys
from pathlib import Path
from urllib.parse import urlparse

ROOT = Path(__file__).resolve().parents[1]
PUBLIC = ROOT / "public"
CANONICAL_ORIGIN = "https://avenize.com"
DISCOVERY_PREFIXES = ("/alternatives", "/answers", "/compare")


def fail(message: str) -> None:
    print(f"DISCOVERY CONTRACT FAIL: {message}", file=sys.stderr)
    raise SystemExit(1)


def read(path: Path) -> str:
    if not path.is_file():
        fail(f"missing required file: {path.relative_to(ROOT)}")
    return path.read_text(encoding="utf-8")


def expected_html_path(pathname: str) -> Path:
    if pathname == "/":
        return ROOT / "index.html"
    return PUBLIC / pathname.strip("/") / "index.html"


def verify_static_discovery_page(url: str) -> None:
    parsed = urlparse(url)
    pathname = parsed.path.rstrip("/") or "/"
    if not pathname.startswith(DISCOVERY_PREFIXES):
        return

    html = expected_html_path(pathname)
    content = read(html)
    canonical = re.search(r'<link rel="canonical" href="([^"]+)"', content)
    if not canonical or canonical.group(1).rstrip("/") != url.rstrip("/"):
        fail(f"canonical mismatch for {pathname}")
    if not re.search(r'<meta[^>]+name="robots"[^>]+content="index,\s*follow', content):
        fail(f"discovery page is not explicitly indexable: {pathname}")
    if "application/ld+json" not in content:
        fail(f"discovery page is missing structured data: {pathname}")
    for required in ("og:title", "og:description", "og:url"):
        if f'property="{required}"' not in content:
            fail(f"discovery page missing OpenGraph metadata {required}: {pathname}")


def main() -> int:
    sitemap = read(PUBLIC / "sitemap.xml")
    robots = read(PUBLIC / "robots.txt")
    llms = read(PUBLIC / "llms.txt")
    llms_full = read(PUBLIC / "llms-full.txt")
    vercel = read(ROOT / "vercel.json")

    if CANONICAL_ORIGIN not in vercel:
        fail("vercel.json is not aligned to canonical origin https://avenize.com")
    if '"rewrites"' not in vercel or '"destination":"/index.html"' not in vercel:
        fail("SPA fallback rewrite contract changed unexpectedly")

    locs = re.findall(r"<loc>([^<]+)</loc>", sitemap)
    if not locs:
        fail("sitemap contains no URLs")
    if len(locs) != len(set(locs)):
        fail("sitemap contains duplicate URLs")

    for url in locs:
        parsed = urlparse(url)
        if f"{parsed.scheme}://{parsed.netloc}" != CANONICAL_ORIGIN:
            fail(f"non-canonical sitemap origin: {url}")
        if parsed.query or parsed.fragment:
            fail(f"sitemap URL contains query/fragment: {url}")
        verify_static_discovery_page(url)

    for hub in ("alternatives", "answers", "compare"):
        read(PUBLIC / hub / "index.html")

    required_robots = [
        "Allow: /alternatives",
        "Allow: /answers",
        "Allow: /compare",
        "Disallow: /app",
        "Disallow: /riverways-admin",
        "Disallow: /platform-ops",
        "Disallow: /onboarding",
        "Sitemap: https://avenize.com/sitemap.xml",
    ]
    for rule in required_robots:
        if rule not in robots:
            fail(f"robots.txt missing required rule: {rule}")

    for token in ("Avenize", "/alternatives", "/answers", "/compare", "ai-citation"):
        if token not in llms:
            fail(f"llms.txt missing discovery truth token: {token}")
    for token in ("Business Brain", "multi-subsidiary", "/alternatives/", "/answers/", "/compare/"):
        if token not in llms_full:
            fail(f"llms-full.txt missing discovery truth token: {token}")

    print(f"DISCOVERY CONTRACT PASS: {len(locs)} sitemap URLs; discovery pages, schema, metadata, robots, llms and canonical host aligned")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
