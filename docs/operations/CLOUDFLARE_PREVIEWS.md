# Cloudflare pull-request previews

The PR preview Worker is a separate Worker named `avenize-pr-<number>`. It has no production routes. Its browser bundle must use an isolated Supabase preview project/branch, never the production project.

Configure these GitHub Actions repository or environment secrets before enabling preview deployments:

- `PREVIEW_SUPABASE_URL`: URL of the isolated Supabase preview project/branch.
- `PREVIEW_SUPABASE_ANON_KEY`: its public anon key.
- `CLOUDFLARE_API_TOKEN`: narrowly scoped token allowed to deploy and delete the preview Worker.
- `CLOUDFLARE_ACCOUNT_ID`: the Cloudflare account containing the preview Worker.

The workflow fails at deploy-environment preflight if the preview Supabase values are absent or invalid. Do not substitute production Supabase secrets. The Worker is internet-reachable on its `workers.dev` URL; do not put real customer data in its backing project.

Closing the PR deletes only its dedicated preview Worker.
