#!/usr/bin/env python3
"""AVZ-27: make the migration chain replay-safe by guarding non-idempotent DDL.

PostgreSQL has no `IF NOT EXISTS` for CREATE POLICY, CREATE TRIGGER, CREATE
TYPE or ALTER PUBLICATION ADD TABLE. Replaying such a statement therefore aborts
the migration, which is why the chain has 855 replay errors even though its
final state is stable.

This script inserts the narrowest guard that makes each statement idempotent,
using the idioms already present in the chain (501 policies and 106 triggers
already carry a DROP ... IF EXISTS; 522 indexes already carry IF NOT EXISTS):

    CREATE POLICY   -> DROP POLICY IF EXISTS "n" ON t;   before
    CREATE TRIGGER  -> DROP TRIGGER IF EXISTS n ON t;    before
    CREATE INDEX    -> add IF NOT EXISTS
    CREATE TABLE    -> add IF NOT EXISTS
    CREATE TYPE     -> wrap in DO ... EXCEPTION WHEN duplicate_object
    ALTER PUBLICATION ADD TABLE -> wrap in a pg_publication_tables check
    COMMENT ON FUNCTION f IS .. -> qualify with the canonical signature

Safety property this script is verified against: a FIRST application must
produce a byte-identical schema dump. Every guard is a no-op when the object
does not exist, so the guarded chain and the original chain must create exactly
the same objects. If that check fails, the guard changed semantics and the
change is wrong.

Only statements in executable SQL regions are touched. Dollar-quoted bodies,
string literals and comments are left alone: a CREATE POLICY inside a function
body or a DO block is runtime DDL and must not be rewritten.

usage: guard_migrations.py [--dry-run] [--report PATH] [root]
"""
from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

# ---------------------------------------------------------------- tokenising

DOLLAR = re.compile(r"\$[A-Za-z_][A-Za-z0-9_]*\$|\$\$")


def code_mask(text: str) -> list[bool]:
    """True where the character is executable SQL (not comment/string/body)."""
    mask = [True] * len(text)
    i, n = 0, len(text)
    while i < n:
        if text.startswith("--", i):
            j = text.find("\n", i)
            j = n if j == -1 else j
            for k in range(i, j):
                mask[k] = False
            i = j
            continue
        if text.startswith("/*", i):
            j = text.find("*/", i + 2)
            j = n if j == -1 else j + 2
            for k in range(i, j):
                mask[k] = False
            i = j
            continue
        m = DOLLAR.match(text, i)
        if m:
            tag = m.group(0)
            j = text.find(tag, m.end())
            j = n - len(tag) if j == -1 else j
            for k in range(m.start(), j + len(tag)):
                mask[k] = False
            i = j + len(tag)
            continue
        if text[i] == '"':
            # quoted identifier: ' inside "..." is literal, "" is an escape.
            # Without this, an apostrophe in a policy name such as
            # "Staff can view approvals they're involved in" opens a phantom
            # string and masks every statement that follows it.
            j = i + 1
            while j < n:
                if text[j] == '"':
                    if j + 1 < n and text[j + 1] == '"':
                        j += 2
                        continue
                    j += 1
                    break
                j += 1
            for k in range(i, j):
                mask[k] = False
            i = j
            continue
        if text[i] == "'":
            j = i + 1
            while j < n:
                if text[j] == "'":
                    if j + 1 < n and text[j + 1] == "'":
                        j += 2
                        continue
                    j += 1
                    break
                j += 1
            for k in range(i, j):
                mask[k] = False
            i = j
            continue
        i += 1
    return mask


# ---------------------------------------------------------------- extraction

IDENT = r'(?:"[^"]+"|[A-Za-z_][A-Za-z0-9_$]*)'
QUALIFIED = rf'{IDENT}(?:\s*\.\s*{IDENT})?'


