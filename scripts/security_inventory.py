#!/usr/bin/env python3
"""Avenize security inventory — generated from migrations.

Outputs:
  supabase/security/SECURITY_DEFINER_INVENTORY.md — every function, its
    privilege model, caller guard, grants, flags.
  supabase/security/RPC_ATTACK_MATRIX.md — the prioritized adversarial list.

Definitions:
  - SECURITY DEFINER is detected in the function OPTION TAIL (after the body):
      AS $$ ... $$ LANGUAGE plpgsql SECURITY DEFINER SET search_path ...
  - GUARDED: the body references the caller's identity/tenant membership
    (get_current_staff / auth.uid() / is_platform_admin / raw staff check /
    a *_id = auth.uid() comparison / token-based public access by design).
  - Public/token-gated helpers (signing, invites, rate limits, api verify,
    SSO options) are an intentional exception class, tagged PUBLIC_BY_DESIGN.
"""
import re
import glob

def strip_comments(sql):
    """Remove SQL comments without altering quoted strings or dollar-quoted bodies."""
    out = []
    i = 0
    n = len(sql)
    in_single = False
    in_double = False
    dollar_tag = None
    block_depth = 0
    line_comment = False

    while i < n:
        ch = sql[i]
        nxt = sql[i + 1] if i + 1 < n else ""

        if line_comment:
            if ch == "\n":
                out.append(ch)
                line_comment = False
            i += 1
            continue

        if block_depth:
            if ch == "/" and nxt == "*":
                block_depth += 1
                i += 2
            elif ch == "*" and nxt == "/":
                block_depth -= 1
                i += 2
            else:
                if ch == "\n":
                    out.append(ch)
                i += 1
            continue

        if dollar_tag:
            if sql.startswith(dollar_tag, i):
                out.append(dollar_tag)
                i += len(dollar_tag)
                dollar_tag = None
            else:
                out.append(ch)
                i += 1
            continue

        if in_single:
            out.append(ch)
            if ch == "'":
                if nxt == "'":
                    out.append(nxt)
                    i += 2
                    continue
                in_single = False
            i += 1
            continue

        if in_double:
            out.append(ch)
            if ch == '"':
                if nxt == '"':
                    out.append(nxt)
                    i += 2
                    continue
                in_double = False
            i += 1
            continue

        if ch == "-" and nxt == "-":
            line_comment = True
            i += 2
        elif ch == "/" and nxt == "*":
            block_depth = 1
            i += 2
        elif ch == "'":
            in_single = True
            out.append(ch)
            i += 1
        elif ch == '"':
            in_double = True
            out.append(ch)
            i += 1
        elif ch == "$":
            match = re.match(r"\$[A-Za-z_][A-Za-z0-9_]*\$|\$\$", sql[i:])
            if match:
                dollar_tag = match.group(0)
                out.append(dollar_tag)
                i += len(dollar_tag)
            else:
                out.append(ch)
                i += 1
        else:
            out.append(ch)
            i += 1

    return "".join(out)


OPTION_TAIL_LIMIT = 600

PUBLIC_BY_DESIGN = {
    # These RPCs are intentionally reachable without a signed-in user because
    # they back tokenized portal/signature/quote flows or
    # public pricing/discovery. Only actively used, least-data public contracts belong here.
    'accept_portal_invitation',
    'convert_currency', 'decline_signature',
    'get_enabled_sso_providers', 'get_exchange_rate',
    'get_pricing_tiers', 'get_public_country_options',
    'get_public_regional_pricing', 'get_quote_by_token', 'mark_signature_viewed',
    'respond_to_quote', 'verify_portal_session',
}

GUARD_PATTERNS = [
    r'get_current_staff', r'auth\.uid\(\)', r'is_platform_admin',
    r'FROM\s+(public\.)?staff', r'auth\.jwt\(\)',
    r'user_id\s*=\s*auth\.uid\(\)', r'token',  # token-gated public helpers
]

