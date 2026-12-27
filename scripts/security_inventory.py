#!/usr/bin/env python3
"""Avenize security inventory — generated from migrations.

Outputs:
  supabase/security/SECURITY_DEFINER_INVENTORY.md — every function, its
    privilege model, caller guard, grants, flags.
  supabase/security/RPC_ATTACK_MATRIX.md — the prioritized adversarial list.

Definitions and limits:
  - Scans dollar-quoted CREATE FUNCTION and CREATE OR REPLACE FUNCTION bodies
    in public schema migrations; it is a static source inventory, not a live
    database catalog export.
  - SECURITY DEFINER and search_path options are collected from both the
    declaration header and the option tail around the dollar-quoted body.
  - GUARDED is a heuristic: the body references a known caller/tenant marker.
    It does not prove authorization; adversarial tests are still required.
  - Public/token-gated helpers are an explicit exception class. Review the
    exception list against the live RPC contract; it is not proof of safety.
"""
import re
import glob
import os

PUBLIC_BY_DESIGN = {
    'accept_portal_invitation', 'convert_currency', 'decline_signature',
    'get_enabled_sso_providers', 'get_exchange_rate', 'get_pricing_tiers',
    'get_public_country_options', 'get_public_regional_pricing',
    'get_quote_by_token', 'mark_signature_viewed', 'respond_to_quote',
    'verify_portal_session',
}

GUARD_PATTERNS = [
    r'get_current_staff', r'auth\.uid\(\)', r'is_platform_admin',
    r'FROM\s+(public\.)?staff', r'auth\.jwt\(\)',
    r'user_id\s*=\s*auth\.uid\(\)', r'token',
]

_FUNCTION_START = re.compile(
    r'\bCREATE\s+(?:OR\s+REPLACE\s+)?FUNCTION\s+'
    r'((?:"[^"]+"|[a-zA-Z_][\w$]*)(?:\s*\.\s*(?:"[^"]+"|[a-zA-Z_][\w$]*))?)\s*\(',
    re.IGNORECASE,
)

def _matching_paren(sql, opening):
    """Find the closing argument-list parenthesis without counting quoted/comment text."""
    depth, i = 1, opening + 1
    quote = None
    while i < len(sql):
        ch = sql[i]
        if quote == "'":
            if ch == "'" and i + 1 < len(sql) and sql[i + 1] == "'":
                i += 2
                continue
            if ch == "'":
                quote = None
            i += 1
            continue
        if quote == '"':
            if ch == '"' and i + 1 < len(sql) and sql[i + 1] == '"':
                i += 2
                continue
            if ch == '"':
                quote = None
            i += 1
            continue
        if sql.startswith("--", i):
            nl = sql.find("\n", i + 2)
            i = len(sql) if nl < 0 else nl + 1
            continue
        if sql.startswith("/*", i):
            close = sql.find("*/", i + 2)
            i = len(sql) if close < 0 else close + 2
            continue
        if ch in ("'", '"'):
            quote = ch
            i += 1
            continue
        if ch == "(":
            depth += 1
        elif ch == ")":
            depth -= 1
            if depth == 0:
                return i
        i += 1
    return -1

def split_functions(sql):
    """Extract dollar-quoted public functions in either CREATE syntax.

    SECURITY DEFINER and SET search_path can appear before or after AS, so
    classification receives both the declaration header and option tail.
    """
    funcs = []
    for match in _FUNCTION_START.finditer(sql):
        qualified = match.group(1).strip()
        parts = [p.strip().strip('"') for p in qualified.split(".")]
        schema, name = (parts[0].lower(), parts[1]) if len(parts) == 2 else ("public", parts[0])
        if schema != "public":
            continue
        opening = match.end() - 1
        closing = _matching_paren(sql, opening)
        if closing < 0:
            continue
        as_match = re.search(r'\bAS\s+(\$[a-zA-Z_0-9]*\$)', sql[closing + 1:], re.IGNORECASE)
        if not as_match:
            continue
        as_start = closing + 1 + as_match.start()
        tag = as_match.group(1)
        body_start = closing + 1 + as_match.end()
        body_end = sql.find(tag, body_start)
        if body_end < 0:
            continue
        statement_end = sql.find(";", body_end + len(tag))
        if statement_end < 0:
            statement_end = len(sql)
        header = sql[match.start():as_start]
        tail = sql[body_end + len(tag):statement_end]
        funcs.append({
            "schema": schema,
            "name": name,
            "params": sql[opening + 1:closing],
            "body": sql[body_start:body_end],
            "options": header + "\n" + tail,
            "migration": "",
        })
    return funcs


