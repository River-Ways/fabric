#!/usr/bin/env python3
"""One-time migration of remaining UI literals and native dialogs.

Scoped to rendered pages/components. The resulting source uses Avenize semantic
style tokens and the canonical in-app dialog provider.
"""
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parent.parent
DIRS = [ROOT / 'src/pages', ROOT / 'src/components']
EXTENSIONS = {'.tsx', '.jsx', '.ts', '.js'}
STYLE_CONTEXT = re.compile(r'(?:className|class|style|color|backgroundColor|borderColor|fill|stroke|boxShadow|outlineColor)\s*(?:=|:)')
LITERAL = re.compile(r'#[0-9a-fA-F]{3,8}\b|(?:rgb|rgba|hsl|hsla)\s*\([^)]*\)')
DIALOG = re.compile(r'(?<![\w.])(window\.)?(alert|confirm|prompt)\s*\(')


def token_for_literal(line: str) -> str:
    lower = line.lower()
    if 'background' in lower or 'bg-' in lower:
        if any(x in line.lower() for x in ('#4285f4', '#2563eb', '#6366f1', '#0891b2')):
            return '--av-primary'
        return '--av-surface'
    if 'border' in lower or 'outline' in lower:
        return '--av-border'
    if 'fill' in lower or 'stroke' in lower:
        return '--av-text'
    if 'shadow' in lower:
        return '--av-shadow-sm'
    # Explicit white/near-black literals map to chrome/surface tokens; all
    # other UI literals use the semantic text token unless clearly branded.
    if re.search(r'#(?:fff|ffffff|f8f9fa|f1f3f4|e8eaed|eef5ff|f8fafc|cbd5e1)\b', lower):
        return '--av-surface'
    if re.search(r'#(?:111111|202124|1e293b|5f6368|9aa0a6|999)\b', lower):
        return '--av-text'
    if re.search(r'#(?:34a853|157342)\b', lower):
        return '--av-success'
    if re.search(r'#(?:ea4335|a63a2f|fdecea)\b', lower):
        return '--av-danger'
    if re.search(r'#(?:fbbc05|b45309|845400)\b', lower):
        return '--av-warning'
    return '--av-primary'


def replace_literals(text: str) -> str:
    out = []
    for line in text.splitlines(keepends=True):
        if STYLE_CONTEXT.search(line) and LITERAL.search(line):
            token = token_for_literal(line)
            line = LITERAL.sub(f"var({token})", line)
        out.append(line)
    return ''.join(out)


def ensure_dialog_hook(text: str, path: Path) -> str:
    if not DIALOG.search(text):
        return text
    if 'useAvenizeDialog' not in text:
        import_path = './AvenizeDialog' if 'src/components/' in path.as_posix() else '../components/AvenizeDialog'
        lines = text.splitlines(keepends=True)
        insert_at = 0
        while insert_at < len(lines) and (lines[insert_at].startswith('import ') or not lines[insert_at].strip()):
            insert_at += 1
        lines.insert(insert_at, f"import {{ useAvenizeDialog }} from '{import_path}'\n")
        text = ''.join(lines)
    # Prefer the default component function so the hook is legal and available
    # to nested handlers in that component.
    patterns = [
        r'(export\s+default\s+function\s+[A-Z][A-Za-z0-9_]*\s*\([^)]*\)\s*\{)',
        r'(export\s+function\s+[A-Z][A-Za-z0-9_]*\s*\([^)]*\)\s*\{)',
        r'(function\s+[A-Z][A-Za-z0-9_]*\s*\([^)]*\)\s*\{)',
    ]
    if 'const { alert: dialogAlert' not in text:
        for pattern in patterns:
            match = re.search(pattern, text)
            if match:
                hook = "\n  const { alert: dialogAlert, confirm: dialogConfirm, prompt: dialogPrompt } = useAvenizeDialog()"
                text = text[:match.end()] + hook + text[match.end():]
                break
    return text


def replace_dialogs(text: str) -> str:
    # Replace native dialog calls with the canonical in-app provider. Confirm
    # and prompt are awaited to preserve their original control-flow semantics.
    text = re.sub(r'(?<![\w.])window\.alert\s*\(', 'dialogAlert(', text)
    text = re.sub(r'(?<![\w.])alert\s*\(', 'dialogAlert(', text)
    text = re.sub(r'(?<![\w.])window\.confirm\s*\(', 'await dialogConfirm(', text)
    text = re.sub(r'(?<![\w.])confirm\s*\(', 'await dialogConfirm(', text)
    text = re.sub(r'(?<![\w.])window\.prompt\s*\(', 'await dialogPrompt(', text)
    text = re.sub(r'(?<![\w.])prompt\s*\(', 'await dialogPrompt(', text)
    return text


def make_common_handlers_async(text: str) -> str:
    # Most native dialog calls live in async actions already. For common inline
    # JSX event handlers, make the handler async when an awaited dialog is used.
    text = re.sub(r'(on(?:Click|Submit|Change|Delete|Remove|Add|Save|Confirm)\s*=\{)\(\)\s*=>', r'\1async () =>', text)
    text = re.sub(r'(on(?:Click|Submit|Change|Delete|Remove|Add|Save|Confirm)\s*=\{)\(\s*([^)]*)\s*\)\s*=>', r'\1async (\2) =>', text)
    return text


def main() -> None:
    changed = 0
    for directory in DIRS:
        if not directory.exists():
            continue
        for path in directory.rglob('*'):
            if not path.is_file() or path.suffix not in EXTENSIONS:
                continue
            original = path.read_text(encoding='utf-8', errors='ignore')
            if not DIALOG.search(original) and not any(STYLE_CONTEXT.search(line) and LITERAL.search(line) for line in original.splitlines()):
                continue
            updated = replace_literals(original)
            updated = ensure_dialog_hook(updated, path)
            updated = replace_dialogs(updated)
            updated = make_common_handlers_async(updated)
            if updated != original:
                path.write_text(updated, encoding='utf-8')
                changed += 1
                print(path.relative_to(ROOT))
    print(f'migration changed {changed} files')


if __name__ == '__main__':
    main()