def split_functions(sql):
    funcs = []
    for m in re.finditer(
        r'CREATE\s+OR\s+REPLACE\s+FUNCTION\s+(?:public\.)?([a-zA-Z_][\w]*)\s*\(([^)]*)\)',
        sql, re.IGNORECASE,
    ):
        name, params = m.group(1), m.group(2)
        rest = sql[m.end():]
        as_m = re.search(r'\bAS\s+(\$[\w$]*\$)', rest, re.IGNORECASE)
        if not as_m:
            continue
        tag = as_m.group(1)
        body_start = sql.find(tag, m.end()) + len(tag)
        body_end = sql.find(tag, body_start)
        if body_end == -1:
            continue
        body = sql[body_start:body_end]
        tail = sql[body_end + len(tag): body_end + len(tag) + OPTION_TAIL_LIMIT].split(';')[0]
        funcs.append({'name': name, 'params': params, 'body': body, 'tail': tail,
                      'migration': '', '_start': m.start()})
    return funcs

def classify(f):
    secdef = bool(re.search(r'SECURITY\s+DEFINER', f['tail'], re.IGNORECASE))
    guarded = any(re.search(p, f['body'], re.IGNORECASE) for p in GUARD_PATTERNS)
    has_bizid = 'business_id' in f['params'].lower()
    sp_safe = bool(re.search(r'search_path', f['tail'], re.IGNORECASE))
    public_ok = f['name'] in PUBLIC_BY_DESIGN
    flags = []
    if secdef and not guarded and not public_ok:
        flags.append('NO_CALLER_GUARD')
    if secdef and has_bizid and not guarded and not public_ok:
        flags.append('BIZID_UNGUARDED')
    if secdef and not sp_safe:
        flags.append('NO_SEARCH_PATH')
    return {'secdef': secdef, 'guarded': guarded, 'has_bizid': has_bizid,
            'sp_safe': sp_safe, 'public_ok': public_ok, 'flags': flags}

def normalize_signature(params):
    """Normalize CREATE parameter declarations and DROP identity arguments."""
    normalized = []
    for part in params.split(','):
        value = part.strip().split('=')[0].strip()
        value = re.sub(r'\s+DEFAULT\s+.*$', '', value, flags=re.IGNORECASE).strip()
        tokens = value.split()
        if not tokens:
            continue
        # CREATE declarations start with a parameter name; DROP signatures do not.
        if len(tokens) > 1 and re.match(r'^[a-zA-Z_][\w$]*$', tokens[0]):
            value = ' '.join(tokens[1:])
        else:
            value = ' '.join(tokens)
        value = re.sub(r'\s+', ' ', value).lower().replace('public.', '')
        normalized.append(value)
    return ','.join(normalized)


