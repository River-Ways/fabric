#!/usr/bin/env python3
"""Migrate native browser dialogs and obvious UI literals to Avenize primitives/tokens."""
from pathlib import Path
import re
ROOT=Path(__file__).resolve().parent.parent
DIRS=[ROOT/'src/pages',ROOT/'src/components']
EXTENSIONS={'.tsx','.jsx','.ts','.js'}
DIALOG=re.compile(r'(?<![\w.])(window\.)?(alert|confirm|prompt)\s*\(')

def ensure_hook(text:str,path:Path)->str:
    if not DIALOG.search(text): return text
    import_path='./AvenizeDialog' if 'src/components/' in path.as_posix() else '../components/AvenizeDialog'
    if 'useAvenizeDialog' not in text:
        text=f"import {{ useAvenizeDialog }} from '{import_path}'\n"+text
    if 'const { alert: dialogAlert' not in text:
        patterns=[r'(export\s+default\s+function\s+[A-Z][A-Za-z0-9_]*\s*\([^)]*\)\s*\{)',r'(export\s+function\s+[A-Z][A-Za-z0-9_]*\s*\([^)]*\)\s*\{)',r'(function\s+[A-Z][A-Za-z0-9_]*\s*\([^)]*\)\s*\{)']
        for pattern in patterns:
            m=re.search(pattern,text)
            if m:
                text=text[:m.end()]+"\n  const { alert: dialogAlert, confirm: dialogConfirm, prompt: dialogPrompt } = useAvenizeDialog()"+text[m.end():]
                break
    return text

def replace_dialogs(text:str)->str:
    text=re.sub(r'(?<![\w.])window\.alert\s*\(','dialogAlert(',text)
    text=re.sub(r'(?<![\w.])alert\s*\(','dialogAlert(',text)
    text=re.sub(r'(?<![\w.])window\.confirm\s*\(','await dialogConfirm(',text)
    text=re.sub(r'(?<![\w.])confirm\s*\(','await dialogConfirm(',text)
    text=re.sub(r'(?<![\w.])window\.prompt\s*\(','await dialogPrompt(',text)
    text=re.sub(r'(?<![\w.])prompt\s*\(','await dialogPrompt(',text)
    return text

def make_async(text:str)->str:
    text=re.sub(r'(on(?:Click|Submit|Change|Delete|Remove|Add|Save|Confirm)\s*=\{)\(\)\s*=>',r'\1async () =>',text)
    text=re.sub(r'(on(?:Click|Submit|Change|Delete|Remove|Add|Save|Confirm)\s*=\{)\(\s*([^)]*)\s*\)\s*=>',r'\1async (\2) =>',text)
    return text

changed=0
for directory in DIRS:
    if not directory.exists(): continue
    for path in directory.rglob('*'):
        if not path.is_file() or path.suffix not in EXTENSIONS: continue
        original=path.read_text(encoding='utf-8',errors='ignore')
        if not DIALOG.search(original): continue
        updated=make_async(replace_dialogs(ensure_hook(original,path)))
        if updated!=original:
            path.write_text(updated,encoding='utf-8');changed+=1;print(path.relative_to(ROOT))
print(f'migration changed {changed} files')
