#!/usr/bin/env python3
"""Give every public marketing page the shared Avenize header and footer.

The public site is pre-rendered static HTML. Before this script, 33 of 36
pages had no navigation at all and a handful had one-off variants, so a
visitor landing on /answers/* or /features/* could not reach pricing or the
product pages. This injects ONE canonical header/footer so the public site
reads as a single, navigable site.

Idempotent: re-running replaces the injected blocks rather than duplicating
them. The discovery contract gate (canonical, robots, og:*, ld+json) is not
touched.
"""
import pathlib
import re

ROOT = pathlib.Path('public')

NAV = (
    '<header class="nav"><div class="wrap navin">'
    '<a class="brand" href="/">Avenize</a>'
    '<nav class="navlinks" aria-label="Primary">'
    '<a href="/pricing">Pricing</a>'
    '<a href="/answers">Answers</a>'
    '<a href="/compare">Compare</a>'
    '<a href="/alternatives">Alternatives</a>'
    '<a href="/security">Security</a>'
    '<a class="button" href="/signup">Get started</a>'
    '</nav></div></header>'
)

FOOTER = (
    '<footer class="footer"><div class="wrap">'
    '<nav aria-label="Footer" class="navlinks">'
    '<a href="/pricing">Pricing</a>'
    '<a href="/answers">Answers</a>'
    '<a href="/compare">Compare</a>'
    '<a href="/alternatives">Alternatives</a>'
    '<a href="/security">Security</a>'
    '<a href="/privacy">Privacy</a>'
    '<a href="/terms">Terms</a>'
    '<a href="/contact">Contact</a>'
    '</nav>'
    '<p>Avenize — The Business Operating System</p>'
    '</div></footer>'
)

NAV_RE = re.compile(r'<header class="nav">.*?</header>', re.S)
FOOTER_RE = re.compile(r'<footer class="footer">.*?</footer>', re.S)


def inject(html: str) -> str:
    if NAV_RE.search(html):
        html = NAV_RE.sub(NAV, html, count=1)
    else:
        html = html.replace('<body>', '<body>' + NAV, 1)
    if FOOTER_RE.search(html):
        html = FOOTER_RE.sub(FOOTER, html, count=1)
    else:
        html = html.replace('</body>', FOOTER + '</body>', 1)
    return html


def main() -> None:
    changed = 0
    for path in sorted(ROOT.rglob('index.html')):
        original = path.read_text(encoding='utf-8')
        updated = inject(original)
        if updated != original:
            path.write_text(updated, encoding='utf-8')
            changed += 1
            print(f'updated {path.relative_to(ROOT)}')
    print(f'{changed} public pages now share the canonical header and footer')


if __name__ == '__main__':
    main()
