#!/usr/bin/env python3
"""Verify Avenize public SEO/AEO/GEO discovery contract."""
from pathlib import Path
from urllib.parse import urlparse
import re, sys
ROOT=Path(__file__).resolve().parents[1]; PUBLIC=ROOT/'public'; ORIGIN='https://avenize.com'
PREFIXES=('/alternatives','/answers','/compare')
def fail(msg): print(f'DISCOVERY CONTRACT FAIL: {msg}', file=sys.stderr); raise SystemExit(1)
def read(path):
    if not path.is_file(): fail(f'missing required file: {path.relative_to(ROOT)}')
    return path.read_text(encoding='utf-8')
def expected(pathname): return ROOT/'index.html' if pathname=='/' else PUBLIC/pathname.strip('/')/'index.html'
def verify_page(url):
    p=urlparse(url); path=p.path.rstrip('/') or '/'
    if not path.startswith(PREFIXES): return
    c=read(expected(path))
    canonical=re.search(r'<link rel="canonical" href="([^"]+)"',c)
    if not canonical or canonical.group(1).rstrip('/') != url.rstrip('/'): fail(f'canonical mismatch: {path}')
    if not re.search(r'<meta[^>]+name="robots"[^>]+content="index,\s*follow',c): fail(f'not indexable: {path}')
    for token in ('application/ld+json','og:title','og:description','og:url'):
        if token not in c: fail(f'{path} missing {token}')
