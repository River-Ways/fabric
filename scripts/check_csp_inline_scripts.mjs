#!/usr/bin/env node
import { readdir, readFile } from 'node:fs/promises'
import { resolve, relative } from 'node:path'

const root = process.cwd()
const files = [resolve(root, 'index.html')]

async function walk(directory) {
  let entries
  try {
    entries = await readdir(directory, { withFileTypes: true })
  } catch (error) {
    if (error.code === 'ENOENT') return
    throw error
  }
  for (const entry of entries) {
    const path = resolve(directory, entry.name)
    if (entry.isDirectory()) await walk(path)
    else if (entry.isFile() && entry.name.toLowerCase().endsWith('.html')) files.push(path)
  }
}

await walk(resolve(root, 'public'))
const issues = []

for (const path of [...new Set(files)]) {
  let html
  try {
    html = await readFile(path, 'utf8')
  } catch (error) {
    if (error.code === 'ENOENT') continue
    throw error
  }
  const name = relative(root, path)
  const scripts = [...html.matchAll(/<script\b([^>]*)>([\s\S]*?)<\/script\s*>/gi)]
  for (const match of scripts) {
    const attributes = match[1]
    const body = match[2].trim()
    if (!body || /\bsrc\s*=/i.test(attributes)) continue
    const type = attributes.match(/\btype\s*=\s*["']?([^\s"'/>]+)/i)?.[1]?.toLowerCase() ?? ''
    if (type === 'application/ld+json' || type === 'application/json') continue
    issues.push(`${name}: executable inline <script> (type=${type || 'default'})`)
  }
  if (/<style\b[^>]*>[\s\S]*?\S[\s\S]*?<\/style\s*>/i.test(html)) {
    issues.push(`${name}: inline <style> block is incompatible with the strict style-src policy`)
  }
  if (/\son[a-z]+\s*=/i.test(html)) {
    issues.push(`${name}: inline event handler attribute is incompatible with script-src-attr 'none'`)
  }
  if (/(?:href|src)\s*=\s*["']\s*javascript:/i.test(html)) {
    issues.push(`${name}: javascript: URL is incompatible with the strict script policy`)
  }
}

if (issues.length) {
  for (const issue of issues) console.error('FAIL: ' + issue)
  console.error(`CSP static HTML checks: ${issues.length} failure(s).`)
  process.exit(1)
}
console.log(`PASS: scanned ${new Set(files).size} HTML paths; no executable inline scripts, inline style blocks, event handlers or javascript: URLs.`)
