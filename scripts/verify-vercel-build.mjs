#!/usr/bin/env node
/**
 * Verify the built Vercel artifact before a Preview is accepted.
 * This is a read-only check of dist; it never contacts production services.
 */
import { readdir, readFile, stat } from 'node:fs/promises';
import path from 'node:path';

const root = path.resolve('dist');
const fail = (message) => {
  console.error('Vercel build verification failed: ' + message);
  process.exitCode = 1;
};

try {
  const rootStat = await stat(root);
  if (!rootStat.isDirectory()) throw new Error('dist is not a directory');
} catch {
  fail('dist/ is missing; run the production build first');
  process.exit(1);
}

let html = '';
try {
  html = await readFile(path.join(root, 'index.html'), 'utf8');
} catch {
  fail('dist/index.html is missing');
  process.exit(1);
}

async function walk(dir) {
  const entries = await readdir(dir, { withFileTypes: true });
  const result = [];
  for (const entry of entries) {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) result.push(...await walk(full));
    else if (entry.isFile()) result.push(full);
  }
  return result;
}

const files = await walk(root);
const htmlFiles = files.filter((file) => file.endsWith('.html'));
const jsFiles = files.filter((file) => /\\.(?:js|mjs)$/i.test(file));
const htmlText = (await Promise.all(htmlFiles.map((file) => readFile(file, 'utf8')))).join('\\n');
const jsText = (await Promise.all(jsFiles.map((file) => readFile(file, 'utf8')))).join('\\n');
const combined = htmlText + '\\n' + jsText;

if (!/id=["']root["']/.test(html)) fail('dist/index.html is missing the application root');
if (!/<script[^>]+src=["'][^"']+\\.js/.test(html)) fail('dist/index.html is missing its built JavaScript entry point');

const required = [
  ['canonical host', 'https://avenize.com'],
  ['approved homepage hero', 'Your business is connected.'],
  ['homepage supporting copy', 'Now make it clear.'],
  ['relationship map section', 'relationship-map'],
  ['insight section', 'insight-title'],
  ['pricing entry point', '/pricing'],
  ['signup entry point', '/signup'],
];
for (const [label, marker] of required) {
  if (!combined.includes(marker)) fail('built HTML/JavaScript is missing the ' + label);
}

const assetsDir = path.join(root, 'assets') + path.sep;
const assets = files.filter((file) => file.startsWith(assetsDir));
if (!assets.some((file) => file.endsWith('.css'))) fail('no built CSS asset found');
if (!assets.some((file) => file.endsWith('.js'))) fail('no built JavaScript asset found');

const forbidden = [
  /placeholder\\.supabase\\.co/i,
  new RegExp(['sb', '_secret_'].join('') + '[A-Za-z0-9_-]{12,}'),
  /SUPABASE_SERVICE_ROLE_KEY/,
];
for (const file of files.filter((item) => /\\.(?:html|js|mjs)$/i.test(item))) {
  const content = await readFile(file, 'utf8');
  for (const pattern of forbidden) {
    if (pattern.test(content)) {
      fail('forbidden placeholder or privileged Supabase credential marker in ' + path.relative(root, file));
    }
  }
}

if (process.exitCode) process.exit(process.exitCode);
console.log('Vercel build verification passed: ' + files.length + ' files, marketing entry points and client bundle checks verified.');
