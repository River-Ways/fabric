#!/usr/bin/env node
import fs from 'node:fs'
import path from 'node:path'

const root = process.cwd()
const registryPath = path.join(root, 'src/lib/languageRegistry.ts')
const localePath = path.join(root, 'src/lib/LocaleContext.tsx')
const registry = fs.readFileSync(registryPath, 'utf8')
const locale = fs.readFileSync(localePath, 'utf8')
const entries = [...registry.matchAll(/^\s*\['([^']+)'[^\n]+\]\s*,?$/gm)].map((m) => m[1])
const live = [...registry.matchAll(/^\s*\['([^']+)'[^\n]*'live'/gm)].map((m) => m[1])
const targetMatch = registry.match(/GLOBAL_LANGUAGE_TARGET\s*=\s*(\d+)/)
const target = targetMatch ? Number(targetMatch[1]) : 0
const keysBlock = locale.match(/export const TRANSLATION_KEYS[^[]*\[([\s\S]*?)\]\n\nconst translations/)
const keys = keysBlock ? [...keysBlock[1].matchAll(/'([^']+)'/g)].map((m) => m[1]) : []
const missingCatalogs = []
const incomplete = []
for (const code of live) {
  const safe = code.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')
  const block = locale.match(new RegExp('(?:^|\\n)  ' + safe + ': \\{([\\s\\S]*?)\\n  \\},', 'm'))
  if (!block) { missingCatalogs.push(code); continue }
  const present = new Set([...block[1].matchAll(/^\s*([A-Za-z][A-Za-z0-9_]*)\s*:/gm)].map((m) => m[1]))
  const missing = keys.filter((key) => !present.has(key))
  if (missing.length) incomplete.push({ code, missing })
}
const errors = []
if (entries.length !== target) errors.push('registry has ' + entries.length + ' entries; expected ' + target)
if (new Set(entries).size !== entries.length) errors.push('registry contains duplicate language codes')
if (missingCatalogs.length) errors.push('missing live catalogs: ' + missingCatalogs.join(', '))
if (incomplete.length) for (const item of incomplete) errors.push(item.code + ': missing ' + item.missing.join(', '))
console.log(JSON.stringify({ target, registry: entries.length, live, translationKeys: keys.length, missingCatalogs, incomplete }, null, 2))
if (errors.length) { console.error('Localization gate failed:'); for (const error of errors) console.error(' - ' + error); process.exit(1) }
console.log('Localization catalog gate passed.')
