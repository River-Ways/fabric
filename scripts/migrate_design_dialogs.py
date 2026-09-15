from pathlib import Path
import re
ROOT=Path(__file__).resolve().parent.parent
DIALOG=re.compile(r'(?<![\w.])(window\.)?(alert|confirm|prompt)\s*\(')
DIRS=[ROOT/'src/pages',ROOT/'src/components']
EXTENSIONS={'.tsx','.jsx','.ts','.js'}
def ensure_hook(text,path):
    if not DIALOG.search(text): return text
    import_path='./AvenizeDialog' if 'src/components/' in path.as_posix() else '../components/AvenizeDialog'
    if 'useAvenizeDialog' not in text: text=f"import {{ useAvenizeDialog }} from '{import_path}'\n"+text
    if 'const { alert: dialogAlert' not in text:
        for pattern in [r'(export\s+default\s+function\s+[A-Z][A-Za-z0-9_]*\s*\([^)]*\)\s*\{)',r'(export\s+function\s+[A-Z][A-Za-z0-9_]*\s*\([^)]*\)\s*\{)',r'(function\s+[A-Z][A-Za-z0-9_]*\s*\([^)]*\)\s*\{)']:
            m=re.search(pattern,text)
            if m:
                text=text[:m.end()]+"\n  const { alert: dialogAlert, confirm: dialogConfirm, prompt: dialogPrompt } = useAvenizeDialog()"+text[m.end():];break
    return text
def replace_dialogs(text):
    text=re.sub(r'(?<![\w.])window\.alert\s*\(','dialogAlert(',text);text=re.sub(r'(?<![\w.])alert\s*\(','dialogAlert(',text);text=re.sub(r'(?<![\w.])window\.confirm\s*\(','await dialogConfirm(',text);text=re.sub(r'(?<![\w.])confirm\s*\(','await dialogConfirm(',text);text=re.sub(r'(?<![\w.])window\.prompt\s*\(','await dialogPrompt(',text);return re.sub(r'(?<![\w.])prompt\s*\(','await dialogPrompt(',text)
def make_async(text):
    text=re.sub(r'(on(?:Click|Submit|Change|Delete|Remove|Add|Save|Confirm)\s*=\{)\(\)\s*=>',r'\1async () =>',text)
    return re.sub(r'(on(?:Click|Submit|Change|Delete|Remove|Add|Save|Confirm)\s*=\{)\(\s*([^)]*)\s*\)\s*=>',r'\1async (\2) =>',text)
changed=0
for directory in DIRS:
  if not directory.exists(): continue
  for path in directory.rglob('*'):
    if path.is_file() and path.suffix in EXTENSIONS:
      old=path.read_text(encoding='utf-8',errors='ignore')
      if DIALOG.search(old):
        new=make_async(replace_dialogs(ensure_hook(old,path)))
        if new!=old:path.write_text(new,encoding='utf-8');changed+=1
print(f'migrated {changed} files')
