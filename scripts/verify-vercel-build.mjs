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

const required = [
  ['canonical host', 'https://avenize.com'],
  ['approved homepage hero', 'Your business is connected.'],
  ['relationship map section', 'id="relationship-map"'],
  ['insight section', 'id="insight-title"'],
  ['pricing entry point', 'href="/pricing"'],
  ['signup entry point', 'href="/signup"'],
];
for (const [label, marker] of required) {
  if (!html.includes(marker)) fail('dist/index.html is missing the ' + label);
}

async function walk(dir) {
  const entries = await readdir(dir, { withFileTypes: true });
  const files = [];
  for (const entry of entries) {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) files.push(...await walk(full));
    else if (entry.isFile()) files.push(full);
  }
  return files;
}

const files = await walk(root);
const assetsDir = path.join(root, 'assets') + path.sep;
const assets = files.filter((file) => file.startsWith(assetsDir));
if (!assets.some((file) => file.endsWith('.css'))) fail('no built CSS asset found');
if (!assets.some((file) => file.endsWith('.js'))) fail('no built JavaScript asset found');

const forbidden = [
  /placeholder\.supabase\.co/i,
  /sb_secret_[A-Za-z0-9_-]{12,}/,
  /SUPABASE_SERVICE_ROLE_KEY/,
];
for (const file of files.filter((item) => /\.(?:html|js|mjs)$/i.test(item))) {
  const content = await readFile(file, 'utf8');
  for (const pattern of forbidden) {
    if (pattern.test(content)) {
      fail('forbidden placeholder or privileged Supabase credential marker in ' + path.relative(root, file));
    }
  }
}

if (process.exitCode) process.exit(process.exitCode);
console.log('Vercel build verification passed: ' + files.length + ' files, marketing entry points and client bundle checks verified.');
