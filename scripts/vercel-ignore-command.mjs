#!/usr/bin/env node

// Vercel is a Preview-only validation lane until a separately approved
// production cutover. The production branch must never auto-deploy or alias.
//
// Vercel ignoreCommand contract: exit 0 = skip; exit 1 = continue deployment.
const branch = (process.env.VERCEL_GIT_COMMIT_REF ?? "").trim();

if (!branch) {
  console.log("Skipping Vercel deployment: Git branch context is missing.");
  process.exit(0);
}

if (branch === "main") {
  console.log("Skipping Vercel production deployment: main remains disabled pending explicit cutover approval.");
  process.exit(0);
}

console.log(`Allowing isolated Vercel Preview deployment for branch: ${branch}`);
process.exit(1);
