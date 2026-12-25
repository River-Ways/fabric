#!/usr/bin/env python3
"""Avenize brand constitution v4 gate: app + public runtime."""
from __future__ import annotations
import json, re, sys
from pathlib import Path
ROOT=Path(__file__).resolve().parent.parent
def read(path): return (ROOT/path).read_text(encoding="utf-8",errors="ignore")
def main():
 failures=[]
 try: package=json.loads(read("package.json")); vercel=json.loads(read("vercel.json"))
 except Exception as exc: print(f"ERROR: required config unreadable: {exc}"); return 1
 main_ts=read("src/main.tsx"); brand=read("src/styles/avenize-brand-final.css"); base_brand=read("src/styles/avenize-brand.css"); visual=read("src/styles/avenize-visual-system.css"); app_brand=read("src/styles/app-brand-overrides.css"); index=read("index.html"); public_css=read("public/discovery.css")
 expected={"@fontsource-variable/fraunces":"5.3.0","@fontsource-variable/plus-jakarta-sans":"5.3.0","@fontsource-variable/jetbrains-mono":"5.3.0"}
 for dep,version in expected.items():
  if package.get("dependencies",{}).get(dep)!=version: failures.append(f"{dep} must be pinned to {version}")
  if dep not in main_ts: failures.append(f"src/main.tsx must import {dep}")
 if "--av-primary:var(--av-brand-forest)" not in base_brand: failures.append("active base brand tokens must use forest as primary")
 if "--av-primary: #12372A;" not in app_brand: failures.append("authenticated app overrides must use forest primary")
 if "'Fraunces Variable'" not in visual or "'JetBrains Mono Variable'" not in visual: failures.append("active visual-system tokens must use approved display and mono fonts")
 for token in ("#12372A","#F5F1E6","#101614","#55615C","#0F7A55","#D9A21B"):
  if token.lower() not in brand.lower(): failures.append(f"canonical brand CSS missing {token}")
 for family in ("Fraunces Variable","Plus Jakarta Sans Variable","JetBrains Mono Variable"):
  if family not in brand: failures.append(f"canonical brand CSS missing {family}")
  if family not in public_css: failures.append(f"public/discovery.css missing {family}")
 if "The Avenue for Business" not in index: failures.append("index.html must expose The Avenue for Business")
 if "The Business Operating System" not in index: failures.append("index.html must retain the product category")
 shipped=[ROOT/"src/main.tsx",ROOT/"src/index.css"]+list((ROOT/"src").rglob("*.css"))+list((ROOT/"src").rglob("*.tsx"))+list((ROOT/"src").rglob("*.ts"))+list((ROOT/"public").rglob("*.html"))+list((ROOT/"public").rglob("*.css"))
 public_pages=list((ROOT/"public").rglob("*.html"))
 for page in public_pages:
  content=page.read_text(encoding="utf-8",errors="ignore")
  if "discovery.css" not in content: failures.append(f"public page does not load the shared brand stylesheet: {page.relative_to(ROOT)}")
  if "fonts.googleapis.com" in content or "fonts.gstatic.com" in content: failures.append(f"public page references an external font CDN: {page.relative_to(ROOT)}")
 retired=re.compile(r"(?i)(?:font(?:-family|Family)?\s*:[^;}\n]*(?:Hanken|Inter|Geist|Google Sans)|@fontsource-variable/(?:hanken-grotesk|inter|geist))")
 for path in shipped:
  source=path.read_text(encoding="utf-8",errors="ignore")
  if retired.search(source): failures.append(f"retired font reference in {path.relative_to(ROOT)}")
  if re.search(r"#[0-9a-fA-F]{9,}",source): failures.append(f"malformed hex colour token in {path.relative_to(ROOT)}")
  if re.search(r"(?i)(?:--av-brand-navy|--av-mark-navy|#0B1F44|#155BB4|#086CFF|#0ED7FF)",source): failures.append(f"retired brand colour token in {path.relative_to(ROOT)}")
  if "fonts.googleapis.com" in source or "fonts.gstatic.com" in source: failures.append(f"external font CDN reference in {path.relative_to(ROOT)}")
 for name in ("plus-jakarta-sans-latin-wght-normal.woff2","fraunces-latin-wght-normal.woff2","jetbrains-mono-latin-wght-normal.woff2","PLUS-JAKARTA-SANS-OFL.txt","FRAUNCES-OFL.txt","JETBRAINS-MONO-OFL.txt"):
  asset=ROOT/"public/fonts"/name
  if not asset.exists(): failures.append(f"missing self-hosted font/license asset: public/fonts/{name}")
  elif asset.stat().st_size < 1024: failures.append(f"font/license asset is unexpectedly small: public/fonts/{name}")
 for name in ("PLUS-JAKARTA-SANS-OFL.txt","FRAUNCES-OFL.txt","JETBRAINS-MONO-OFL.txt"):
  asset=ROOT/"public/fonts"/name
  if asset.exists() and "SIL OPEN FONT LICENSE" not in asset.read_text(encoding="utf-8",errors="ignore").upper():
   failures.append(f"font licence is not verified as SIL OFL: public/fonts/{name}")
 if vercel.get("git",{}).get("deploymentEnabled") is not False: failures.append("Vercel Git deployments must remain disabled")
 if vercel.get("github",{}).get("autoAlias") is not False: failures.append("Vercel autoAlias must remain disabled")
 if package.get("scripts",{}).get("deploy")!="npm run deploy:cloudflare": failures.append("deploy script must target Cloudflare")
 print("=== Avenize Brand Constitution v4 ==="); print("brand: forest / parchment / obsidian / slate / emerald / solar gold"); print("type: Fraunces / Plus Jakarta Sans / JetBrains Mono"); print(f"runtime files scanned: {len(shipped)}")
 if failures:
  print("\nBRAND CONSTITUTION VIOLATIONS:")
  for item in sorted(set(failures)): print(f"  FAIL: {item}")
  return 1
 print("PASS: all app and public brand checks passed."); return 0
if __name__=="__main__": sys.exit(main())