_TYPE_START_WORDS = {
    'smallint', 'integer', 'int', 'bigint', 'decimal', 'numeric', 'real',
    'double', 'serial', 'bigserial', 'boolean', 'bool', 'text', 'varchar',
    'character', 'char', 'nchar', 'nvarchar', 'bytea', 'uuid', 'json',
    'jsonb', 'date', 'time', 'timestamp', 'interval', 'inet', 'cidr',
    'macaddr', 'money', 'oid', 'record', 'void', 'anyelement', 'anyarray',
    'anynonarray', 'anyenum', 'anyrange', 'anycompatible', 'anycompatiblearray',
    'setof', 'table', 'bit', 'varbit', 'name', 'xml', 'tsvector', 'tsquery',
}

def split_sql_arguments(value):
    parts, start, depth, quote, i = [], 0, 0, None, 0
    while i < len(value):
        ch = value[i]
        if quote == "'":
            if ch == "'" and i + 1 < len(value) and value[i + 1] == "'":
                i += 2
                continue
            if ch == "'":
                quote = None
            i += 1
            continue
        if quote == '"':
            if ch == '"' and i + 1 < len(value) and value[i + 1] == '"':
                i += 2
                continue
            if ch == '"':
                quote = None
            i += 1
            continue
        if ch in ("'", '"'):
            quote = ch
        elif ch == "(":
            depth += 1
        elif ch == ")":
            depth = max(0, depth - 1)
        elif ch == "," and depth == 0:
            parts.append(value[start:i].strip())
            start = i + 1
        i += 1
    tail = value[start:].strip()
    if tail:
        parts.append(tail)
    return parts

def strip_argument_default(argument):
    depth, quote, i = 0, None, 0
    while i < len(argument):
        ch = argument[i]
        if quote == "'":
            if ch == "'" and i + 1 < len(argument) and argument[i + 1] == "'":
                i += 2
                continue
            if ch == "'":
                quote = None
            i += 1
            continue
        if quote == '"':
            if ch == '"' and i + 1 < len(argument) and argument[i + 1] == '"':
                i += 2
                continue
            if ch == '"':
                quote = None
            i += 1
            continue
        if ch in ("'", '"'):
            quote = ch
            i += 1
            continue
        if ch == "(":
            depth += 1
        elif ch == ")":
            depth = max(0, depth - 1)
        elif depth == 0:
            if ch == "=":
                return argument[:i].strip()
            if argument[i:i + 7].upper() == "DEFAULT" and (i == 0 or argument[i - 1].isspace()) and (i + 7 == len(argument) or argument[i + 7].isspace()):
                return argument[:i].strip()
        i += 1
    return argument.strip()

def normalize_identity_args(params):
    normalized = []
    for argument in split_sql_arguments(params):
        argument = strip_argument_default(argument)
        argument = re.sub(r'^(?:INOUT|IN|OUT|VARIADIC)\s+', '', argument, flags=re.IGNORECASE).strip()
        named = re.match(r'^("(?:[^"]|"")+"|[a-zA-Z_][\w$]*)\s+(.+)$', argument)
        if named:
            first = named.group(1).strip('"').lower()
            first_base = re.sub(r'\[\]$', '', first)
            if first_base not in _TYPE_START_WORDS:
                argument = named.group(2).strip()
        normalized.append(re.sub(r'\s+', ' ', argument).strip().lower())
    return ','.join(normalized)

def classify(f):
    secdef = bool(re.search(r'SECURITY\s+DEFINER', f['options'], re.IGNORECASE))
    guarded = any(re.search(p, f['body'], re.IGNORECASE) for p in GUARD_PATTERNS)
    has_bizid = 'business_id' in f['params'].lower()
    sp_safe = bool(re.search(r'\bsearch_path\b', f['options'], re.IGNORECASE))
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

def migration_order(path):
    name = os.path.basename(path)
    timestamp = re.match(r'^(\d{14})', name)
    if timestamp:
        archive_priority = 1 if '/migration-ledger-archive/' in path else 0
        return (1, int(timestamp.group(1)), archive_priority, name)
    ordinal = re.match(r'^(?:m)?(\d{3,4})_', name, re.IGNORECASE)
    if ordinal:
        return (0, int(ordinal.group(1)), 0, name)
    if name.lower().startswith('zzzz'):
        return (2, 0, 0, name)
    return (0, 0, 0, name)


