#!/usr/bin/env node

// Vercel ignoreCommand contract: exit 0 = skip deployment, exit 1 = build.
// Only release branches and main are deployment candidates. Feature branches
// remain verified by GitHub CI/PR checks without generating deployment storage.
const ref = process.env.VERCEL_GIT_COMMIT_REF || process.env.GITHUB_REF_NAME || ''
const deployable = ref === 'main' || /^release\//.test(ref) || /^hotfix\//.test(ref)
process.exit(deployable ? 1 : 0)
