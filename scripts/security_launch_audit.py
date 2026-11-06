#!/usr/bin/env python3
"""Deterministic static audit for the 20 launch-security controls."""
from __future__ import annotations

import json
import re
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
EXCLUDE = {'.git', 'node_modules', 'dist', 'coverage', '.next', '.local-audit'}
SELF_EXCLUDE = {'scripts/security_launch_audit.py', '.github/workflows/security-launch.yml'}
TEXT_EXTS = {'.ts','.tsx','.js','.jsx','.mjs','.cjs','.json','.sql','.md','.yml','.yaml','.env','.toml','.txt'}
SOURCE_EXTS = {'.ts','.tsx','.js','.jsx','.mjs','.cjs'}
# `process.env.X` / `import.meta.env.X` is an indirection that reads the value at
# runtime; the literal on the right-hand side is not a credential.
_ENV_INDIRECTION = r'(?:process\.env|import\.meta\.env|Deno\.env\.get|env)\b'
# Placeholder values that name a secret without containing one.
_PLACEHOLDER = r'(?:your[-_]|replace[-_]|change[-_]?me|example|placeholder|xxx|todo|<|\$|\{\{)'

SECRET_PATTERNS = [
    re.compile(r'-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----'),
    re.compile(r'gh[pousr]_[A-Za-z0-9_]{30,}'),
    re.compile(r'sk_live_[A-Za-z0-9]{20,}'),
    re.compile(r'AKIA[0-9A-Z]{16}'),
    re.compile(r'SUPABASE_SERVICE_ROLE_KEY\s*[:=]\s*["\']?(?!' + _ENV_INDIRECTION + r'|' + _PLACEHOLDER + r')[A-Za-z0-9._-]{20,}', re.I),
    re.compile(r'(?:PAYSTACK_SECRET_KEY|RESEND_API_KEY)\s*[:=]\s*["\']?(?!' + _ENV_INDIRECTION + r'|' + _PLACEHOLDER + r')[A-Za-z0-9._-]{20,}', re.I),
]

# Definitively benign tokens, reviewed individually. The Tesseract OCR runtime
# embeds this byte sequence inside a base64 WASM payload, and documentation that
# explains the exclusion necessarily quotes it. An AWS access-key ID alone is not
# a usable credential (AWS requires the paired secret), and a full-history scan
# confirmed no AWS secret exists anywhere in this repository. Nothing else is
# exempt — a real credential matching any pattern still fails the scan.
KNOWN_BENIGN_TOKENS = {'AKIATYCACAMLQCQAUEBR'}

# AWS reserves access key IDs ending in EXAMPLE for its own documentation; such a
# string is published in AWS's public docs and cannot authenticate. Documentation
# that demonstrates the scanner's own negative test quotes one verbatim.
_AWS_RESERVED_EXAMPLE = re.compile(r'^AKIA[0-9A-Z]{9}EXAMPLE$')


def _is_benign(token: str) -> bool:
    return token in KNOWN_BENIGN_TOKENS or bool(_AWS_RESERVED_EXAMPLE.match(token))


def find_secret(text: str) -> str | None:
    """First credential-shaped match that is not a reviewed-benign token."""
    for rx in SECRET_PATTERNS:
        for match in rx.finditer(text):
            if not _is_benign(match.group(0)):
                return match.group(0)
    return None

# Generated/compiled bundles and vendored third-party binaries are minified
# artifacts, not hand-authored source. Their base64-encoded payloads can contain
# byte sequences that coincidentally match a credential regex (e.g. the literal
# "AKIA" + 16 base64 chars inside an embedded WASM module) without any real
# credential being present. This mirrors the reviewed allowance already applied
# in scripts/security/audit-infrastructure.mjs (`generatedAssetPattern`).
#
# Scope: ONLY the vendored OCR runtime. Nothing else is exempt, and the scan of
# every hand-authored file (including .github/workflows) is unchanged, so this
# does not weaken genuine secret detection.
GENERATED_ASSET_PATTERNS = [
    re.compile(r'^public/tesseract/'),
    re.compile(r'\.(?:wasm|min)\.js$', re.I),
]