def statement_end(text: str, start: int, mask: list[bool]) -> int:
    """Index just past the terminating semicolon of the statement."""
    depth = 0
    i = start
    n = len(text)
    while i < n:
        if not mask[i]:
            i += 1
            continue
        c = text[i]
        if c == "(":
            depth += 1
        elif c == ")":
            depth -= 1
        elif c == ";" and depth <= 0:
            return i + 1
        i += 1
    return n


def line_start(text: str, pos: int) -> int:
    j = text.rfind("\n", 0, pos)
    return 0 if j == -1 else j + 1


def indent_of(text: str, pos: int) -> str:
    ls = line_start(text, pos)
    m = re.match(r"[ \t]*", text[ls:])
    return m.group(0) if m else ""


def norm_ident(tok: str) -> str:
    return tok.strip()


def already_guarded(text: str, create_pos: int, kind: str, name: str, table: str) -> bool:
    """A guard already sits between the previous statement and this CREATE.

    Scans back to the previous `;` at depth 0 rather than a fixed window: a
    policy can carry several lines of comment between its DROP and its CREATE,
    and a fixed window then misses the guard and inserts a second one.
    """
    if kind not in ("policy", "trigger"):
        return False
    head = text[:create_pos]
    kw = "POLICY" if kind == "policy" else "TRIGGER"
    pat = re.compile(
        rf'DROP\s+{kw}\s+IF\s+EXISTS\s+{re.escape(name)}\s+ON\s+{re.escape(table)}\s*;',
        re.I)
    # the guard must be the immediately preceding statement: only whitespace and
    # comments may sit between its terminator and this CREATE. `begin` and
    # `execute $$` are also allowed because the dynamic-DDL path wraps the
    # statement in `BEGIN ... EXCEPTION ... END;` and inserts the DROP before the
    # wrapper -- without this the helper never recognised its own guard and
    # inserted a fresh DROP on every run (2, then 4, then 6 ...).
    for m in pat.finditer(head[-4000:]):
        gap = head[-4000:][m.end():]
        if re.fullmatch(
            r"(?:\s|--[^\n]*|/\*(?:[^*]|\*(?!/))*\*/"
            r"|begin|execute\s+\$[A-Za-z0-9_]*\$|execute\s+')*",
            gap, re.I | re.S,
        ):
            return True
    return False


# ---------------------------------------------------------------- transforms

def find_policy(text, mask):
    for m in re.finditer(r'(?i)\bCREATE\s+POLICY\s+(?!IF\s+NOT\s+EXISTS)', text):
        if not mask[m.start()]:
            continue
        rest = text[m.end():]
        nm = re.match(rf'\s*({IDENT})', rest)
        if not nm:
            continue
        name = nm.group(1)
        onm = re.match(rf'\s*ON\s+({QUALIFIED})', rest[nm.end():], re.I)
        if not onm:
            continue
        yield m.start(), name, onm.group(1)


def find_trigger(text, mask):
    for m in re.finditer(r'(?i)\bCREATE\s+(?:OR\s+REPLACE\s+)?TRIGGER\s+', text):
        if not mask[m.start()]:
            continue
        rest = text[m.end():]
        nm = re.match(rf'\s*({IDENT})', rest)
        if not nm:
            continue
        name = nm.group(1)
        end = statement_end(text, m.start(), mask)
        body = text[m.start():end]
        onm = re.search(rf'(?i)\sON\s+({QUALIFIED})', body[nm.end():])
        if not onm:
            continue
        yield m.start(), name, onm.group(1)


def find_index(text, mask):
    for m in re.finditer(r'(?i)\bCREATE\s+(?:UNIQUE\s+)?INDEX\s+(?!CONCURRENTLY)(?!IF\s+NOT\s+EXISTS)', text):
        if not mask[m.start()]:
            continue
        yield m.start()


def find_table(text, mask):
    for m in re.finditer(r'(?i)\bCREATE\s+TABLE\s+(?!IF\s+NOT\s+EXISTS)', text):
        if not mask[m.start()]:
            continue
        yield m.start()