def read_sql_source(path):
    sql = open(path, encoding='utf-8', errors='replace').read()
    if path.endswith('.sql.txt'):
        marker = '-- Do not move into supabase/migrations or replay against any database.\n\n'
        if marker not in sql:
            raise ValueError(f'Archive file missing archival-only header: {path}')
        sql = sql.split(marker, 1)[1]
    return sql


def main():
    runnable_files = sorted(glob.glob('supabase/migrations/*.sql'), key=migration_order)
    archive_files = sorted(glob.glob('docs/security/migration-ledger-archive/*.sql.txt'), key=migration_order)
    filelist = sorted(runnable_files + archive_files, key=migration_order)

    latest = {}
    for path in filelist:
        sql = read_sql_source(path)
        for f in split_functions(sql):
            key = (f['schema'], f['name'], f['params'])
            f['migration'] = os.path.basename(path)
            f['source_kind'] = 'ledger_archive' if path.endswith('.sql.txt') else 'runnable_migration'
            latest[key] = f

    funcs = list(latest.values())
    for f in funcs:
        f.update(classify(f))

    grants = {}
    revokes = {}
    for path in filelist:
        sql = read_sql_source(path)
        for gm in re.finditer(r'GRANT\s+EXECUTE\s+ON\s+FUNCTION\s+(?:public\.)?([a-zA-Z_][\w]*)\s*\([^)]*\)\s+TO\s+([^;]+);', sql, re.IGNORECASE):
            grants.setdefault(gm.group(1), set()).update(r.strip() for r in gm.group(2).split(','))
        for rm in re.finditer(r'REVOKE\s+(?:ALL|EXECUTE)\s+ON\s+FUNCTION\s+(?:public\.)?([a-zA-Z_][\w]*)\s*\([^)]*\)\s+FROM\s+([^;]+);', sql, re.IGNORECASE):
            revokes.setdefault(rm.group(1), set()).update(r.strip() for r in rm.group(2).split(','))

    secdef = [f for f in funcs if f['secdef']]
    flagged = [f for f in funcs if f['flags']]
    bizid_unguarded = [f for f in funcs if 'BIZID_UNGUARDED' in f['flags']]

    lines = ['# SECURITY DEFINER Inventory (generated — scripts/security_inventory.py)', '']
    lines.append('> Static source inventory, not a live catalog. Includes runnable migration files plus exact SQL payloads recovered from the live migration ledger. Archived .sql.txt files are evidence only and must never be replayed.')
    lines.append('')
    lines.append(f'- Runnable migration files: **{len(runnable_files)}**')
    lines.append(f'- Exact archived ledger payloads: **{len(archive_files)}**')
    lines.append(f'- Functions scanned (latest definition): **{len(funcs)}**')
    lines.append(f'- SECURITY DEFINER: **{len(secdef)}**')
    lines.append(f'- Public/token-gated by design: **{len(PUBLIC_BY_DESIGN & {f["name"] for f in funcs})}**')
    lines.append(f'- Flagged: **{len(flagged)}** (BIZID_UNGUARDED: **{len(bizid_unguarded)}**)')
    lines.append('')
    lines.append('| Function | Params | DEFINER | Guarded | biz_id | search_path | Grants | Source | Flags |')
    lines.append('|---|---|---|---|---|---|---|---|---|')
    for f in sorted(funcs, key=lambda x: (x['name'], x['params'])):
        g = sorted(grants.get(f['name'], set()))
        r = sorted(revokes.get(f['name'], set()))
        grant_text = ', '.join(g) or 'default'
        if r:
            grant_text += ' (revoked from ' + ', '.join(r) + ')'
        lines.append(
            f"| {f['name']} | {f['params'].strip()[:60]} | "
            f"{'YES' if f['secdef'] else ''} | {'yes' if f['guarded'] else 'no'} | "
            f"{'yes' if f['has_bizid'] else ''} | {'yes' if f['sp_safe'] else 'NO'} | "
            f"{grant_text} | {f['source_kind']} | {', '.join(f['flags']) if f['flags'] else ''} |"
        )
    open('supabase/security/SECURITY_DEFINER_INVENTORY.md', 'w').write('\n'.join(lines) + '\n')

    m = ['# RPC Attack Matrix (generated — scripts/security_inventory.py)', '']
    m.append('Every sensitive RPC must be adversarially tested with: anonymous / wrong tenant / '
             'correct-tenant-wrong-role / removed member / sibling business / null params / '
             'duplicate calls / replay / extreme input. P0 = SECURITY DEFINER + business_id param + '
             'no caller guard (real cross-tenant leak class). P1 = SECURITY DEFINER + no guard.')
    m.append('')
    m.append(f'Source: {len(runnable_files)} runnable migrations plus {len(archive_files)} archival-only applied payloads.')
    m.append('')
    m.append('| RPC | biz_id param | caller guard | grants | class | priority | source |')
    m.append('|---|---|---|---|---|---|---|')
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
        m.append(f"| {f['name']} | {'yes' if f['has_bizid'] else ''} | "
                 f"{'yes' if f['guarded'] else '**NO**'} | {', '.join(g) or 'default'} | {cls} | {pri} | {f['source_kind']} |")
    open('supabase/security/RPC_ATTACK_MATRIX.md', 'w').write('\n'.join(m) + '\n')

    print(f'runnable={len(runnable_files)} archived={len(archive_files)} scanned={len(funcs)} secdef={len(secdef)} flagged={len(flagged)} bizid_unguarded={len(bizid_unguarded)}')
    for f in sorted(flagged, key=lambda x: x['name'])[:40]:
        if f['flags'] != ['NO_SEARCH_PATH']:
            print(f"  {','.join(f['flags'])}: {f['name']}")