def main():
    sitemap=read(PUBLIC/'sitemap.xml'); robots=read(PUBLIC/'robots.txt'); llms=read(PUBLIC/'llms.txt'); full=read(PUBLIC/'llms-full.txt'); worker=read(ROOT/'cloudflare/worker.ts'); wrangler=read(ROOT/'wrangler.jsonc'); route_meta=read(ROOT/'src/components/RouteMeta.tsx')
    if ORIGIN not in sitemap or ORIGIN not in robots: fail('canonical origin mismatch')
    if "app.avenize.com" not in worker or "avenize.com" not in worker: fail('Cloudflare Worker host routing contract missing')
    if "STATIC_MARKETING_PAGES" not in worker or "fetchStaticMarketingPage" not in worker: fail('Cloudflare Worker marketing route contract missing')
    static_manifest = worker.split('const STATIC_MARKETING_PAGES = new Set([', 1)[1].split('])', 1)[0]
    if "STATIC_MARKETING_PREFIXES" not in worker or "STATIC_MARKETING_PREFIXES.some" not in worker: fail('Cloudflare Worker must map nested SEO routes to their static HTML artifacts')
    if "if (isStaticPrefix && !isKnownStaticPage) return new Response('Not Found', { status: 404 })" not in worker: fail('unknown nested SEO routes must return 404 rather than the SPA shell')
    if "if (staticPage) return withSecurityHeaders(staticPage, host, url.pathname)" not in worker: fail('missing static SEO artifacts must not fall through to the SPA shell')
    for token in ("'/pricing'", "'/signup'", "meta[property=\"og:title\"]", "meta[property=\"og:description\"]"):
        if token not in route_meta: fail(f'RouteMeta missing route-aware SEO contract: {token}')
    if "'/login'" in route_meta.split('const PUBLIC_ROUTES',1)[1].split('])',1)[0]: fail('login must not be in the indexable public route set')
    if '"not_found_handling": "single-page-application"' not in wrangler or '"run_worker_first"' not in wrangler: fail('Cloudflare SPA fallback / Worker routing configuration missing')
    locs=re.findall(r'<loc>([^<]+)</loc>',sitemap)
    if not locs: fail('sitemap empty')
    if len(locs)!=len(set(locs)): fail('sitemap duplicate URLs')
    for u in locs:
        p=urlparse(u)
        if f'{p.scheme}://{p.netloc}'!=ORIGIN: fail(f'non-canonical sitemap origin: {u}')
        if p.query or p.fragment: fail(f'sitemap query/fragment: {u}')
        normalized_path = p.path.rstrip('/') or '/'
        if normalized_path.startswith(PREFIXES) and f"'{normalized_path}'" not in static_manifest:
            fail(f'Cloudflare Worker static route missing from explicit manifest: {normalized_path}')
        verify_page(u)
    for hub in ('alternatives','answers','compare'): read(PUBLIC/hub/'index.html')
    audience_page=read(PUBLIC/'answers'/'who-is-avenize-for'/'index.html')
    for token in ('Who is Avenize for?','Is Avenize only for business owners?','employees','invited team member','FAQPage','og:image','twitter:card'):
        if token not in audience_page: fail(f'audience answer page missing required content/metadata: {token}')
    answers_hub=read(PUBLIC/'answers'/'index.html')
    if 'href="/answers/who-is-avenize-for"' not in answers_hub: fail('Answers hub does not link to the audience answer page')
    if 'href="/answers/small-business-management-software"' not in answers_hub: fail('Answers hub does not link to the small-business software buying guide')
    if 'href="/answers/manage-business-whatsapp-spreadsheets"' not in answers_hub: fail('Answers hub does not link to the WhatsApp/spreadsheet operations guide')
    if 'href="/answers/business-management-software-pricing-guide"' not in answers_hub: fail('Answers hub does not link to the pricing guide')
    if 'href="/answers/business-management-software-for-consultants"' not in answers_hub: fail('Answers hub does not link to the consultant/agency guide')
    if 'href="/answers/all-in-one-business-software"' not in answers_hub: fail('Answers hub does not link to the all-in-one evaluation guide')
    if 'data-filter="buying"' not in answers_hub or 'data-filter="operations"' not in answers_hub or 'data-filter="product"' not in answers_hub: fail('Answers library is missing resource-type filters')
    if 'data-intent-filter="ready-to-buy"' not in answers_hub or 'data-intent-filter="compare"' not in answers_hub: fail('Answers library is missing buyer-intent filters')
    if 'data-audience-filter="business-owners"' not in answers_hub or 'data-audience-filter="technical-evaluators"' not in answers_hub: fail('Answers library is missing audience filters')
    if 'data-query="best business management software"' not in answers_hub: fail('Answers library is missing buyer-search shortcuts')
    if answers_hub.count('data-intent=') < 7 or answers_hub.count('data-audience=') < 7: fail('Every indexed resource must be classified by intent and audience')
    if '/answers/library.js' not in answers_hub or '/answers/library.css' not in answers_hub: fail('Answers library is missing its search/filter assets')
    for path, title in (
        ('small-business-management-software', 'Small Business Management Software: What to Look For'),
        ('manage-business-whatsapp-spreadsheets', 'How to Manage a Business Beyond WhatsApp and Spreadsheets'),
        ('business-management-software-pricing-guide', 'Business Management Software Pricing: How to Compare Total Cost'),
        ('business-management-software-for-consultants', 'Business Management Software for Consultants and Agencies'),
        ('all-in-one-business-software', 'All-in-One Business Management Software: What Should Be Connected?'),
    ):
        article = read(PUBLIC/'answers'/path/'index.html')
        if title not in article: fail(f'new buyer-intent guide missing expected title: {path}')
        if 'FAQPage' not in article or 'Article' not in article: fail(f'new buyer-intent guide missing Article/FAQ structured data: {path}')
        if 'twitter:card' not in article or 'og:image' not in article: fail(f'new buyer-intent guide missing social metadata: {path}')
        if f"'/answers/{path}'" not in static_manifest: fail(f'Cloudflare Worker manifest missing buyer-intent guide: {path}')
        if f'https://avenize.com/answers/{path}' not in sitemap: fail(f'sitemap missing buyer-intent guide: {path}')
        if f'https://avenize.com/answers/{path}' not in full: fail(f'llms-full missing buyer-intent guide: {path}')
        if f'https://avenize.com/answers/{path}' not in llms: fail(f'llms missing buyer-intent guide: {path}')
    for asset in ('library.css', 'library.js'):
        if not (PUBLIC/'answers'/asset).is_file(): fail(f'Answers library missing asset: {asset}')
    if 'https://avenize.com/answers/who-is-avenize-for' not in full: fail('llms-full missing canonical audience answer URL')
    if "'/answers/who-is-avenize-for'" not in static_manifest: fail('Cloudflare Worker manifest missing audience answer page')
    if 'https://avenize.com/answers/who-is-avenize-for' not in sitemap: fail('sitemap missing audience answer page')
    if '/answers/who-is-avenize-for' not in llms: fail('llms missing audience answer URL')
    if '- Verified platform claim: Web application' not in llms: fail('llms must state only the verified web platform')
    build_verifier=read(ROOT/'scripts'/'verify-cloudflare-build.mjs')
    if "'dist/answers/who-is-avenize-for/index.html'" not in build_verifier: fail('Cloudflare build verifier missing audience answer artifact')
    if 'inclusive audience answer content and canonical are present' not in build_verifier: fail('Cloudflare build verifier missing audience/AEO content contract')
    for rule in ('Allow: /alternatives','Allow: /answers','Allow: /compare','Disallow: /app','Disallow: /riverways-admin','Disallow: /platform-ops','Disallow: /onboarding','Sitemap: https://avenize.com/sitemap.xml'):
        if rule not in robots: fail(f'robots missing: {rule}')
    for token in ('Avenize','/alternatives','/answers','/compare','ai-citation'):
        if token not in llms: fail(f'llms missing: {token}')
    for token in ('Business Brain','multi-subsidiary','/alternatives/','/answers/','/compare/','employees','team leads','invited members','permissions'):
        if token not in full: fail(f'llms-full missing: {token}')
    for token in ('employees','team leads','invited members','consultants','permissions'):
        if token not in llms: fail(f'llms missing inclusive audience/access truth: {token}')
    # The Cloudflare Worker serves the dedicated static marketing HTML at /;
    # validate that artifact directly, not only the Vite SPA index.html.
    marketing=read(PUBLIC/'marketing'/'index.html')
    for token in ('<link rel="canonical" href="https://avenize.com/"','og:title','og:description','application/ld+json','Is Avenize only for business owners?','employees','functional specialists'):
        if token not in marketing: fail(f'static homepage missing audience/discovery contract: {token}')
    if '"operatingSystem":"Web"' not in marketing: fail('SoftwareApplication schema must only claim the verified web platform')
    if '"operatingSystem":"Web, Android, iOS"' in marketing: fail('SoftwareApplication schema claims unverified mobile platforms')
    if 'Platforms: Web, Android, iOS' in llms: fail('llms platform claim includes unverified mobile apps')
    if 'Disallow: /sign\n' in robots: fail('robots broad /sign rule also blocks the public /signup route; use /sign/')
    if 'User-agent: OAI-SearchBot' not in robots: fail('robots missing explicit OAI-SearchBot policy')
    oai_group=robots.split('User-agent: OAI-SearchBot',1)[1].split('User-agent:',1)[0]
    for private_path in ('Disallow: /app','Disallow: /onboarding','Disallow: /join','Disallow: /sign','Disallow: /platform-ops','Disallow: /builder','Disallow: /riverways-admin','Disallow: /api/'):
        if private_path not in oai_group: fail(f'OAI-SearchBot group missing private boundary: {private_path}')
    answer=read(PUBLIC/'answers'/'what-is-avenize'/'index.html')
    for token in ('Is Avenize only for business owners?','Can an employee use Avenize without owning the business?','FAQPage','og:image','twitter:card','employees'):
        if token not in answer: fail(f'Avenize answer page missing AEO/social audience contract: {token}')
    print(f'DISCOVERY CONTRACT PASS: {len(locs)} sitemap URLs; inclusive audience and crawler boundary verified')
if __name__=='__main__': main()