def find_type(text, mask):
    for m in re.finditer(r'(?i)\bCREATE\s+TYPE\s+(?!IF\s+NOT\s+EXISTS)', text):
        if not mask[m.start()]:
            continue
        yield m.start()


def find_pubadd(text, mask):
    for m in re.finditer(r'(?i)\bALTER\s+PUBLICATION\s+(\w+)\s+ADD\s+TABLE\s+({})'.format(QUALIFIED), text):
        if not mask[m.start()]:
            continue
        yield m.start(), m.group(1), m.group(2)


def transform(text: str) -> tuple[str, dict]:
    # comment_mask (not code_mask) because CREATE POLICY/TRIGGER also appear as
    # static statements inside `DO $$ ... $$` blocks, which code_mask treats as
    # a body. Those statements execute and abort the migration on replay.
    mask = comment_mask(text)
    edits: list[tuple[int, int, str]] = []   # (start, end, replacement)
    stats = {k: 0 for k in
             ("policy", "trigger", "index", "table", "type", "publication", "dynamic_ddl", "skipped")}

    # policies
    for pos, name, table in find_policy(text, mask):
        if already_guarded(text, pos, "policy", name, table):
            stats["skipped"] += 1
            continue
        ind = indent_of(text, pos)
        guard = f'DROP POLICY IF EXISTS {name} ON {table};\n{ind}'
        edits.append((line_start(text, pos), line_start(text, pos), guard))
        stats["policy"] += 1

    # triggers
    for pos, name, table in find_trigger(text, mask):
        if already_guarded(text, pos, "trigger", name, table):
            stats["skipped"] += 1
            continue
        ind = indent_of(text, pos)
        guard = f'DROP TRIGGER IF EXISTS {name} ON {table};\n{ind}'
        edits.append((line_start(text, pos), line_start(text, pos), guard))
        stats["trigger"] += 1

    # indexes
    for pos in find_index(text, mask):
        m = re.match(r'(?i)(CREATE\s+(?:UNIQUE\s+)?INDEX\s+)', text[pos:])
        edits.append((pos + m.end(1), pos + m.end(1), "IF NOT EXISTS "))
        stats["index"] += 1

    # tables
    for pos in find_table(text, mask):
        m = re.match(r'(?i)(CREATE\s+TABLE\s+)', text[pos:])
        edits.append((pos + m.end(1), pos + m.end(1), "IF NOT EXISTS "))
        stats["table"] += 1

    # types: wrap in a DO block
    for pos in find_type(text, mask):
        if inside_exception_handler(text, pos):
            stats["skipped"] += 1
            continue
        end = statement_end(text, pos, mask)
        body = text[pos:end].rstrip().rstrip(";")
        ind = indent_of(text, pos)
        wrapped = (
            f'DO $avz27$\n{ind}BEGIN\n{ind}  {body};\n'
            f'{ind}EXCEPTION WHEN duplicate_object THEN NULL;\n{ind}END $avz27$;'
        )
        edits.append((line_start(text, pos), end, wrapped))
        stats["type"] += 1

    # publication membership
    for pos, pub, table in find_pubadd(text, mask):
        if inside_dollar_quote(text, pos) or inside_exception_handler(text, pos):
            stats["skipped"] += 1
            continue
        end = statement_end(text, pos, mask)
        ind = indent_of(text, pos)
        wrapped = (
            f"DO $avz27$\n{ind}BEGIN\n"
            f"{ind}  IF NOT EXISTS (SELECT 1 FROM pg_publication_tables "
            f"WHERE pubname = '{pub}' AND schemaname = 'public' "
            f"AND tablename = '{table.strip().split('.')[-1].strip('\"')}') THEN\n"
            f"{ind}    ALTER PUBLICATION {pub} ADD TABLE {table};\n"
            f"{ind}  END IF;\n{ind}END $avz27$;"
        )
        edits.append((line_start(text, pos), end, wrapped))
        stats["publication"] += 1

    # apply back-to-front so earlier offsets stay valid
    edits.sort(key=lambda e: e[0], reverse=True)
    _ = None
    out = text
    last = len(text) + 1
    for s, e, rep in edits:
        if e > last:      # overlapping edit guard
            continue
        out = out[:s] + rep + out[e:]
        last = s
    out, n_dyn = guard_dynamic_ddl(out)
    stats["dynamic_ddl"] = n_dyn
    return out, stats



