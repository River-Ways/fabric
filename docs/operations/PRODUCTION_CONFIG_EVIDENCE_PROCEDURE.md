# Production configuration evidence procedure — R-01, R-02, R-03

Purpose: capture the evidence only an operator with Cloudflare access can
produce. Nothing here changes production. Every step is read-only.

Record each answer in the table at the end. Do not paste secret **values** —
presence, name and scope only.

## R-02 — do the production build variables reach `vite build`?

1. Cloudflare dashboard -> Workers & Pages -> `avenize` -> Settings -> Build.
2. Open **Variables and Secrets**. This is the list used by Workers Builds.
3. For `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY` record:
   - present? (yes/no)
   - type (plain text / secret)
   - environment scope (Production / Preview / both)
4. Confirm the **build command** contains `npm run build` (the only path that
   runs `vite build`), and that no separate build-time variable store is used.
5. Compare with the failing preview build, which reported both as unset.

Decision rule:

| Finding | Meaning |
|---|---|
| Either variable absent from Production | Fully explains the incident. Add it, redeploy through the sanctioned path. |
| Both present in Production | The build receives them and something downstream discards them. Stop and escalate to a build-argument investigation; do not redeploy. |

## R-03 — deployment authority inventory

For each row, record what is active and what can write to the production host.

| Mechanism | Where to look | Record |
|---|---|---|
| Workers Builds (Git) | `avenize` -> Settings -> Build -> "Connect to Git" | connected? branch? auto-deploy on push? build command |
| Preview builds | same page, "Preview" section | enabled? which branches |
| Direct `wrangler deploy` | local CI credentials / operator machines | who holds `CLOUDFLARE_API_TOKEN` |
| Dashboard "Deploy" button | `avenize` -> Deployments | manual deploys present in history? |
| GitHub Actions `cloudflare-production.yml` | repo -> Actions | last run, commit, result |
| Vercel | `vercel.json` has `git.deploymentEnabled: false` | confirm no active Vercel production alias |

Also capture, from `avenize` -> Deployments: the **version ID**, **source
commit SHA** and **timestamp** of the deployment currently serving production.

## R-01 — what is live

Read-only, no credentials needed for the first two:

```
curl -sSI https://avenize.com/            | head -20
curl -sSI https://app.avenize.com/        | head -20
```

Then, in a browser with a network tab open:

1. Load `https://app.avenize.com/login`.
2. Filter requests to `supabase.co` and record the hostname contacted.
3. Attempt a sign-in with a known account.

| Observation | Meaning |
|---|---|
| Requests go to `placeholder.supabase.co` | The served bundle is unconfigured — matches the incident |
| Requests go to the project host but auth fails with a config error | Variables present but wrong |
| Sign-in succeeds | R-01 resolved; proceed to Customer One checks |

## Recording

| ID | Question | Answer | Evidence (screenshot path / run id) |
|---|---|---|---|
| R-02 | `VITE_SUPABASE_URL` present on Production? | | |
| R-02 | `VITE_SUPABASE_ANON_KEY` present on Production? | | |
| R-02 | Build command is `npm run build`? | | |
| R-03 | Workers Builds connected to Git? | | |
| R-03 | Auto-deploy on push enabled? Which branch? | | |
| R-03 | Any other publisher active? | | |
| R-03 | Live deployment version ID / commit SHA | | |
| R-01 | Host contacted at sign-in | | |
| R-01 | Sign-in result | | |

## Boundaries

- Read-only. Do not change variables, disconnect Git, roll back or redeploy
  while recording — the sequence is decided after the evidence is reviewed.
- Never paste a variable value. Presence and scope only.
- If any step needs a permission you do not have, record "not accessible"
  rather than "disabled".