if __name__ == '__main__':
    main()
, argument)
        if named:
            first = named.group(1).strip('"').lower()
            first_base = re.sub(r'\\[\\]$', '', first)
            if first_base not in _TYPE_START_WORDS:
                argument = named.group(2).strip()
        normalized.append(re.sub(r'\\s+', ' ', argument).strip().lower())
    return ','.join(normalized)

def classify(f):
    secdef = bool(re.search(r'SECURITY\s+DEFINER', f['options'], re.IGNORECASE))
    guarded = any(re.search(p, f['body'], re.IGNORECASE) for p in GUARD_PATTERNS)
    has_bizid = 'business_id' in f['params'].lower()
    sp_safe = bool(re.search(r'\bsearch_path\b', f['options'], re.IGNORECASE))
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

def migration_order(path):
    name = os.path.basename(path)
    timestamp = re.match(r'^(\d{14})', name)
    if timestamp:
        archive_priority = 1 if '/migration-ledger-archive/' in path else 0
        return (1, int(timestamp.group(1)), archive_priority, name)
    ordinal = re.match(r'^(?:m)?(\d{3,4})_', name, re.IGNORECASE)
    if ordinal:
        return (0, int(ordinal.group(1)), 0, name)
    if name.lower().startswith('zzzz'):
        return (2, 0, 0, name)
    return (0, 0, 0, name)


def read_sql_source(path):
    sql = open(path, encoding='utf-8', errors='replace').read()
    if path.endswith('.sql.txt'):
        marker = '-- Do not move into supabase/migrations or replay against any database.\n\n'
        if marker not in sql:
            raise ValueError(f'Archive file missing archival-only header: {path}')
        sql = sql.split(marker, 1)[1]
    return sql


