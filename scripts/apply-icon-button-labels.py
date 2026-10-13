"""Give every icon-only button an accessible name.

Most icon-only controls are unambiguous (X = close, Trash2 = delete, Chevron
= previous/next, ...). For those the label is derived from the icon. A small
number are genuinely ambiguous per control (a star rating, a like reaction, a
view toggle), so those controls are listed explicitly.

The icon glyph's meaning is preserved in the English aria-label so a screen
reader announces the same intent a sighted user reads from the icon.

Usage:
    python3 scripts/apply-icon-button-labels.py --check   # report only
    python3 scripts/apply-icon-button-labels.py --write    # apply
"""
import argparse
import pathlib
import re
import sys

# Icon -> default accessible name.
ICON_LABELS = {
    'X': 'Close',
    'Trash2': 'Delete',
    'Copy': 'Copy',
    'Edit2': 'Edit',
    'Edit3': 'Edit',
    'Plus': 'Add',
    'ChevronLeft': 'Previous',
    'ChevronRight': 'Next',
    'ChevronDown': 'Expand',
    'ArrowLeft': 'Back',
    'ArrowRight': 'Next',
    'List': 'List view',
    'Grid': 'Grid view',
    'Check': 'Confirm',
    'CheckCircle2': 'Mark complete',
    'Smile': 'Add reaction',
    'Mail': 'Send email',
    'MessageSquare': 'Message',
    'Book': 'Read',
    'Eye': 'View',
    'Star': 'Set rating',
}

# (file, icon, occurrence-index among that icon in the file) -> explicit label.
OVERRIDES = {
    ('src/pages/Appraisals.tsx', 'Star'): 'Set rating',
    ('src/pages/Properties.tsx', 'Grid'): 'Grid view',
    ('src/pages/Properties.tsx', 'List'): 'List view',
    ('src/pages/DocumentsHub.tsx', 'Grid'): 'Grid view',
    ('src/pages/DocumentsHub.tsx', 'List'): 'List view',
}

BTN_RE = re.compile(r'<button\b')
ICON_INNER_RE = re.compile(r'^<([A-Za-z][\w.]*)\b[^>]*/>$', re.S)
NAMED_RE = re.compile(r'\baria-label\b|\baria-labelledby\b|\btitle=')


def open_tag_end(text: str, start: int) -> int:
    i, depth, quote = start, 0, None
    while i < len(text):
        ch = text[i]
        if quote:
            if ch == quote:
                quote = None
        elif ch in '"\'':
            quote = ch
        elif ch == '{':
            depth += 1
        elif ch == '}':
            depth -= 1
        elif ch == '>' and depth == 0:
            return i
        i += 1
    return -1


def collect(text: str):
    """Yield (insert_index, icon, line) for every icon-only unnamed button."""
    for m in BTN_RE.finditer(text):
        end = open_tag_end(text, m.start())
        if end < 0:
            continue
        opening = text[m.start():end]
        if NAMED_RE.search(opening):
            continue
        inner_end = text.find('</button>', end + 1)
        if inner_end < 0:
            continue
        inner = text[end + 1:inner_end].strip()
        icon = ICON_INNER_RE.match(inner)
        if icon:
            line = text.count('\n', 0, m.start()) + 1
            yield end, icon.group(1), line


def apply(text: str, path: str):
    inserts, unknown = [], []
    for end, icon, line in collect(text):
        label = OVERRIDES.get((path, icon)) or ICON_LABELS.get(icon)
        if not label:
            unknown.append((line, icon))
            continue
        inserts.append((end, label))
    for end, label in sorted(inserts, reverse=True):
        text = text[:end] + f' aria-label="{label}"' + text[end:]
    return text, len(inserts), unknown


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument('--write', action='store_true')
    args = ap.parse_args()

    total, unknown_all = 0, []
    for path in sorted(pathlib.Path('src').rglob('*.tsx')):
        rel = str(path)
        text = path.read_text(encoding='utf-8')
        updated, count, unknown = apply(text, rel)
        unknown_all += [(rel, l, i) for l, i in unknown]
        if count and args.write:
            path.write_text(updated, encoding='utf-8')
        total += count
    verb = 'labelled' if args.write else 'would label'
    print(f'{verb} {total} icon-only buttons')
    for rel, line, icon in unknown_all:
        print(f'  UNKNOWN {rel}:{line}: <{icon}> needs a manual label')
    if unknown_all and args.write:
        sys.exit(1)


if __name__ == '__main__':
    main()