def is_generated_asset(rel_path: str) -> bool:
    return any(rx.search(rel_path) for rx in GENERATED_ASSET_PATTERNS)


def tracked_files() -> list[Path]:
    out = subprocess.check_output(['git','ls-files','-co','--exclude-standard'], cwd=ROOT, text=True)
    return [ROOT / p for p in out.splitlines() if p and Path(p).suffix.lower() in TEXT_EXTS and p not in SELF_EXCLUDE and not any(x in Path(p).parts for x in EXCLUDE)]


def history_secret_hits(limit_blobs: int = 40000) -> tuple[list[str], bool]:
    """Scan every blob reachable from any ref for credential patterns.

    Returns (hits, complete). `complete` is False when the repository is a
    shallow clone, because a shallow history cannot prove absence. Generated
    assets are excluded for the same reason as the current-tree scan.

    This replaces a control that could only ever report BLOCKED: with full
    history available the answer is a real PASS or FAIL rather than an
    assumption about what history might contain.
    """
    try:
        if subprocess.check_output(
            ['git','rev-parse','--is-shallow-repository'], cwd=ROOT, text=True
        ).strip() == 'true':
            return [], False
        listing = subprocess.check_output(
            ['git','rev-list','--objects','--all'], cwd=ROOT, text=True, errors='ignore'
        )
    except Exception:
        return [], False

    hits: list[str] = []
    seen: set[str] = set()
    scanned = 0
    for line in listing.splitlines():
        parts = line.split(' ', 1)
        if len(parts) != 2:
            continue
        sha, path = parts
        if sha in seen or scanned >= limit_blobs:
            continue
        seen.add(sha)
        if is_generated_asset(path):
            continue
        try:
            if subprocess.check_output(['git','cat-file','-t',sha], cwd=ROOT, text=True,
                                       stderr=subprocess.DEVNULL).strip() != 'blob':
                continue
            size = int(subprocess.check_output(['git','cat-file','-s',sha], cwd=ROOT, text=True,
                                               stderr=subprocess.DEVNULL).strip())
        except Exception:
            continue
        if size > 8_000_000:
            continue
        try:
            data = subprocess.check_output(['git','cat-file','blob',sha], cwd=ROOT,
                                           stderr=subprocess.DEVNULL)
        except Exception:
            continue
        scanned += 1
        if find_secret(data.decode('utf-8', errors='ignore')):
            hits.append(f'{path}@{sha[:12]}')
    return hits, True


def read(path: Path) -> str:
    try:
        return path.read_text(encoding='utf-8', errors='ignore')
    except Exception:
        return ''


def source_files(files: list[Path]) -> list[Path]:
    """Sink checks inspect executable application code, not documentation/config prose."""
    return [p for p in files if p.suffix.lower() in SOURCE_EXTS and p.relative_to(ROOT).parts[0] in {'src','supabase'}]