def main():
    runnable_files = sorted(glob.glob('supabase/migrations/*.sql'), key=migration_order)
    archive_files = sorted(glob.glob('docs/security/migration-ledger-archive/*.sql.txt'), key=migration_order)
    filelist = sorted(runnable_files + archive_files, key=migration_order)

    latest = {}
    for path in filelist:
        sql = read_sql_source(path)
        for f in split_functions(sql):
            key = (f['schema'], f['name'], f['params'])
            f['migration'] = os.path.basename(path)
            f['source_kind'] = 'ledger_archive' if path.endswith('.sql.txt') else 'runnable_migration'
            latest[key] = f

    funcs = list(latest.values())
    for f in funcs:
        f.update(classify(f))

    grants = {}
    revokes = {}
    for path in filelist:
        sql = read_sql_source(path)
        for gm in re.finditer(r'GRANT\s+EXECUTE\s+ON\s+FUNCTION\s+(?:public\.)?([a-zA-Z_][\w]*)\s*\([^)]*\)\s+TO\s+([^;]+);', sql, re.IGNORECASE):
            grants.setdefault(gm.group(1), set()).update(r.strip() for r in gm.group(2).split(','))
        for rm in re.finditer(r'REVOKE\s+(?:ALL|EXECUTE)\s+ON\s+FUNCTION\s+(?:public\.)?([a-zA-Z_][\w]*)\s*\([^)]*\)\s+FROM\s+([^;]+);', sql, re.IGNORECASE):
            revokes.setdefault(rm.group(1), set()).update(r.strip() for r in rm.group(2).split(','))

    secdef = [f for f in funcs if f['secdef']]
    flagged = [f for f in funcs if f['flags']]
    bizid_unguarded = [f for f in funcs if 'BIZID_UNGUARDED' in f['flags']]

    lines = ['# SECURITY DEFINER Inventory (generated — scripts/security_inventory.py)', '']
    lines.append('> Static source inventory, not a live catalog. Includes runnable migration files plus exact SQL payloads recovered from the live migration ledger. Archived .sql.txt files are evidence only and must never be replayed.')
    lines.append('')
    lines.append(f'- Runnable migration files: **{len(runnable_files)}**')
    lines.append(f'- Exact archived ledger payloads: **{len(archive_files)}**')
    lines.append(f'- Functions scanned (latest definition): **{len(funcs)}**')
    lines.append(f'- SECURITY DEFINER: **{len(secdef)}**')
    lines.append(f'- Public/token-gated by design: **{len(PUBLIC_BY_DESIGN & {f["name"] for f in funcs})}**')
    lines.append(f'- Flagged: **{len(flagged)}** (BIZID_UNGUARDED: **{len(bizid_unguarded)}**)')
    lines.append('')
    lines.append('| Function | Params | DEFINER | Guarded | biz_id | search_path | Grants | Source | Flags |')
    lines.append('|---|---|---|---|---|---|---|---|---|')
    for f in sorted(funcs, key=lambda x: (x['name'], x['params'])):
        g = sorted(grants.get(f['name'], set()))
        r = sorted(revokes.get(f['name'], set()))
        grant_text = ', '.join(g) or 'default'
        if r:
            grant_text += ' (revoked from ' + ', '.join(r) + ')'
        lines.append(
            f"| {f['name']} | {f['params'].strip()[:60]} | "
            f"{'YES' if f['secdef'] else ''} | {'yes' if f['guarded'] else 'no'} | "
            f"{'yes' if f['has_bizid'] else ''} | {'yes' if f['sp_safe'] else 'NO'} | "
            f"{grant_text} | {f['source_kind']} | {', '.join(f['flags']) if f['flags'] else ''} |"
        )
    open('supabase/security/SECURITY_DEFINER_INVENTORY.md', 'w').write('\n'.join(lines) + '\n')

    m = ['# RPC Attack Matrix (generated — scripts/security_inventory.py)', '']
    m.append('Every sensitive RPC must be adversarially tested with: anonymous / wrong tenant / '
             'correct-tenant-wrong-role / removed member / sibling business / null params / '
             'duplicate calls / replay / extreme input. P0 = SECURITY DEFINER + business_id param + '
             'no caller guard (real cross-tenant leak class). P1 = SECURITY DEFINER + no guard.')
    m.append('')
    m.append(f'Source: {len(runnable_files)} runnable migrations plus {len(archive_files)} archival-only applied payloads.')
    m.append('')
    m.append('| RPC | biz_id param | caller guard | grants | class | priority | source |')
    m.append('|---|---|---|---|---|---|---|')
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
        m.append(f"| {f['name']} | {'yes' if f['has_bizid'] else ''} | "
                 f"{'yes' if f['guarded'] else '**NO**'} | {', '.join(g) or 'default'} | {cls} | {pri} | {f['source_kind']} |")
    open('supabase/security/RPC_ATTACK_MATRIX.md', 'w').write('\n'.join(m) + '\n')

    print(f'runnable={len(runnable_files)} archived={len(archive_files)} scanned={len(funcs)} secdef={len(secdef)} flagged={len(flagged)} bizid_unguarded={len(bizid_unguarded)}')
    for f in sorted(flagged, key=lambda x: x['name'])[:40]:
        if f['flags'] != ['NO_SEARCH_PATH']:
            print(f"  {','.join(f['flags'])}: {f['name']}")



if __name__ == '__main__':
    main()
, '', first)
            if first_base not in _TYPE_START_WORDS:
                argument = named.group(2).strip()
        normalized.append(re.sub(r'\\s+', ' ', argument).strip().lower())
    return ','.join(normalized)

def classify(f):
    secdef = bool(re.search(r'SECURITY\s+DEFINER', f['options'], re.IGNORECASE))
    guarded = any(re.search(p, f['body'], re.IGNORECASE) for p in GUARD_PATTERNS)
    has_bizid = 'business_id' in f['params'].lower()
    sp_safe = bool(re.search(r'\bsearch_path\b', f['options'], re.IGNORECASE))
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