def main():
    latest = {}
    filelist = sorted(glob.glob('supabase/migrations/*.sql'))
    drop_re = re.compile(
        r'\bDROP\s+FUNCTION\s+(?:IF\s+EXISTS\s+)?(?:public\.)?'
        r'([a-zA-Z_][\w]*)\s*\(([^)]*)\)', re.IGNORECASE)
    for path in filelist:
        raw_sql = open(path, encoding='utf-8', errors='replace').read()
        sql = strip_comments(raw_sql)
        operations = []
        for match in drop_re.finditer(sql):
            operations.append((match.start(), 'drop', match))
        for f in split_functions(sql):
            operations.append((f['_start'], 'create', f))
        for _, operation, item in sorted(operations, key=lambda entry: entry[0]):
            if operation == 'drop':
                drop_name = item.group(1)
                drop_signature = normalize_signature(item.group(2))
                for key, existing in list(latest.items()):
                    if key[0] == drop_name and normalize_signature(existing['params']) == drop_signature:
                        latest.pop(key, None)
            else:
                key = (item['name'], item['params'])
                item['migration'] = path.split('/')[-1]
                latest[key] = item  # later migrations redefine -> keep the last def

    funcs = list(latest.values())
    for f in funcs:
        f.pop('_start', None)
        f.update(classify(f))

    grants = {}
    revokes = {}
    for path in filelist:
        sql = open(path, encoding='utf-8', errors='replace').read()
        for gm in re.finditer(r'GRANT\s+EXECUTE\s+ON\s+FUNCTION\s+(?:public\.)?([a-zA-Z_][\w]*)\s*\([^)]*\)\s+TO\s+([^;]+);', sql, re.IGNORECASE):
            grants.setdefault(gm.group(1), set()).update(r.strip() for r in gm.group(2).split(','))
        for rm in re.finditer(r'REVOKE\s+EXECUTE\s+ON\s+FUNCTION\s+(?:public\.)?([a-zA-Z_][\w]*)\s*\([^)]*\)\s+FROM\s+([^;]+);', sql, re.IGNORECASE):
            revokes.setdefault(rm.group(1), set()).update(r.strip() for r in rm.group(2).split(','))

    secdef = [f for f in funcs if f['secdef']]
    flagged = [f for f in funcs if f['flags']]
    bizid_unguarded = [f for f in funcs if 'BIZID_UNGUARDED' in f['flags']]

    lines = ['# SECURITY DEFINER Inventory (generated — scripts/security_inventory.py)', '']
    lines.append(f'- Functions scanned (latest definition): **{len(funcs)}**')
    lines.append(f'- SECURITY DEFINER: **{len(secdef)}**')
    lines.append(f'- Public/token-gated by design: **{len(PUBLIC_BY_DESIGN & {f["name"] for f in funcs})}**')
    lines.append(f'- Flagged: **{len(flagged)}** (BIZID_UNGUARDED: **{len(bizid_unguarded)}**)')
    lines.append('')
    lines.append('| Function | Params | DEFINER | Guarded | biz_id | search_path | Grants | Flags |')
    lines.append('|---|---|---|---|---|---|---|---|')
    for f in sorted(funcs, key=lambda x: (x['name'], x['params'])):
        g = sorted(grants.get(f['name'], set()))
        lines.append(
            f"| `{f['name']}` | {f['params'].strip()[:60]} | "
            f"{'YES' if f['secdef'] else ''} | {'yes' if f['guarded'] else 'no'} | "
            f"{'yes' if f['has_bizid'] else ''} | {'yes' if f['sp_safe'] else 'NO'} | "
            f"{', '.join(g) or 'default'} | {', '.join(f['flags']) if f['flags'] else ''} |"
        )
    open('supabase/security/SECURITY_DEFINER_INVENTORY.md', 'w').write('\n'.join(lines) + '\n')

    m = ['# RPC Attack Matrix (generated — scripts/security_inventory.py)', '']
    m.append('Every sensitive RPC must be adversarially tested with: anonymous / wrong tenant / '
             'correct-tenant-wrong-role / removed member / sibling business / null params / '
             'duplicate calls / replay / extreme input. P0 = SECURITY DEFINER + business_id param + '
             'no caller guard (real cross-tenant leak class). P1 = SECURITY DEFINER + no guard.')
    m.append('')
    m.append('| RPC | biz_id param | caller guard | grants | class | priority |')
    m.append('|---|---|---|---|---|---|')
    for f in sorted(secdef, key=lambda x: (x['guarded'], x['name'])):
        g = sorted(grants.get(f['name'], set()))
        if f['public_ok']:
            cls, pri = 'PUBLIC_BY_DESIGN', 'documented'
        elif not f['guarded'] and f['has_bizid']:
            cls, pri = 'BIZID_UNGUARDED', 'P0'
        elif not f['guarded']:
            cls, pri = 'NO_CALLER_GUARD', 'P1'
        else:
            cls, pri = 'guarded', 'P2'
        m.append(f"| `{f['name']}` | {'yes' if f['has_bizid'] else ''} | "
                 f"{'yes' if f['guarded'] else '**NO**'} | {', '.join(g) or 'default'} | {cls} | {pri} |")
    open('supabase/security/RPC_ATTACK_MATRIX.md', 'w').write('\n'.join(m) + '\n')

    print(f'scanned={len(funcs)} secdef={len(secdef)} flagged={len(flagged)} bizid_unguarded={len(bizid_unguarded)}')
    for f in sorted(flagged, key=lambda x: x['name'])[:40]:
        if f['flags'] != ['NO_SEARCH_PATH']:
            print(f"  {','.join(f['flags'])}: {f['name']}")

if __name__ == '__main__':
    main()
, tokens[0]):
            value = ' '.join(tokens[1:])
        else:
            value = ' '.join(tokens)
        value = re.sub(r'\\s+', ' ', value).lower().replace('public.', '')
        normalized.append(value)
    return ','.join(normalized)