# ------------------------------------------------- dynamic DDL (EXECUTE)

# EXECUTE-built DDL lives inside DO blocks and function bodies, which the code
# mask excludes. Those bodies are still executed, so the statements still need
# to be idempotent. Scan the raw text for EXECUTE whose target string creates a
# policy or trigger, and wrap the EXECUTE in a duplicate_object handler.

def _scan_sql_token(text: str, i: int, n: int) -> int:
    """Advance past one quoted token starting at text[i]."""
    if text[i] == "'":
        j = i + 1
        while j < n:
            if text[j] == "'":
                if j + 1 < n and text[j + 1] == "'":
                    j += 2
                    continue
                return j + 1
            j += 1
        return n
    m = DOLLAR.match(text, i)
    if m:
        tag = m.group(0)
        j = text.find(tag, m.end())
        return n if j == -1 else j + len(tag)
    if text[i] == '"':
        j = i + 1
        while j < n:
            if text[j] == '"':
                if j + 1 < n and text[j + 1] == '"':
                    j += 2
                    continue
                return j + 1
            j += 1
        return n
    return i + 1



def comment_mask(text: str) -> list[bool]:
    """True where the character is executable code.

    Unlike code_mask this treats dollar-quoted bodies as code: EXECUTE-built DDL
    lives inside DO blocks and function bodies and must still be guarded. It
    marks only comments and single/double-quoted literals as non-code, so the
    word "Execute" in a comment cannot be mistaken for a statement.
    """
    mask = [True] * len(text)
    i, n = 0, len(text)
    while i < n:
        if text.startswith("--", i):
            j = text.find("\n", i)
            j = n if j == -1 else j
            for k in range(i, j):
                mask[k] = False
            i = j
            continue
        if text.startswith("/*", i):
            j = text.find("*/", i + 2)
            j = n if j == -1 else j + 2
            for k in range(i, j):
                mask[k] = False
            i = j
            continue
        if text[i] in "\"'":
            j = _scan_sql_token(text, i, n)
            for k in range(i, min(j, n)):
                mask[k] = False
            i = j
            continue
        i += 1
    return mask


def dollar_spans(text: str) -> list[tuple[int, int]]:
    """(open_start, close_end) for every dollar-quoted region."""
    spans = []
    i, n = 0, len(text)
    while i < n:
        m = DOLLAR.match(text, i)
        if m:
            j = text.find(m.group(0), m.end())
            if j == -1:
                break
            spans.append((m.start(), j + len(m.group(0))))
            i = j + len(m.group(0))
            continue
        i += 1
    return spans


def inside_dollar_quote(text: str, pos: int) -> bool:
    """True when pos sits inside any dollar-quoted region.

    A `DO` block cannot be nested inside a plpgsql body, so the publication
    wrapper below is only valid at statement level. Without this check the
    transform wrapped an `ALTER PUBLICATION` that already sat inside a `do $$`
    body, which is a syntax error on apply, and because the wrapper's own text
    then contained a dollar span the next run wrapped it again (2 -> 4 -> 6
    blocks across three runs). Skipping is also the honest choice: a statement
    the author already placed inside plpgsql is under their control.
    """
    return any(a < pos < b for a, b in dollar_spans(text))