def migration_order(path):
    name = os.path.basename(path)
    timestamp = re.match(r'^(\d{14})', name)
    if timestamp:
        archive_priority = 1 if '/migration-ledger-archive/' in path else 0
        return (1, int(timestamp.group(1)), archive_priority, name)
    ordinal = re.match(r'^(?:m)?(\d{3,4})_', name, re.IGNORECASE)
    if ordinal:
        return (0, int(ordinal.group(1)), 0, name)
    if name.lower().startswith('zzzz'):
        return (2, 0, 0, name)
    return (0, 0, 0, name)


def read_sql_source(path):
    sql = open(path, encoding='utf-8', errors='replace').read()
    if path.endswith('.sql.txt'):
        marker = '-- Do not move into supabase/migrations or replay against any database.\n\n'
        if marker not in sql:
            raise ValueError(f'Archive file missing archival-only header: {path}')
        sql = sql.split(marker, 1)[1]
    return sql


def main():
    runnable_files = sorted(glob.glob('supabase/migrations/*.sql'), key=migration_order)
    archive_files = sorted(glob.glob('docs/security/migration-ledger-archive/*.sql.txt'), key=migration_order)
    filelist = sorted(runnable_files + archive_files, key=migration_order)

    latest = {}
    for path in filelist:
        sql = read_sql_source(path)
        for f in split_functions(sql):
            key = (f['schema'], f['name'], f['params'])
            f['migration'] = os.path.basename(path)
            f['source_kind'] = 'ledger_archive' if path.endswith('.sql.txt') else 'runnable_migration'
            latest[key] = f

    funcs = list(latest.values())
    for f in funcs:
        f.update(classify(f))

    grants = {}
    revokes = {}
    for path in filelist:
        sql = read_sql_source(path)
        for gm in re.finditer(r'GRANT\s+EXECUTE\s+ON\s+FUNCTION\s+(?:public\.)?([a-zA-Z_][\w]*)\s*\([^)]*\)\s+TO\s+([^;]+);', sql, re.IGNORECASE):
            grants.setdefault(gm.group(1), set()).update(r.strip() for r in gm.group(2).split(','))
        for rm in re.finditer(r'REVOKE\s+(?:ALL|EXECUTE)\s+ON\s+FUNCTION\s+(?:public\.)?([a-zA-Z_][\w]*)\s*\([^)]*\)\s+FROM\s+([^;]+);', sql, re.IGNORECASE):
            revokes.setdefault(rm.group(1), set()).update(r.strip() for r in rm.group(2).split(','))

    secdef = [f for f in funcs if f['secdef']]
    flagged = [f for f in funcs if f['flags']]
    bizid_unguarded = [f for f in funcs if 'BIZID_UNGUARDED' in f['flags']]

    lines = ['# SECURITY DEFINER Inventory (generated — scripts/security_inventory.py)', '']
    lines.append('> Static source inventory, not a live catalog. Includes runnable migration files plus exact SQL payloads recovered from the live migration ledger. Archived .sql.txt files are evidence only and must never be replayed.')
    lines.append('')
    lines.append(f'- Runnable migration files: **{len(runnable_files)}**')
    lines.append(f'- Exact archived ledger payloads: **{len(archive_files)}**')
    lines.append(f'- Functions scanned (latest definition): **{len(funcs)}**')
    lines.append(f'- SECURITY DEFINER: **{len(secdef)}**')
    lines.append(f'- Public/token-gated by design: **{len(PUBLIC_BY_DESIGN & {f["name"] for f in funcs})}**')
    lines.append(f'- Flagged: **{len(flagged)}** (BIZID_UNGUARDED: **{len(bizid_unguarded)}**)')
    lines.append('')
    lines.append('| Function | Params | DEFINER | Guarded | biz_id | search_path | Grants | Source | Flags |')
    lines.append('|---|---|---|---|---|---|---|---|---|')
    for f in sorted(funcs, key=lambda x: (x['name'], x['params'])):
        g = sorted(grants.get(f['name'], set()))
        r = sorted(revokes.get(f['name'], set()))
        grant_text = ', '.join(g) or 'default'
        if r:
            grant_text += ' (revoked from ' + ', '.join(r) + ')'
        lines.append(
            f"| {f['name']} | {f['params'].strip()[:60]} | "
            f"{'YES' if f['secdef'] else ''} | {'yes' if f['guarded'] else 'no'} | "
            f"{'yes' if f['has_bizid'] else ''} | {'yes' if f['sp_safe'] else 'NO'} | "
            f"{grant_text} | {f['source_kind']} | {', '.join(f['flags']) if f['flags'] else ''} |"
        )
    open('supabase/security/SECURITY_DEFINER_INVENTORY.md', 'w').write('\n'.join(lines) + '\n')

    m = ['# RPC Attack Matrix (generated — scripts/security_inventory.py)', '']
    m.append('Every sensitive RPC must be adversarially tested with: anonymous / wrong tenant / '
             'correct-tenant-wrong-role / removed member / sibling business / null params / '
             'duplicate calls / replay / extreme input. P0 = SECURITY DEFINER + business_id param + '
             'no caller guard (real cross-tenant leak class). P1 = SECURITY DEFINER + no guard.')
    m.append('')
    m.append(f'Source: {len(runnable_files)} runnable migrations plus {len(archive_files)} archival-only applied payloads.')
    m.append('')
    m.append('| RPC | biz_id param | caller guard | grants | class | priority | source |')
    m.append('|---|---|---|---|---|---|---|')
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
        m.append(f"| {f['name']} | {'yes' if f['has_bizid'] else ''} | "
                 f"{'yes' if f['guarded'] else '**NO**'} | {', '.join(g) or 'default'} | {cls} | {pri} | {f['source_kind']} |")
    open('supabase/security/RPC_ATTACK_MATRIX.md', 'w').write('\n'.join(m) + '\n')

    print(f'runnable={len(runnable_files)} archived={len(archive_files)} scanned={len(funcs)} secdef={len(secdef)} flagged={len(flagged)} bizid_unguarded={len(bizid_unguarded)}')
    for f in sorted(flagged, key=lambda x: x['name'])[:40]:
        if f['flags'] != ['NO_SEARCH_PATH']:
            print(f"  {','.join(f['flags'])}: {f['name']}")



