# Deploying Avenize

## Production deployment standard

Avenize production deployment is gated by the repository CI and production control-plane workflows. A Vercel build alone is not a production-readiness signal.

The authoritative flow is:

1. Push/merge the approved code to `main`.
2. CI validates typecheck, tests, schema/contract checks, migrations, Edge Functions, design and build gates.
3. The Avenize Control Plane validates the production contract.
4. A successful Control Plane push on `main` triggers the production deployment workflow.
5. The deployment workflow verifies the live production contract and real production journeys after deployment.

---

## Prerequisites

1. **GitHub Repository** - Code is pushed to GitHub
2. **Supabase Project** - Production backend is provisioned and contract-verified
3. **Vercel Project** - Production hosting is connected to the repository

---

## Step 1: Environment configuration

The production workflow hydrates its verification environment from the Vercel production configuration. Browser-safe Supabase values belong in `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY`; privileged secrets must remain server-side/Edge-only.

Do not place secrets in source control or chat.

---

## Step 2: Database and backend

Database migrations are authoritative in `supabase/migrations/` and are validated by CI and the production contract gate. Do not manually replay an old migration subset against production.

For a live repair, create a new forward migration, apply it to the production Supabase project, verify the resulting object/data state, then commit the same migration to `main`.

---

## Step 3: Deployment

Normal production deployment:

```bash
git push origin main
```

The repository workflows handle the gated Vercel production deployment.

For an intentional manual emergency deployment, use the repository's Vercel deployment tooling only after the production contract and real-journey gates have been satisfied.

---

## Step 4: Production verification

A deployment is not considered complete until all of the following are evidenced:

- [ ] Exact approved Git SHA is running in production
- [ ] Production contract verification passes
- [ ] Real production E2E journey passes
- [ ] Unified live certification passes
- [ ] Authentication/onboarding works
- [ ] Tenant isolation is verified
- [ ] Core business workflows work
- [ ] Reporting/intelligence works against live business data
- [ ] Payments and subscription entitlements work
- [ ] Email/notifications work
- [ ] Branding and responsive UI are verified
- [ ] Vercel runtime errors are reviewed

The standard remains **CODE ≠ LOCAL ≠ LIVE ≠ REAL JOURNEY** until these layers agree.

---

## Custom Domain

Production domains are managed in Vercel. Verify the canonical application domain after each production deployment and confirm SSL/routing are healthy.

---

## Troubleshooting

### Build fails
- Inspect the GitHub CI job first.
- Reproduce `npm run typecheck`, `npm run lint`, `npm run test:unit`, and `npm run build` locally where appropriate.

### Production contract fails
- Inspect the contract verifier output.
- Compare live Supabase objects against the committed migration/contract state.
- Repair with a new forward migration; do not edit history to hide drift.

### Runtime errors
- Check Vercel runtime errors for the active production deployment.
- Check Supabase Edge Function and database health.
- Fix the underlying cause, then redeploy and rerun the full production gate.

### Release discipline
- Never promote an older deployment simply because it is `READY`.
- Production must point to the exact SHA that passed the current release gates.