def main():
    latest = {}
    filelist = sorted(glob.glob('supabase/migrations/*.sql'))
    drop_re = re.compile(
        r'\\bDROP\\s+FUNCTION\\s+(?:IF\\s+EXISTS\\s+)?(?:public\\.)?'
        r'([a-zA-Z_][\\w]*)\\s*\\(([^)]*)\\)', re.IGNORECASE)
    for path in filelist:
        raw_sql = open(path, encoding='utf-8', errors='replace').read()
        sql = strip_comments(raw_sql)
        operations = []
        for match in drop_re.finditer(sql):
            operations.append((match.start(), 'drop', match))
        for f in split_functions(sql):
            operations.append((f['_start'], 'create', f))
        for _, operation, item in sorted(operations, key=lambda entry: entry[0]):
            if operation == 'drop':
                key = (item.group(1), normalize_signature(item.group(2)))
                latest.pop(key, None)
            else:
                key = (item['name'], normalize_signature(item['params']))
                item['migration'] = path.split('/')[-1]
                latest[key] = item  # later migrations redefine -> keep the last def

    funcs = list(latest.values())
    for f in funcs:
        f.update(classify(f))

    grants = {}
    revokes = {}
    for path in filelist:
        sql = open(path, encoding='utf-8', errors='replace').read()
        for gm in re.finditer(r'GRANT\s+EXECUTE\s+ON\s+FUNCTION\s+(?:public\.)?([a-zA-Z_][\w]*)\s*\([^)]*\)\s+TO\s+([^;]+);', sql, re.IGNORECASE):
            grants.setdefault(gm.group(1), set()).update(r.strip() for r in gm.group(2).split(','))
        for rm in re.finditer(r'REVOKE\s+EXECUTE\s+ON\s+FUNCTION\s+(?:public\.)?([a-zA-Z_][\w]*)\s*\([^)]*\)\s+FROM\s+([^;]+);', sql, re.IGNORECASE):
            revokes.setdefault(rm.group(1), set()).update(r.strip() for r in rm.group(2).split(','))

    secdef = [f for f in funcs if f['secdef']]
    flagged = [f for f in funcs if f['flags']]
    bizid_unguarded = [f for f in funcs if 'BIZID_UNGUARDED' in f['flags']]

    lines = ['# SECURITY DEFINER Inventory (generated — scripts/security_inventory.py)', '']
    lines.append(f'- Functions scanned (latest definition): **{len(funcs)}**')
    lines.append(f'- SECURITY DEFINER: **{len(secdef)}**')
    lines.append(f'- Public/token-gated by design: **{len(PUBLIC_BY_DESIGN & {f["name"] for f in funcs})}**')
    lines.append(f'- Flagged: **{len(flagged)}** (BIZID_UNGUARDED: **{len(bizid_unguarded)}**)')
    lines.append('')
    lines.append('| Function | Params | DEFINER | Guarded | biz_id | search_path | Grants | Flags |')
    lines.append('|---|---|---|---|---|---|---|---|')
    for f in sorted(funcs, key=lambda x: (x['name'], x['params'])):
        g = sorted(grants.get(f['name'], set()))
        lines.append(
            f"| `{f['name']}` | {f['params'].strip()[:60]} | "
            f"{'YES' if f['secdef'] else ''} | {'yes' if f['guarded'] else 'no'} | "
            f"{'yes' if f['has_bizid'] else ''} | {'yes' if f['sp_safe'] else 'NO'} | "
            f"{', '.join(g) or 'default'} | {', '.join(f['flags']) if f['flags'] else ''} |"
        )
    open('supabase/security/SECURITY_DEFINER_INVENTORY.md', 'w').write('\n'.join(lines) + '\n')

    m = ['# RPC Attack Matrix (generated — scripts/security_inventory.py)', '']
    m.append('Every sensitive RPC must be adversarially tested with: anonymous / wrong tenant / '
             'correct-tenant-wrong-role / removed member / sibling business / null params / '
             'duplicate calls / replay / extreme input. P0 = SECURITY DEFINER + business_id param + '
             'no caller guard (real cross-tenant leak class). P1 = SECURITY DEFINER + no guard.')
    m.append('')
    m.append('| RPC | biz_id param | caller guard | grants | class | priority |')
    m.append('|---|---|---|---|---|---|')
    for f in sorted(secdef, key=lambda x: (x['guarded'], x['name'])):
        g = sorted(grants.get(f['name'], set()))
        if f['public_ok']:
            cls, pri = 'PUBLIC_BY_DESIGN', 'documented'
        elif not f['guarded'] and f['has_bizid']:
            cls, pri = 'BIZID_UNGUARDED', 'P0'
        elif not f['guarded']:
            cls, pri = 'NO_CALLER_GUARD', 'P1'
        else:
            cls, pri = 'guarded', 'P2'
        m.append(f"| `{f['name']}` | {'yes' if f['has_bizid'] else ''} | "
                 f"{'yes' if f['guarded'] else '**NO**'} | {', '.join(g) or 'default'} | {cls} | {pri} |")
    open('supabase/security/RPC_ATTACK_MATRIX.md', 'w').write('\n'.join(m) + '\n')

    print(f'scanned={len(funcs)} secdef={len(secdef)} flagged={len(flagged)} bizid_unguarded={len(bizid_unguarded)}')
    for f in sorted(flagged, key=lambda x: x['name'])[:40]:
        if f['flags'] != ['NO_SEARCH_PATH']:
            print(f"  {','.join(f['flags'])}: {f['name']}")