if __name__ == '__main__':
    main()
, argument)
        if named:
            first = named.group(1).strip('"').lower()
            first_base = re.sub(r'\\[\\]$', '', first)
            if first_base not in _TYPE_START_WORDS:
                argument = named.group(2).strip()
        normalized.append(re.sub(r'\\s+', ' ', argument).strip().lower())
    return ','.join(normalized)

def classify(f):
    secdef = bool(re.search(r'SECURITY\s+DEFINER', f['options'], re.IGNORECASE))
    guarded = any(re.search(p, f['body'], re.IGNORECASE) for p in GUARD_PATTERNS)
    has_bizid = 'business_id' in f['params'].lower()
    sp_safe = bool(re.search(r'\bsearch_path\b', f['options'], re.IGNORECASE))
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

def migration_order(path):
    name = os.path.basename(path)
    timestamp = re.match(r'^(\d{14})', name)
    if timestamp:
        archive_priority = 1 if '/migration-ledger-archive/' in path else 0
        return (1, int(timestamp.group(1)), archive_priority, name)
    ordinal = re.match(r'^(?:m)?(\d{3,4})_', name, re.IGNORECASE)
    if ordinal:
        return (0, int(ordinal.group(1)), 0, name)
    if name.lower().startswith('zzzz'):
        return (2, 0, 0, name)
    return (0, 0, 0, name)


def read_sql_source(path):
    sql = open(path, encoding='utf-8', errors='replace').read()
    if path.endswith('.sql.txt'):
        marker = '-- Do not move into supabase/migrations or replay against any database.\n\n'
        if marker not in sql:
            raise ValueError(f'Archive file missing archival-only header: {path}')
        sql = sql.split(marker, 1)[1]
    return sql


