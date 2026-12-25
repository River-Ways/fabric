#!/usr/bin/env node
import { spawnSync } from 'node:child_process';

const ref = process.env.GITHUB_REF ?? '';
const confirmation = process.env.CLOUDFLARE_PRODUCTION_CONFIRM ?? '';
if (ref !== 'refs/heads/main' || confirmation !== 'PROMOTE') {
  console.error('Cloudflare production deploy blocked. Use the manual GitHub Actions workflow from main and enter PROMOTE.');
  process.exit(1);
}

const commands = [
  ['npm', ['run', 'build']],
  ['npm', ['run', 'verify:cloudflare-build']],
  ['npm', ['run', 'verify:cloudflare-config']],
  ['npx', ['--yes', 'wrangler@4.133.0', 'deploy', '--config', 'wrangler.jsonc']],
];

for (const [command, args] of commands) {
  const result = spawnSync(command, args, { stdio: 'inherit', env: process.env, shell: process.platform === 'win32' });
  if (result.error) {
    console.error(result.error.message);
    process.exit(1);
  }
  if (result.status !== 0) process.exit(result.status ?? 1);
}