if __name__ == '__main__':
    main()
, '', sql)

OPTION_TAIL_LIMIT = 600

PUBLIC_BY_DESIGN = {
    # These RPCs are intentionally reachable without a signed-in user because
    # they back tokenized portal/signature/quote flows or
    # public pricing/discovery. Only actively used, least-data public contracts belong here.
    'accept_portal_invitation',
    'convert_currency', 'decline_signature',
    'get_enabled_sso_providers', 'get_exchange_rate',
    'get_pricing_tiers', 'get_public_country_options',
    'get_public_regional_pricing', 'get_quote_by_token', 'mark_signature_viewed',
    'respond_to_quote', 'verify_portal_session',
}

GUARD_PATTERNS = [
    r'get_current_staff', r'auth\.uid\(\)', r'is_platform_admin',
    r'FROM\s+(public\.)?staff', r'auth\.jwt\(\)',
    r'user_id\s*=\s*auth\.uid\(\)', r'token',  # token-gated public helpers
]

def split_functions(sql):
    funcs = []
    for m in re.finditer(
        r'CREATE\s+OR\s+REPLACE\s+FUNCTION\s+(?:public\.)?([a-zA-Z_][\w]*)\s*\(([^)]*)\)',
        sql, re.IGNORECASE,
    ):
        name, params = m.group(1), m.group(2)
        rest = sql[m.end():]
        as_m = re.search(r'\bAS\s+(\$[\w$]*\$)', rest, re.IGNORECASE)
        if not as_m:
            continue
        tag = as_m.group(1)
        body_start = sql.find(tag, m.end()) + len(tag)
        body_end = sql.find(tag, body_start)
        if body_end == -1:
            continue
        body = sql[body_start:body_end]
        tail = sql[body_end + len(tag): body_end + len(tag) + OPTION_TAIL_LIMIT].split(';')[0]
        funcs.append({'name': name, 'params': params, 'body': body, 'tail': tail,
                      'migration': '', '_start': m.start()})
    return funcs

def classify(f):
    secdef = bool(re.search(r'SECURITY\s+DEFINER', f['tail'], re.IGNORECASE))
    guarded = any(re.search(p, f['body'], re.IGNORECASE) for p in GUARD_PATTERNS)
    has_bizid = 'business_id' in f['params'].lower()
    sp_safe = bool(re.search(r'search_path', f['tail'], re.IGNORECASE))
    public_ok = f['name'] in PUBLIC_BY_DESIGN
    flags = []
    if secdef and not guarded and not public_ok:
        flags.append('NO_CALLER_GUARD')
    if secdef and has_bizid and not guarded and not public_ok:
        flags.append('BIZID_UNGUARDED')
    if secdef and not sp_safe:
        flags.append('NO_SEARCH_PATH')
    return {'secdef': secdef, 'guarded': guarded, 'has_bizid': has_bizid,
            'sp_safe': sp_safe, 'public_ok': public_ok, 'flags': flags}

