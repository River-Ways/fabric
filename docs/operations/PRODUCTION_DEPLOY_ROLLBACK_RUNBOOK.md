# Production deploy and rollback runbook

Commands verified against `wrangler@4.133.0` (`rollback --help`, `versions --help`),
not written from memory. Nothing here is authorised to run yet.

## The uncomfortable fact about rollback

Rollback restores a **previous version**. Production has served a placeholder
build since before 2026-10-08, so the previous version is very likely broken too.
**Rollback is a safety net for a new deploy, not a route to a healthy system.**
Recovery is a forward deploy of a correctly configured build. Record this before
anyone reaches for rollback during an incident and expects it to fix things.

## 0. Preconditions (all must be true)

| Precondition | How to confirm |
|---|---|
| Production Supabase URL and publishable key are known | Operator supplies them through a secure channel, not chat |
| The candidate has been reviewed | Review verdicts recorded against its hashes |
| Deploy is explicitly authorised | Written approval naming the commit |
| Current version captured | `wrangler versions list` output saved to the incident log |
| Window agreed | No other deploy in flight (`concurrency` group is `avenize-cloudflare-production`) |

## 1. Capture the pre-deploy state (do this before anything else)

```
npx --yes wrangler@4.133.0 versions list --name avenize
```

Record the **current version ID** and its timestamp. Without this, rollback has
no target. Also record the live artifact identity:

```
bash scripts/verify-production-artifact.sh https://app.avenize.com
```

Expect `ARTIFACT BROKEN` today. That is the baseline you are replacing.

## 2. Deploy

```
export VITE_SUPABASE_URL=...        # operator-supplied, never committed
export VITE_SUPABASE_ANON_KEY=...   # publishable key only; service role never ships
export CLOUDFLARE_API_TOKEN=...
export CLOUDFLARE_ACCOUNT_ID=...
bash scripts/deploy-production.sh
```

The wrapper, in order: environment preflight (fails closed) -> build (fails
closed on missing or placeholder configuration) -> artifact verification ->
config verification -> digest -> `wrangler deploy` -> digest re-check.

Evidence to capture: the two digest lines (verified and published). They must be
identical.

## 3. Verify the deployment

```
bash scripts/verify-production-artifact.sh https://app.avenize.com   # expect ARTIFACT OK
bash scripts/verify-production-auth.sh     https://app.avenize.com   # expect AUTH ACCEPTANCE OK
```

Then, and only then, the human journey: sign-up, sign-in, sign-out, session
restore after reload, password recovery. A 200 from the shell is not evidence.

## 4. Roll back when (and only when)

- the artifact verifier reports a placeholder after deploy;
- authentication fails against the intended project;
- sign-up or recovery is broken for real users;
- the deployed version is not the version that passed review.

Do not roll back for cosmetic or non-authentication defects; that is a forward
fix, and every rollback is itself a production change.

## 5. Rollback procedure

```
npx --yes wrangler@4.133.0 versions list --name avenize
npx --yes wrangler@4.133.0 rollback <version-id> \
  --name avenize \
  --message "restore <version-id>: <reason>" \
  -y
```

`--message` is required by policy, not by wrangler: it is the only record of why
the rollback happened.

If the target version predates the fix, the system returns to **broken**. In that
case rollback buys time, not health, and the forward deploy remains the fix.

## 6. Verify after rollback

```
bash scripts/verify-production-artifact.sh https://app.avenize.com
```

If it still reports `ARTIFACT OK`, the rollback did not take effect (the previous
version was also good, or the deployment did not propagate). If it reports
`ARTIFACT BROKEN`, the rollback worked and the system is back to its prior,
broken state. Neither outcome is "recovered".

## 7. Never

- Deploy without capturing the current version ID first.
- Use a service-role key in any build variable.
- Roll back to "the last version" without checking what it contained.
- Treat a green deploy job as proof that authentication works.
- Deploy from a branch other than the reviewed commit.
