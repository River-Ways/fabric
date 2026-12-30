# Avenize

**Your business, in clear view.**

Avenize is a connected business workspace designed to help owners and teams see what is happening across customers, money, people and everyday work—and understand what needs attention next.

## Product areas

The application brings related business work into one operating model, including:

- Customer relationships, leads, opportunities and sales workflows
- Tasks, projects, approvals, meetings and team coordination
- Finance, invoices, payments and cash visibility
- People, roles and organisational responsibilities
- Inventory, purchasing and operational records
- Reporting, business insights and workflow automation

Exact module availability, permissions, subscription limits, payment methods and integrations are controlled by the current product configuration and subscription terms. Do not treat this repository overview as a commercial feature or pricing commitment.

## Technology

- **Frontend:** React, Vite and TypeScript
- **Backend:** Supabase (Postgres, Auth, Row-Level Security, Edge Functions and Storage)
- **Hosting target:** Vercel
- **Edge/DNS:** Cloudflare DNS and security services; the existing Cloudflare Worker remains the current production-serving path and rollback option until an independently verified Vercel production cutover is explicitly approved.
- **Payments:** Paystack and Paddle integration paths
- **Email:** Resend
- **Mobile shell:** Capacitor

## Local development

1. Install dependencies: `npm ci`
2. Copy `.env.example` to a local `.env` and provide the required non-production Supabase configuration.
3. Apply migrations only to an approved development/test project.
4. Start the application: `npm run dev`

Never place production credentials, service-role keys, customer data or private test credentials in source control.

## Deployment

See [DEPLOY.md](DEPLOY.md) for the release policy and required evidence.

- `npm run deploy` creates a **Vercel Preview** by default.
- `npm run verify:vercel-preview` checks the Preview's marketing root, app routes, payment returns, security headers, asset caching and unknown-route 404 behavior.
- `npm run deploy:cloudflare` is an explicit legacy Worker maintenance/rollback command; it is not the default target.
- Vercel Production promotion is manual and guarded. It requires an approved release, independent evidence, the `main` branch and a non-CI operator invocation. A Preview deployment is not a Production release.
- Do not change DNS, disable the current Cloudflare Worker or promote Production as part of routine Preview validation.

## Route inventory and public sitemap

The public marketing sitemap and the authenticated application route inventory are separate contracts. Internal `/app` routes, platform administration and token-scoped customer routes must not be exposed through the public marketing sitemap. The AST-backed application route inventory is maintained alongside the route-access map and CI contract.

## Database

The authoritative migration chain is `supabase/migrations/`. Production schema changes require a new forward migration, exact migration verification and an independently reviewed production contract. Never replay an old migration subset or edit migration history to hide drift.

## License

Private — all rights reserved.
