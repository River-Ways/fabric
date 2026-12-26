# Vercel candidate deployment boundary

Avenize's intended long-term deployment platform is Vercel. The current production serving path remains the existing Cloudflare Worker while the Vercel candidate is independently validated.

## Current safety boundary

- Automatic Vercel Git deployments remain disabled in `vercel.json`.
- The ignore hook continues to skip automatic Git deployments.
- Controlled/manual Vercel Preview deployments are allowed for validation.
- Preview builds must use the isolated `avenize-staging` Supabase project.
- Do not promote a Vercel deployment, assign production aliases, change DNS, or disable the Cloudflare Worker until the candidate passes its release gates and the user explicitly approves the cutover.
- The `npm run deploy` command remains on the current Cloudflare path during this transition.

## Vercel configuration

`vercel.json` intentionally contains only supported Vercel configuration keys. Explanatory text belongs in this document, not in a non-standard `//` property that can make the Vercel deployment API reject the project configuration.

## Candidate validation

A Preview candidate must prove:
1. A successful Vercel build on the intended branch and commit.
2. The preview bundle uses the staging Supabase URL and publishable key, never Production secrets.
3. The app loads and the signup/onboarding path works against staging.
4. Security headers, CSP, redirects, caching, and consent-gated analytics are independently verified on the Vercel Preview.
5. No production alias, DNS, or live Worker changes occur during Preview validation.