def normalize_signature(params):
    """Normalize CREATE parameter declarations and DROP identity arguments."""
    normalized = []
    for part in params.split(','):
        value = part.strip().split('=')[0].strip()
        value = re.sub(r'\s+DEFAULT\s+.*$', '', value, flags=re.IGNORECASE).strip()
        tokens = value.split()
        if not tokens:
            continue
        # CREATE declarations start with a parameter name; DROP signatures do not.
        if len(tokens) > 1 and re.match(r'^[a-zA-Z_][\w$]*$', tokens[0]):
            value = ' '.join(tokens[1:])
        else:
            value = ' '.join(tokens)
        value = re.sub(r'\s+', ' ', value).lower().replace('public.', '')
        normalized.append(value)
    return ','.join(normalized)


def main():
    latest = {}
    filelist = sorted(glob.glob('supabase/migrations/*.sql'))
    drop_re = re.compile(
        r'\bDROP\s+FUNCTION\s+(?:IF\s+EXISTS\s+)?(?:public\.)?'
        r'([a-zA-Z_][\w]*)\s*\(([^)]*)\)', re.IGNORECASE)
    for path in filelist:
        raw_sql = open(path, encoding='utf-8', errors='replace').read()
        sql = strip_comments(raw_sql)
        operations = []
        for match in drop_re.finditer(sql):
            operations.append((match.start(), 'drop', match))
        for f in split_functions(sql):
            operations.append((f['_start'], 'create', f))
        for _, operation, item in sorted(operations, key=lambda entry: entry[0]):
            if operation == 'drop':
                drop_name = item.group(1)
                drop_signature = normalize_signature(item.group(2))
                for key, existing in list(latest.items()):
                    if key[0] == drop_name and normalize_signature(existing['params']) == drop_signature:
                        latest.pop(key, None)
            else:
                key = (item['name'], item['params'])
                item['migration'] = path.split('/')[-1]
                latest[key] = item  # later migrations redefine -> keep the last def

    funcs = list(latest.values())
    for f in funcs:
        f.pop('_start', None)
        f.update(classify(f))

    grants = {}
    revokes = {}
    for path in filelist:
        sql = open(path, encoding='utf-8', errors='replace').read()
        for gm in re.finditer(r'GRANT\s+EXECUTE\s+ON\s+FUNCTION\s+(?:public\.)?([a-zA-Z_][\w]*)\s*\([^)]*\)\s+TO\s+([^;]+);', sql, re.IGNORECASE):
            grants.setdefault(gm.group(1), set()).update(r.strip() for r in gm.group(2).split(','))
        for rm in re.finditer(r'REVOKE\s+EXECUTE\s+ON\s+FUNCTION\s+(?:public\.)?([a-zA-Z_][\w]*)\s*\([^)]*\)\s+FROM\s+([^;]+);', sql, re.IGNORECASE):
            revokes.setdefault(rm.group(1), set()).update(r.strip() for r in rm.group(2).split(','))

    secdef = [f for f in funcs if f['secdef']]
    flagged = [f for f in funcs if f['flags']]
    bizid_unguarded = [f for f in funcs if 'BIZID_UNGUARDED' in f['flags']]

    lines = ['# SECURITY DEFINER Inventory (generated — scripts/security_inventory.py)', '']
    lines.append(f'- Functions scanned (latest definition): **{len(funcs)}**')
    lines.append(f'- SECURITY DEFINER: **{len(secdef)}**')
    lines.append(f'- Public/token-gated by design: **{len(PUBLIC_BY_DESIGN & {f["name"] for f in funcs})}**')
    lines.append(f'- Flagged: **{len(flagged)}** (BIZID_UNGUARDED: **{len(bizid_unguarded)}**)')
    lines.append('')
    lines.append('| Function | Params | DEFINER | Guarded | biz_id | search_path | Grants | Flags |')
    lines.append('|---|---|---|---|---|---|---|---|')
    for f in sorted(funcs, key=lambda x: (x['name'], x['params'])):
        g = sorted(grants.get(f['name'], set()))
        lines.append(
            f"| `{f['name']}` | {f['params'].strip()[:60]} | "
            f"{'YES' if f['secdef'] else ''} | {'yes' if f['guarded'] else 'no'} | "
            f"{'yes' if f['has_bizid'] else ''} | {'yes' if f['sp_safe'] else 'NO'} | "
            f"{', '.join(g) or 'default'} | {', '.join(f['flags']) if f['flags'] else ''} |"
        )
    open('supabase/security/SECURITY_DEFINER_INVENTORY.md', 'w').write('\n'.join(lines) + '\n')

    m = ['# RPC Attack Matrix (generated — scripts/security_inventory.py)', '']
    m.append('Every sensitive RPC must be adversarially tested with: anonymous / wrong tenant / '
             'correct-tenant-wrong-role / removed member / sibling business / null params / '
             'duplicate calls / replay / extreme input. P0 = SECURITY DEFINER + business_id param + '
             'no caller guard (real cross-tenant leak class). P1 = SECURITY DEFINER + no guard.')
    m.append('')
    m.append('| RPC | biz_id param | caller guard | grants | class | priority |')
    m.append('|---|---|---|---|---|---|')
    for f in sorted(secdef, key=lambda x: (x['guarded'], x['name'])):
        g = sorted(grants.get(f['name'], set()))
        if f['public_ok']:
            cls, pri = 'PUBLIC_BY_DESIGN', 'documented'
        elif not f['guarded'] and f['has_bizid']:
            cls, pri = 'BIZID_UNGUARDED', 'P0'
        elif not f['guarded']:
            cls, pri = 'NO_CALLER_GUARD', 'P1'
        else:
            cls, pri = 'guarded', 'P2'
        m.append(f"| `{f['name']}` | {'yes' if f['has_bizid'] else ''} | "
                 f"{'yes' if f['guarded'] else '**NO**'} | {', '.join(g) or 'default'} | {cls} | {pri} |")
    open('supabase/security/RPC_ATTACK_MATRIX.md', 'w').write('\n'.join(m) + '\n')

    print(f'scanned={len(funcs)} secdef={len(secdef)} flagged={len(flagged)} bizid_unguarded={len(bizid_unguarded)}')
    for f in sorted(flagged, key=lambda x: x['name'])[:40]:
        if f['flags'] != ['NO_SEARCH_PATH']:
            print(f"  {','.join(f['flags'])}: {f['name']}")