def main():
    runnable_files = sorted(glob.glob('supabase/migrations/*.sql'), key=migration_order)
    archive_files = sorted(glob.glob('docs/security/migration-ledger-archive/*.sql.txt'), key=migration_order)
    filelist = sorted(runnable_files + archive_files, key=migration_order)

    latest = {}
    for path in filelist:
        sql = read_sql_source(path)
        for f in split_functions(sql):
            key = (f['schema'], f['name'], f['params'])
            f['migration'] = os.path.basename(path)
            f['source_kind'] = 'ledger_archive' if path.endswith('.sql.txt') else 'runnable_migration'
            latest[key] = f

    funcs = list(latest.values())
    for f in funcs:
        f.update(classify(f))

    grants = {}
    revokes = {}
    for path in filelist:
        sql = read_sql_source(path)
        for gm in re.finditer(r'GRANT\s+EXECUTE\s+ON\s+FUNCTION\s+(?:public\.)?([a-zA-Z_][\w]*)\s*\([^)]*\)\s+TO\s+([^;]+);', sql, re.IGNORECASE):
            grants.setdefault(gm.group(1), set()).update(r.strip() for r in gm.group(2).split(','))
        for rm in re.finditer(r'REVOKE\s+(?:ALL|EXECUTE)\s+ON\s+FUNCTION\s+(?:public\.)?([a-zA-Z_][\w]*)\s*\([^)]*\)\s+FROM\s+([^;]+);', sql, re.IGNORECASE):
            revokes.setdefault(rm.group(1), set()).update(r.strip() for r in rm.group(2).split(','))

    secdef = [f for f in funcs if f['secdef']]
    flagged = [f for f in funcs if f['flags']]
    bizid_unguarded = [f for f in funcs if 'BIZID_UNGUARDED' in f['flags']]

    lines = ['# SECURITY DEFINER Inventory (generated — scripts/security_inventory.py)', '']
    lines.append('> Static source inventory, not a live catalog. Includes runnable migration files plus exact SQL payloads recovered from the live migration ledger. Archived .sql.txt files are evidence only and must never be replayed.')
    lines.append('')
    lines.append(f'- Runnable migration files: **{len(runnable_files)}**')
    lines.append(f'- Exact archived ledger payloads: **{len(archive_files)}**')
    lines.append(f'- Functions scanned (latest definition): **{len(funcs)}**')
    lines.append(f'- SECURITY DEFINER: **{len(secdef)}**')
    lines.append(f'- Public/token-gated by design: **{len(PUBLIC_BY_DESIGN & {f["name"] for f in funcs})}**')
    lines.append(f'- Flagged: **{len(flagged)}** (BIZID_UNGUARDED: **{len(bizid_unguarded)}**)')
    lines.append('')
    lines.append('| Function | Params | DEFINER | Guarded | biz_id | search_path | Grants | Source | Flags |')
    lines.append('|---|---|---|---|---|---|---|---|---|')
    for f in sorted(funcs, key=lambda x: (x['name'], x['params'])):
        g = sorted(grants.get(f['name'], set()))
        r = sorted(revokes.get(f['name'], set()))
        grant_text = ', '.join(g) or 'default'
        if r:
            grant_text += ' (revoked from ' + ', '.join(r) + ')'
        lines.append(
            f"| {f['name']} | {f['params'].strip()[:60]} | "
            f"{'YES' if f['secdef'] else ''} | {'yes' if f['guarded'] else 'no'} | "
            f"{'yes' if f['has_bizid'] else ''} | {'yes' if f['sp_safe'] else 'NO'} | "
            f"{grant_text} | {f['source_kind']} | {', '.join(f['flags']) if f['flags'] else ''} |"
        )
    open('supabase/security/SECURITY_DEFINER_INVENTORY.md', 'w').write('\n'.join(lines) + '\n')

    m = ['# RPC Attack Matrix (generated — scripts/security_inventory.py)', '']
    m.append('Every sensitive RPC must be adversarially tested with: anonymous / wrong tenant / '
             'correct-tenant-wrong-role / removed member / sibling business / null params / '
             'duplicate calls / replay / extreme input. P0 = SECURITY DEFINER + business_id param + '
             'no caller guard (real cross-tenant leak class). P1 = SECURITY DEFINER + no guard.')
    m.append('')
    m.append(f'Source: {len(runnable_files)} runnable migrations plus {len(archive_files)} archival-only applied payloads.')
    m.append('')
    m.append('| RPC | biz_id param | caller guard | grants | class | priority | source |')
    m.append('|---|---|---|---|---|---|---|')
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
        m.append(f"| {f['name']} | {'yes' if f['has_bizid'] else ''} | "
                 f"{'yes' if f['guarded'] else '**NO**'} | {', '.join(g) or 'default'} | {cls} | {pri} | {f['source_kind']} |")
    open('supabase/security/RPC_ATTACK_MATRIX.md', 'w').write('\n'.join(m) + '\n')

    print(f'runnable={len(runnable_files)} archived={len(archive_files)} scanned={len(funcs)} secdef={len(secdef)} flagged={len(flagged)} bizid_unguarded={len(bizid_unguarded)}')
    for f in sorted(flagged, key=lambda x: x['name'])[:40]:
        if f['flags'] != ['NO_SEARCH_PATH']:
            print(f"  {','.join(f['flags'])}: {f['name']}")



if __name__ == '__main__':
    main()
