#!/usr/bin/env node
console.error("Direct production deployment is disabled. Use .github/workflows/cloudflare-production.yml from main and enter PROMOTE after release review.");
process.exitCode = 1;