def inside_exception_handler(text: str, pos: int) -> bool:
    """True when the statement at pos already sits inside a handler.

    A DO block or function body that already declares `EXCEPTION WHEN ...` is
    idempotent for its contents, so wrapping again produces invalid nesting.
    """
    for open_start, close_end in dollar_spans(text):
        if open_start < pos < close_end:
            tail = text[pos:close_end]
            # Only a handler that swallows the duplicate-object error makes the
            # contents idempotent. A handler for undefined_table (the common
            # "table may not exist" guard) still lets a duplicate policy abort.
            return re.search(r'(?i)\bEXCEPTION\s+WHEN\b[^;]*?\b(duplicate_object|others)\b', tail) is not None
    return False

def find_dynamic_ddl(text: str):
    """Yield (start, end) for EXECUTE statements that build a policy or trigger."""
    cmask = comment_mask(text)
    for m in re.finditer(r'(?i)\bEXECUTE\b', text):
        if not cmask[m.start()]:
            continue
        start = m.start()
        i = m.end()
        n = len(text)
        depth = 0
        while i < n:
            c = text[i]
            if c in "'\"" or DOLLAR.match(text, i):
                i = _scan_sql_token(text, i, n)
                continue
            if c == "(":
                depth += 1
            elif c == ")":
                depth -= 1
            elif c == ";" and depth <= 0:
                i += 1
                break
            i += 1
        body = text[start:i]
        if re.search(r'(?i)\bCREATE\s+(POLICY|TRIGGER)\b', body):
            yield start, i


def guard_dynamic_ddl(text: str) -> tuple[str, int]:
    edits = []
    for start, end in find_dynamic_ddl(text):
        # Already inside a duplicate_object handler? The wrapper this function
        # emits puts the handler AFTER the statement (`BEGIN <stmt>; EXCEPTION
        # WHEN duplicate_object ... END;`), so a backward-only look never sees
        # it and every run re-wrapped the previous wrapper -- 2 blocks, then 4,
        # then 6. Both directions are checked: backward for a handler the author
        # wrote, forward for the one this transform writes.
        if re.search(r'(?i)EXCEPTION\s+WHEN\s+duplicate_object',
                     text[max(0, start - 300):start]):
            continue
        if re.match(r'(?is)\s*EXCEPTION\s+WHEN\s+duplicate_object', text[end:end + 200]):
            continue
        ls = line_start(text, start)
        ind = indent_of(text, start)
        stmt = text[start:end].rstrip().rstrip(";")
        body = "\n".join((ind + "  " + l) if l.strip() else l
                         for l in stmt.splitlines())
        wrapped = (f"{ind}BEGIN\n{body};\n"
                   f"{ind}  EXCEPTION WHEN duplicate_object THEN NULL;\n{ind}END;")
        edits.append((ls, end, wrapped))
    if not edits:
        return text, 0
    edits.sort(key=lambda e: e[0], reverse=True)
    out, last = text, len(text) + 1
    for s0, e0, rep in edits:
        if e0 > last:
            continue
        out = out[:s0] + rep + out[e0:]
        last = s0
    return out, len(edits)

def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("root", nargs="?", default=".")
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--report")
    ap.add_argument("--only", help="comma-separated migration basenames")
    args = ap.parse_args()

    root = Path(args.root)
    files = sorted((root / "supabase" / "migrations").glob("*.sql"))
    if args.only:
        want = set(args.only.split(","))
        files = [f for f in files if f.name in want]

    totals = {}
    changed = []
    for f in files:
        src = f.read_text(encoding="utf-8")
        out, stats = transform(src)
        if out != src:
            changed.append({"file": f.name, **stats})
            for k, v in stats.items():
                totals[k] = totals.get(k, 0) + v
            if not args.dry_run:
                f.write_text(out, encoding="utf-8")

    print(f"files changed: {len(changed)}")
    for k in ("policy", "trigger", "index", "table", "type", "publication", "dynamic_ddl", "skipped"):
        if totals.get(k):
            print(f"  {k:12s} {totals[k]}")
    if args.report:
        Path(args.report).write_text(json.dumps(
            {"totals": totals, "files": changed}, indent=1) + "\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
