# Free GitHub Actions certification path

Avenize is intentionally avoiding paid GitHub-hosted Actions usage before ads/revenue.

## Why this exists

The private repository has exhausted its included GitHub-hosted Actions minutes. The account also has a $0 Actions budget with usage stopping enabled. Do not add a payment method or increase the Actions budget solely to unblock Avenize pre-ads certification.

This lane runs on an Avenize-owned self-hosted runner and therefore does not consume GitHub-hosted runner minutes.

## One-time runner setup

On a trusted machine that can remain available during certification:

1. Open Repository → Settings → Actions → Runners.
2. Select New self-hosted runner.
3. Select the machine OS and architecture.
4. Install the GitHub Actions runner using GitHub's generated commands.
5. Add the custom runner label avenize-free.
6. Keep the runner online while certification is being executed.

Do not use this runner for workflows triggered by untrusted fork pull requests. The free certification workflow is intentionally workflow_dispatch only.

## Run

After the runner is online:

1. Open Actions → Avenize Free Self-Hosted Certification.
2. Select Run workflow.
3. Run it against main.
4. Confirm the job reaches AVENIZE FREE SELF-HOSTED RUNNER: PASS.

## Important

A self-hosted runner is free in GitHub-hosted-minute terms, but the machine itself uses whatever electricity/network resources it normally requires. No new paid GitHub service is required.

This is a certification lane, not permission to blindly move every production workflow to self-hosted execution. Security-sensitive workflows should remain isolated and manual unless their trust model has been reviewed.