if __name__ == '__main__':
    main()
, tokens[0]):
            value = ' '.join(tokens[1:])
        else:
            value = ' '.join(tokens)
        value = re.sub(r'\\s+', ' ', value).lower().replace('public.', '')
        normalized.append(value)
    return ','.join(normalized)


def main():
    latest = {}
    filelist = sorted(glob.glob('supabase/migrations/*.sql'))
    drop_re = re.compile(
        r'\\bDROP\\s+FUNCTION\\s+(?:IF\\s+EXISTS\\s+)?(?:public\\.)?'
        r'([a-zA-Z_][\\w]*)\\s*\\(([^)]*)\\)', re.IGNORECASE)
    for path in filelist:
        raw_sql = open(path, encoding='utf-8', errors='replace').read()
        sql = strip_comments(raw_sql)
        operations = []
        for match in drop_re.finditer(sql):
            operations.append((match.start(), 'drop', match))
        for f in split_functions(sql):
            operations.append((f['_start'], 'create', f))
        for _, operation, item in sorted(operations, key=lambda entry: entry[0]):
            if operation == 'drop':
                key = (item.group(1), normalize_signature(item.group(2)))
                latest.pop(key, None)
            else:
                key = (item['name'], normalize_signature(item['params']))
                item['migration'] = path.split('/')[-1]
                latest[key] = item  # later migrations redefine -> keep the last def

    funcs = list(latest.values())
    for f in funcs:
        f.update(classify(f))

    grants = {}
    revokes = {}
    for path in filelist:
        sql = open(path, encoding='utf-8', errors='replace').read()
        for gm in re.finditer(r'GRANT\s+EXECUTE\s+ON\s+FUNCTION\s+(?:public\.)?([a-zA-Z_][\w]*)\s*\([^)]*\)\s+TO\s+([^;]+);', sql, re.IGNORECASE):
            grants.setdefault(gm.group(1), set()).update(r.strip() for r in gm.group(2).split(','))
        for rm in re.finditer(r'REVOKE\s+EXECUTE\s+ON\s+FUNCTION\s+(?:public\.)?([a-zA-Z_][\w]*)\s*\([^)]*\)\s+FROM\s+([^;]+);', sql, re.IGNORECASE):
            revokes.setdefault(rm.group(1), set()).update(r.strip() for r in rm.group(2).split(','))

    secdef = [f for f in funcs if f['secdef']]
    flagged = [f for f in funcs if f['flags']]
    bizid_unguarded = [f for f in funcs if 'BIZID_UNGUARDED' in f['flags']]

    lines = ['# SECURITY DEFINER Inventory (generated — scripts/security_inventory.py)', '']
    lines.append(f'- Functions scanned (latest definition): **{len(funcs)}**')
    lines.append(f'- SECURITY DEFINER: **{len(secdef)}**')
    lines.append(f'- Public/token-gated by design: **{len(PUBLIC_BY_DESIGN & {f["name"] for f in funcs})}**')
    lines.append(f'- Flagged: **{len(flagged)}** (BIZID_UNGUARDED: **{len(bizid_unguarded)}**)')
    lines.append('')
    lines.append('| Function | Params | DEFINER | Guarded | biz_id | search_path | Grants | Flags |')
    lines.append('|---|---|---|---|---|---|---|---|')
    for f in sorted(funcs, key=lambda x: (x['name'], x['params'])):
        g = sorted(grants.get(f['name'], set()))
        lines.append(
            f"| `{f['name']}` | {f['params'].strip()[:60]} | "
            f"{'YES' if f['secdef'] else ''} | {'yes' if f['guarded'] else 'no'} | "
            f"{'yes' if f['has_bizid'] else ''} | {'yes' if f['sp_safe'] else 'NO'} | "
            f"{', '.join(g) or 'default'} | {', '.join(f['flags']) if f['flags'] else ''} |"
        )
    open('supabase/security/SECURITY_DEFINER_INVENTORY.md', 'w').write('\n'.join(lines) + '\n')

    m = ['# RPC Attack Matrix (generated — scripts/security_inventory.py)', '']
    m.append('Every sensitive RPC must be adversarially tested with: anonymous / wrong tenant / '
             'correct-tenant-wrong-role / removed member / sibling business / null params / '
             'duplicate calls / replay / extreme input. P0 = SECURITY DEFINER + business_id param + '
             'no caller guard (real cross-tenant leak class). P1 = SECURITY DEFINER + no guard.')
    m.append('')
    m.append('| RPC | biz_id param | caller guard | grants | class | priority |')
    m.append('|---|---|---|---|---|---|')
    for f in sorted(secdef, key=lambda x: (x['guarded'], x['name'])):
        g = sorted(grants.get(f['name'], set()))
        if f['public_ok']:
            cls, pri = 'PUBLIC_BY_DESIGN', 'documented'
        elif not f['guarded'] and f['has_bizid']:
            cls, pri = 'BIZID_UNGUARDED', 'P0'
        elif not f['guarded']:
            cls, pri = 'NO_CALLER_GUARD', 'P1'
        else:
            cls, pri = 'guarded', 'P2'
        m.append(f"| `{f['name']}` | {'yes' if f['has_bizid'] else ''} | "
                 f"{'yes' if f['guarded'] else '**NO**'} | {', '.join(g) or 'default'} | {cls} | {pri} |")
    open('supabase/security/RPC_ATTACK_MATRIX.md', 'w').write('\n'.join(m) + '\n')

    print(f'scanned={len(funcs)} secdef={len(secdef)} flagged={len(flagged)} bizid_unguarded={len(bizid_unguarded)}')
    for f in sorted(flagged, key=lambda x: x['name'])[:40]:
        if f['flags'] != ['NO_SEARCH_PATH']:
            print(f"  {','.join(f['flags'])}: {f['name']}")

if __name__ == '__main__':
    main()
