#!/usr/bin/env python3
"""Verify Avenize public SEO/AEO/GEO discovery contract."""
from pathlib import Path
from urllib.parse import urlparse
import re, sys, json
from html import unescape
ROOT=Path(__file__).resolve().parents[1]; PUBLIC=ROOT/'public'; ORIGIN='https://avenize.com'
PREFIXES=('/pricing','/alternatives','/answers','/compare','/features','/resources')
def fail(msg): print(f'DISCOVERY CONTRACT FAIL: {msg}', file=sys.stderr); raise SystemExit(1)
def read(path):
    if not path.is_file(): fail(f'missing required file: {path.relative_to(ROOT)}')
    return path.read_text(encoding='utf-8')
def expected(pathname): return ROOT/'index.html' if pathname=='/' else PUBLIC/pathname.strip('/')/'index.html'
def verify_page(url):
    p=urlparse(url); path=p.path.rstrip('/') or '/'
    if not path.startswith(PREFIXES): return
    c=read(expected(path))
    main=re.search(r'<main\b[\s\S]*?</main>',c,re.I)
    if not main: fail(f'{path} missing a main content region')
    h1_count=len(re.findall(r'<h1\b',main.group(0),re.I))
    h2_count=len(re.findall(r'<h2\b',main.group(0),re.I))
    if h1_count != 1: fail(f'{path} must have exactly one H1; found {h1_count}')
    section_score=h1_count+h2_count
    if section_score < 6: fail(f'{path} has only {section_score} heading-led content sections; minimum is 6')
    canonical=re.search(r'<link rel="canonical" href="([^"]+)"',c)
    if not canonical or canonical.group(1).rstrip('/') != url.rstrip('/'): fail(f'canonical mismatch: {path}')
    if not re.search(r'<meta[^>]+name="robots"[^>]+content="index,\s*follow',c): fail(f'not indexable: {path}')
    for token in ('application/ld+json','og:title','og:description','og:url'):
        if token not in c: fail(f'{path} missing {token}')