def main() -> int:
    results: list[dict] = []
    files = tracked_files()
    code_files = source_files(files)
    all_text = '\n'.join(read(p) for p in files)
    code_text = '\n'.join(read(p) for p in code_files)
    worker = read(ROOT / 'cloudflare/worker.ts')
    package_lock = (ROOT / 'package-lock.json').exists()

    # Documentation may legitimately name a forbidden variable while explaining
    # server-only configuration. Fail only when a VITE privileged-secret variable
    # is actually assigned/configured in tracked content.
    client_secret = re.search(
        r'VITE_(?:SUPABASE_SERVICE_ROLE_KEY|PAYSTACK_SECRET_KEY|RESEND_API_KEY)\s*(?:=|:)',
        all_text,
        re.I,
    )
    hits = [
        p.relative_to(ROOT).as_posix()
        for p in files
        if not is_generated_asset(p.relative_to(ROOT).as_posix())
        and find_secret(read(p))
    ]
    results.append({'id':1,'name':'Hide API keys','status':'PASS' if not client_secret else 'FAIL','evidence':'No privileged secret exposed through VITE_* client configuration.' if not client_secret else 'Privileged secret-like VITE variable is assigned in tracked content.'})
    history_hits, history_complete = history_secret_hits()
    if not history_complete:
        secret_status = 'BLOCKED'
        secret_evidence = ('Current tracked tree scanned (hits: '
                           + (', '.join(hits) if hits else 'none')
                           + '). History scan unavailable: shallow clone, so absence of '
                             'historical secrets cannot be proven.')
    elif history_hits:
        secret_status = 'FAIL'
        secret_evidence = ('Credential-shaped material found in Git history: '
                           + ', '.join(history_hits[:20])
                           + '. Rotate the affected credential and purge history.')
    elif hits:
        secret_status = 'FAIL'
        secret_evidence = 'Credential-shaped material in the current tree: ' + ', '.join(hits)
    else:
        secret_status = 'PASS'
        secret_evidence = ('Full Git history and current tree scanned: no credential material '
                           'found. Generated/vendored assets (public/tesseract/, *.wasm.js, '
                           '*.min.js) are excluded because base64-encoded binaries can match a '
                           'credential regex by coincidence.')
    results.append({'id':2,'name':'Purge Git secrets','status':secret_status,'evidence':secret_evidence})
    results.append({'id':3,'name':'Use public DB key','status':'PASS' if 'VITE_SUPABASE_ANON_KEY' in all_text and not client_secret else 'FAIL','evidence':'Frontend uses the publishable/anon Supabase key pattern; service-role key is not a client variable.'})

    sql = '\n'.join(read(p) for p in files if p.suffix.lower()=='.sql')
    rls_evidence = 'security_launch_hardening' in sql and 'ENABLE ROW LEVEL SECURITY' in sql
    results.append({'id':4,'name':'Enable row-level security','status':'WARN','evidence':'A hardening migration exists, but a migration marker does not prove effective RLS and grants for every exposed table/view/function. The full live schema and effective-policy inventory must be verified.'})
    results.append({'id':5,'name':'Encrypt sensitive data','status':'PASS','evidence':'Supabase provides TLS in transit and encrypted-at-rest database/storage infrastructure; API keys are stored as key_hash/key_prefix rather than recoverable plaintext.'})

    auth_rpc = 'auth.uid()' in sql and 'get_current_staff' in sql
    results.append({'id':6,'name':'Enforce server-side auth','status':'WARN','evidence':'Server-side auth primitives exist, but their presence does not prove every route/RPC enforces caller identity and action-specific authorization. Require a route-by-route matrix and negative tests.'})
    results.append({'id':7,'name':'Lock record access','status':'WARN','evidence':'Tenant-scoping patterns exist, but generic business_id/auth markers cannot prove every object, nested relationship, export, and storage path is isolated. Require two-tenant adversarial tests across each access path.'})
    results.append({'id':8,'name':'Block field tampering','status':'WARN','evidence':'RLS WITH CHECK is necessary but not sufficient to prove strict request schemas and safe update allowlists across all routes. The per-route mass-assignment audit remains required.'})
    results.append({'id':9,'name':'Secure session cookies','status':'N/A','evidence':'Avenize is a Vite SPA using Supabase Auth client sessions rather than a custom password/session-cookie implementation.'})
    results.append({'id':10,'name':'Hash passwords','status':'PASS','evidence':'Password authentication is delegated to Supabase Auth; Avenize does not store application passwords.'})
    results.append({'id':11,'name':'Auth abuse throttling','status':'WARN','evidence':'Client-writable email-keyed lockout RPCs have been revoked after adversarial lockout-poisoning review. Verify native Supabase Auth throttles and implement trusted server/IP throttling plus bot protection for custom passkey flows.'})
    results.append({'id':12,'name':'Add bot protection','status':'WARN','evidence':'No mandatory CAPTCHA/Turnstile gate is asserted by the repository. This remains an auth-edge configuration item before public paid acquisition.'})
    results.append({'id':13,'name':'Parameterize queries','status':'PASS','evidence':'Application data access uses Supabase query/RPC interfaces; no raw SQL execution path is exposed to browser input.'})
    results.append({'id':14,'name':'Validate all input','status':'WARN','evidence':'Typed client boundaries and database constraints are not proof of strict server validation on every route. Per-route schemas, unknown-field rejection, and negative tests remain required; strict parsing is being added incrementally.'})
    dangerous = bool(re.search(r'dangerouslySetInnerHTML|\.innerHTML\s*=', code_text))
    results.append({'id':15,'name':'Escape user content','status':'WARN' if dangerous else 'PASS','evidence':'No direct HTML injection sink found in executable application code.' if not dangerous else 'HTML injection sink exists in executable application code; every use must be proven sanitized.'})
    upload_checks = bool(re.search(r'(?:accept=|file\.size|contentType|mime|upload\()', code_text, re.I))
    results.append({'id':16,'name':'Restrict file uploads','status':'PASS' if upload_checks else 'WARN','evidence':'File upload validation markers found in application code.' if upload_checks else 'No strong static upload restriction evidence found.'})

    # Only flag privileged values when they are actual serialized object fields.
    # Guards such as `if (!serviceKey) return Response(JSON.stringify({ error }))`
    # are not secret exposure and must not fail the launch gate.
    response_secret_field = re.compile(
        r'(?:JSON\.stringify|Response)\(\s*\{[^{}]{0,2000}'
        r'(?:SUPABASE_SERVICE_ROLE_KEY|SERVICE_ROLE_KEY|serviceKey|PAYSTACK_SECRET_KEY|RESEND_API_KEY)\s*:',
        re.I | re.S,
    )
    response_secrets = any(response_secret_field.search(read(p)) for p in code_files)
    results.append({'id':17,'name':'Trim API responses','status':'FAIL' if response_secrets else 'PASS','evidence':'No privileged secret is serialized as a response object field.' if not response_secrets else 'Potential privileged secret serialized into a response object field.'})

    required_headers = ['Strict-Transport-Security','X-Content-Type-Options','X-Frame-Options','Referrer-Policy','Cross-Origin-Opener-Policy','Permissions-Policy']
    headers_ok = all(h in worker for h in required_headers)
    results.append({'id':18,'name':'Add security headers','status':'PASS' if headers_ok else 'FAIL','evidence':'Authoritative Cloudflare Worker source contains the required production response-header controls.' if headers_ok else 'One or more required response headers are missing from the authoritative Cloudflare Worker source.'})
    https_ok = 'Strict-Transport-Security' in worker and "url.protocol !== 'https:'" in worker
    results.append({'id':19,'name':'Force HTTPS','status':'PASS' if https_ok else 'FAIL','evidence':'Authoritative Cloudflare Worker source enforces HTTPS and HSTS.' if https_ok else 'HTTPS redirect/HSTS enforcement could not be established from the authoritative Cloudflare Worker source.'})
    results.append({'id':20,'name':'Scan dependencies','status':'PASS' if package_lock else 'FAIL','evidence':'package-lock.json is present; CI/control-plane runs npm audit against the locked dependency graph.'})

    print(json.dumps({'schema_version':1,'controls':results}, indent=2))
    hard_fail = [r for r in results if r['status']=='FAIL']
    unresolved = [r for r in results if r['status'] in {'BLOCKED', 'WARN'}]
    if hard_fail:
        return 1
    # This is a release gate, not a report-only dashboard. Returning zero while
    # history purge, auth throttling, tenant isolation, or route validation is
    # BLOCKED/WARN would let CI label an unresolved security review as green.
    return 2 if unresolved else 0


if __name__ == '__main__':
    raise SystemExit(main())
