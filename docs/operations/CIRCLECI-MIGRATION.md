# CircleCI migration and runner recovery

## Current state

- CircleCI configuration is provided at `.circleci/config.yml`.
- The initial CircleCI workflow runs the locked install, TypeScript type check, lint, unit tests, production compilation, and the security gates already wired into `npm run build`.
- The workflow deliberately does not deploy. Preview deployment requires the real Supabase publishable build values and a scoped Cloudflare token/account ID; those must be configured as protected CircleCI project environment variables before a deployment job is enabled.
- GitHub Actions remains enabled as a fallback. Do not disable or remove existing workflows until CircleCI has completed successful runs on pull requests and the repository owner approves the cutover.
- This repository's CircleCI project must be enabled/connected in CircleCI. Committing this file does not itself create that external project or grant CircleCI access.

## Enable the CircleCI project

1. Sign in to CircleCI using the GitHub identity that has access to `River-Ways/fabric`.
2. Add/enable the `River-Ways/fabric` project from the GitHub organization.
3. Confirm CircleCI is configured to build pull requests and branch pushes.
4. Confirm the default config path is `.circleci/config.yml`.
5. Push a commit or rerun the pipeline from CircleCI and verify the `validate` job completes.
6. Compare the CircleCI result against GitHub Actions on the same commit. Keep both systems active until they agree.

## Preview deployment prerequisites

Before adding or enabling a CircleCI preview deployment job, configure these project-level environment variables using the real values from the existing approved deployment environment:

- `VITE_SUPABASE_URL`
- `VITE_SUPABASE_ANON_KEY`
- `CLOUDFLARE_API_TOKEN` (scoped to the preview Worker only where possible)
- `CLOUDFLARE_ACCOUNT_ID`

The deployment job must run `npm run verify:deploy-env`, `npm run build`, and `npm run verify:cloudflare-build` before deploying with `wrangler.preview.jsonc` and the isolated `avenize-pr-<number>` Worker name. It must never use `wrangler.jsonc`, change production routes, or deploy the production Worker.

## GitHub Actions runner allocation

The repository's October 8, 2026 evidence documented an account-level Actions runner allocation failure: jobs were queued/failed before a runner was assigned (`runner_id=0`, zero steps). No source-code or workflow-YAML change can create an account-level GitHub-hosted runner.

For the current PR, GitHub's job API again reports `runner_id=0`, an empty runner name, and no steps for the preview job. The current repository metadata identifies the repository as public, so the historical private-repository 2,000-minute quota explanation must not be blindly assumed to explain today's queue. The current evidence establishes that no runner was allocated; it does not establish the present account-level cause. Check GitHub account/organization Actions policy and billing/usage, and use CircleCI after the project is enabled as the independent execution path.

## Cutover criteria

Do not disable GitHub Actions until all are true:

- CircleCI is connected and runs on pull requests and branch pushes.
- Type check, lint, unit tests, build, and security gates pass on the same exact commit in CircleCI.
- CircleCI preview deployment has passed with isolated preview credentials and the expected Worker name.
- Required status checks and branch protection have been deliberately migrated.
- The repository owner approves disabling the redundant GitHub workflows.

Production deployment, production route changes, migrations, and real payments are outside this migration and remain separately gated.