def main():
    sitemap=read(PUBLIC/'sitemap.xml'); robots=read(PUBLIC/'robots.txt'); llms=read(PUBLIC/'llms.txt'); full=read(PUBLIC/'llms-full.txt'); worker=read(ROOT/'cloudflare/worker.ts'); wrangler=read(ROOT/'wrangler.jsonc'); route_meta=read(ROOT/'src/components/RouteMeta.tsx'); vercel=json.loads(read(ROOT/'vercel.json')); app_shell=read(ROOT/'index.html')
    if ORIGIN not in sitemap or ORIGIN not in robots: fail('canonical origin mismatch')
    if 'name="robots" content="noindex, nofollow"' not in app_shell:
        fail('app SPA shell must be noindex before client-side RouteMeta runs')
    if 'name="googlebot" content="noindex, nofollow"' not in app_shell:
        fail('app SPA shell must set Googlebot noindex before client-side RouteMeta runs')
    if 'rel="canonical" href="https://app.avenize.com/"' not in app_shell:
        fail('app SPA shell canonical must use the app.avenize.com host')
    if 'application/ld+json' in app_shell:
        fail('app SPA shell must not carry marketing structured data')
    if "hostname.endsWith('.vercel.app')" not in route_meta:
        fail('RouteMeta must keep Vercel Preview SPA hosts noindex')
    # Vercel Preview and eventual production routing must preserve the
    # separate marketing host, app host and static SEO documents.
    if vercel.get('git', {}).get('deploymentEnabled', {}).get('main') is not False:
        fail('Vercel main production deployment must remain disabled for this Preview-only branch')
    rewrites=vercel.get('rewrites', []); redirects=vercel.get('redirects', [])
    def has_host_rule(rules, source, host, destination):
        return any(r.get('source')==source and r.get('destination')==destination and any(h.get('type')=='host' and h.get('value')==host for h in r.get('has', [])) for r in rules)
    if not has_host_rule(rewrites, '/', 'avenize.com', '/marketing/index.html'):
        fail('Vercel must serve the static marketing homepage on avenize.com')
    if not has_host_rule(rewrites, '/(.*)', 'app.avenize.com', '/index.html'):
        fail('Vercel must route app.avenize.com through the SPA shell')
    if not any(r.get('source')=='/(app|login|signup|forgot-password|update-password|onboarding|auth/callback)(.*)' and r.get('destination')=='https://app.avenize.com/$1$2' for r in redirects):
        fail('Vercel marketing-host authentication routes must redirect to app.avenize.com')
    if not any(r.get('source')=='/' and r.get('destination')=='/app' and any(h.get('type')=='host' and h.get('value')=='app.avenize.com' for h in r.get('has', [])) for r in redirects):
        fail('Vercel app.avenize.com root must redirect to /app')
    if not any(r.get('source')=='/security' and r.get('destination')=='/answers/avenize-security' and any(h.get('type')=='host' and h.get('value')=='avenize.com' for h in r.get('has', [])) for r in redirects):
        fail('Vercel /security must redirect to the public Security overview')
    if any('resources' in r.get('source','') and r.get('destination') == '/index.html' and any(h.get('type') == 'host' and h.get('value') == 'avenize.com' for h in r.get('has', [])) for r in rewrites):
        fail('Vercel marketing host must serve the static resources hub and articles, not the SPA shell')
    # Vercel Preview is an independent serving plane from the current
    # Cloudflare production Worker. Each plane must enforce its own security
    # and cache policy; the Preview policy must not be omitted just because
    # the Worker remains the production rollback origin.
    header_rules=vercel.get('headers', [])
    global_rule=next((r for r in header_rules if r.get('source')=='/(.*)' and not r.get('has')), None)
    global_headers={h.get('key','').lower():h.get('value','') for h in (global_rule or {}).get('headers', [])}
    for key in ('strict-transport-security','x-content-type-options','x-frame-options','referrer-policy','cross-origin-opener-policy','cross-origin-resource-policy','permissions-policy','content-security-policy'):
        if not global_headers.get(key): fail(f'Vercel global response policy missing {key}')
    csp=global_headers.get('content-security-policy','')
    for origin in ('https://connect.facebook.net','https://www.googletagmanager.com'):
        if origin not in csp: fail(f'Vercel CSP missing required trusted origin: {origin}')
    if re.search(r'script-src[^;]*unsafe-inline', csp): fail('Vercel CSP script-src must not permit unsafe-inline')
    app_header_rule=next((r for r in header_rules if any(h.get('type')=='host' and h.get('value')=='app.avenize.com' for h in r.get('has', []))), None)
    app_headers={h.get('key','').lower():h.get('value','') for h in (app_header_rule or {}).get('headers', [])}
    if 'noindex' not in app_headers.get('x-robots-tag','').lower(): fail('Vercel app host must remain noindex')
    if 'no-store' not in app_headers.get('cache-control','').lower(): fail('Vercel app host must remain private and non-cacheable')
    preview_header_rule=next((r for r in header_rules if any(h.get('type')=='host' and 'vercel' in str(h.get('value','')) for h in r.get('has', [])) and any(h.get('key','').lower()=='x-robots-tag' and 'noindex' in h.get('value','').lower() for h in r.get('headers', []))), None)
    if not preview_header_rule: fail('Vercel Preview hosts must remain noindex')
    asset_header_rule=next((r for r in header_rules if r.get('source')=='/assets/(.*)'), None)
    asset_headers={h.get('key','').lower():h.get('value','') for h in (asset_header_rule or {}).get('headers', [])}
    if 'immutable' not in asset_headers.get('cache-control','').lower(): fail('Vercel hashed assets must retain immutable caching')
    if 'noindex, nofollow' not in route_meta:
        fail('RouteMeta must mark authenticated app and non-public routes noindex')
    for static_prefix in PREFIXES:
        if any(r.get('source','').startswith(static_prefix) and r.get('destination')=='/index.html' for r in rewrites):
            fail(f'Vercel must preserve static SEO files under {static_prefix}')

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
    if any(u.rstrip('/').endswith('/signup') for u in locs): fail('redirecting signup URL must not be listed in the marketing sitemap')
    if any(u.rstrip('/').endswith('/knowledge') for u in locs): fail('unverified Help Center content must remain out of the indexable sitemap')
    if any(u.rstrip('/').endswith('/book') for u in locs): fail('generic booking route without a business slug must not be listed in the sitemap')
    if any(u.rstrip('/').endswith('/security') for u in locs): fail('redirecting /security alias must not be listed; include its canonical /answers/avenize-security destination')
    if f'{ORIGIN}/answers/avenize-security' not in locs: fail('sitemap missing the canonical public Security overview')
    app_routes=read(ROOT/'src'/'App.tsx')
    if '<Route path="/book" element={<Navigate to="/contact" replace />} />' not in app_routes:
        fail('generic /book must not select an arbitrary first business; it must route to contact')
    if '<Route path="/book/:slug" element={guarded(<PublicAppointments />)} />' not in app_routes:
        fail('business-specific public booking route /book/:slug must remain available')
    booking_page=read(ROOT/'src'/'pages'/'PublicAppointments.tsx')
    if '.rpc(\'book_appointment_by_slug\'' not in booking_page or 'p_business_slug: business.slug' not in booking_page:
        fail('public booking writes must use the business-slug-scoped booking RPC')
    if 'get_public_booking_page_by_slug' not in booking_page or 'get_public_booking_slots_by_slug' not in booking_page:
        fail('public booking reads must use the field-minimized business-slug and availability RPCs')
    if ".from('businesses')" in booking_page or ".from('services')" in booking_page or ".from('appointments')" in booking_page:
        fail('public booking page must not read tenant tables directly as an anonymous caller')
    if "{business?.name || 'Book an Appointment'}" not in booking_page:
        fail('public booking page must render the resolved businesses.name field')
    if ".from('staff')" in booking_page:
        fail('public booking page must not read an unscoped staff directory; expose a business-scoped public projection only if needed')
    if "'/book/'" not in route_meta.split('const PUBLIC_PREFIXES',1)[1].split(']',1)[0]:
        fail('business-specific booking pages must retain their route-aware public metadata')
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
    for hub in ('alternatives','answers','compare','resources'): read(PUBLIC/hub/'index.html')
    audience_page=read(PUBLIC/'answers'/'who-is-avenize-for'/'index.html')
    for token in ('Who is Avenize for?','Is Avenize only for business owners?','employees','invited team member','FAQPage','og:image','twitter:card'):
        if token not in audience_page: fail(f'audience answer page missing required content/metadata: {token}')
    answers_hub=read(PUBLIC/'answers'/'index.html')
    if 'href="/answers/who-is-avenize-for"' not in answers_hub: fail('Answers hub does not link to the audience answer page')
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
    marketing_main=re.search(r'<main\b[\s\S]*?</main>',marketing,re.I)
    if not marketing_main: fail('static marketing homepage missing main content region')
    marketing_h1=len(re.findall(r'<h1\b',marketing_main.group(0),re.I))
    marketing_h2=len(re.findall(r'<h2\b',marketing_main.group(0),re.I))
    if marketing_h1 != 1: fail(f'static marketing homepage must have exactly one H1; found {marketing_h1}')
    if marketing_h1+marketing_h2 < 6: fail('static marketing homepage must contain at least six heading-led content sections')
    for token in ('<link rel="canonical" href="https://avenize.com/"','og:title','og:description','application/ld+json','Is Avenize only for business owners?','employees','functional specialists'):
        if token not in marketing: fail(f'static homepage missing audience/discovery contract: {token}')
    for token in ('<title>avenize — Your business, in clear view.</title>','name="theme-color" content="#12372A"','twitter:title'):
        if token not in marketing: fail(f'static homepage missing approved brand metadata: {token}')
    if '<title>avenize — The Business Operating System</title>' in marketing:
        fail('static homepage title must use the approved public tagline')
    if 'href="/answers/avenize-security"' not in marketing or 'href="/security"' in marketing:
        fail('static homepage Security link must target the public Security overview, not gated app settings')
    if 'href="/avenize-fonts.css"' not in marketing:
        fail('static marketing homepage must load the self-hosted v4 font stylesheet')
    shell_normalizer=read(ROOT/'scripts'/'normalize-marketing-shells.mjs')
    if 'href="/avenize-fonts.css"' not in shell_normalizer:
        fail('static SEO pages must load the self-hosted v4 font stylesheet')
    for unsupported in ('30-minute conversational flow','Job updates and photos are captured offline','fall back to SMS','Founding-rate customers keep their rate','multi-location operations and multi-subsidiary structures'):
        if unsupported in marketing: fail(f'static homepage contains an unverified product/pricing claim: {unsupported}')
    def clean_faq_text(value):
        return re.sub(r'\s+',' ',unescape(re.sub(r'<[^>]+>',' ',value))).strip()
    visible_faq=[
        (clean_faq_text(question),clean_faq_text(answer))
        for question,answer in re.findall(r'<details[^>]*>\s*<summary[^>]*>([\s\S]*?)</summary>\s*<p[^>]*>([\s\S]*?)</p>\s*</details>',marketing)
    ]
    faq_schema=None
    for raw_schema in re.findall(r'<script type="application/ld\+json">([\s\S]*?)</script>',marketing):
        try: schema=json.loads(raw_schema)
        except json.JSONDecodeError: continue
        if schema.get('@type')=='FAQPage': faq_schema=schema; break
    if faq_schema is None: fail('static homepage FAQPage JSON-LD missing')
    schema_faq=[
        (item.get('name','').strip(),item.get('acceptedAnswer',{}).get('text','').strip())
        for item in faq_schema.get('mainEntity',[])
    ]
    if not visible_faq or visible_faq != schema_faq:
        fail('static homepage FAQPage JSON-LD must match visible questions and answers in order')
    help_center=read(ROOT/'src/pages/HelpCenter.tsx')
    for unsupported in ('30-minute conversational flow','Job updates and photos are captured offline','Critical alerts can fall back to SMS','Founding-rate customers keep their rate'):
        if unsupported in help_center: fail(f'Help Center contains an unverified product/pricing claim: {unsupported}')
    for verified in ('Attendance and field-visit events can be queued','SMS delivery is not available in this deployment','Some founding subscriptions may include a price lock','only where it is explicitly part of your subscription terms'):
        if verified not in help_center: fail(f'Help Center missing current capability boundary: {verified}')
    if '"operatingSystem":"Web"' not in marketing: fail('SoftwareApplication schema must only claim the verified web platform')
    if '"operatingSystem":"Web, Android, iOS"' in marketing: fail('SoftwareApplication schema claims unverified mobile platforms')
    if 'Platforms: Web, Android, iOS' in llms: fail('llms platform claim includes unverified mobile apps')
    if 'Disallow: /sign\n' in robots: fail('robots broad /sign rule also blocks the public /signup route; use /sign/')
    if 'User-agent: OAI-SearchBot' not in robots: fail('robots missing explicit OAI-SearchBot policy')
    oai_group=robots.split('User-agent: OAI-SearchBot',1)[1].split('User-agent:',1)[0]
    for private_path in ('Disallow: /app','Disallow: /onboarding','Disallow: /join','Disallow: /sign','Disallow: /platform-ops','Disallow: /builder','Disallow: /riverways-admin','Disallow: /api/'):
        if private_path not in oai_group: fail(f'OAI-SearchBot group missing private boundary: {private_path}')
    terms=read(ROOT/'src/pages/Terms.tsx')
    privacy=read(ROOT/'src/pages/Privacy.tsx')
    cookies=read(ROOT/'src/pages/CookiePolicy.tsx')
    for component_path in ('src/pages/GrowthTools.tsx','src/pages/IndustryPage.tsx','src/pages/Privacy.tsx','src/pages/Terms.tsx','src/pages/Contact.tsx','src/pages/CookiePolicy.tsx'):
        component_source=read(ROOT/component_path)
        component_sections=len(re.findall(r'<section\b',component_source,re.I))
        component_h1=len(re.findall(r'<h1\b',component_source,re.I))
        if component_h1 != 1: fail(f'{component_path} must have exactly one H1; found {component_h1}')
        if component_sections < 6: fail(f'{component_path} has only {component_sections} section regions; minimum is 6')
    for legal_name,legal_text in (('Terms',terms),('Privacy',privacy),('Cookie Policy',cookies)):
        if "RIVER WAY'S ENTERPRISE" not in legal_text:
            fail(f'{legal_name} must identify the CAC-registered contracting/service operator')
    if 'Avenize must confirm its contracting entity' in terms:
        fail('Terms must not retain the obsolete contracting-entity placeholder')
    for required in ('governing law and dispute venue have not yet been confirmed','official legal contact channel has not yet been verified','Paid subscriptions must not be enabled'):
        if required.lower() not in terms.lower():
            fail(f'Terms must preserve the unresolved legal publication gate: {required}')
    if 'price-lock commitment expressly included in a subscription contract' not in terms:
        fail('Terms must preserve the conditional price-lock invariant')
    security_answer=read(PUBLIC/'answers'/'avenize-security'/'index.html')
    if 'not a security certification or independent assessment' not in security_answer:
        fail('public Security overview must clearly distinguish guidance from certification')
    if 'control-test evidence and assessment status' not in security_answer:
        fail('public Security overview must direct buyers to current evidence and assessment status')
    answer=read(PUBLIC/'answers'/'what-is-avenize'/'index.html')
    audience_answer=read(PUBLIC/'answers'/'who-is-avenize-for'/'index.html')
    for token in ('Is Avenize only for business owners?','Can different people have different responsibilities?','FAQPage','og:image','twitter:card','employees'):
        if token not in answer: fail(f'Avenize answer page missing AEO/social audience contract: {token}')
    def clean_faq(value):
        return re.sub(r'\s+',' ',unescape(re.sub(r'<[^>]+>',' ',value))).strip()
    def visible_faq_pairs(page_html):
        return [(clean_faq(q),clean_faq(a)) for q,a in re.findall(r'<h2[^>]*>([^<]*\?)</h2>\s*<p[^>]*>([\s\S]*?)</p>',page_html)]
    def schema_faq_pairs(page_html):
        for raw in re.findall(r'<script[^>]*>([\s\S]*?)</script>',page_html):
            try: data=json.loads(raw)
            except json.JSONDecodeError: continue
            graph=data.get('@graph',[]) if isinstance(data,dict) else []
            candidates=list(graph) if isinstance(graph,list) else []
            if isinstance(data,dict) and data.get('@type')=='FAQPage': candidates.append(data)
            faq=next((node for node in candidates if isinstance(node,dict) and node.get('@type')=='FAQPage'),None)
            if faq:
                return [(item.get('name','').strip(),item.get('acceptedAnswer',{}).get('text','').strip()) for item in faq.get('mainEntity',[])]
        return []
    for page_name,page_html in (('What Is Avenize',answer),('Who Is Avenize For',audience_answer)):
        visible=visible_faq_pairs(page_html); structured=schema_faq_pairs(page_html)
        if not visible or visible != structured:
            fail(f'{page_name} FAQPage structured data must match its visible question/answer content')
    for protected_path in ('scripts/apply_migrations_live.sh','LIVE_DB_APPLY_RUNBOOK.md','docs/operations/CLIENT_PAYMENT_GATE.md','scripts/test_convergence_guards.sh'):
        protected_text=read(ROOT/protected_path)
        if re.search(r'(?:postgres(?:ql)?|mysql|redis)://[^/:\s@]+:[^@\s]+@',protected_text,re.I):
            fail(f'{protected_path} must not contain inline database credentials; use a protected environment variable')
    print(f'DISCOVERY CONTRACT PASS: {len(locs)} sitemap URLs; six-section content floor, inclusive audience and crawler boundary verified')
if __name__=='__main__': main()
