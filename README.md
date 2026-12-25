# Avenize — The Home of Human Progress

A global Business Operating System that connects people, customers, money and work so businesses can move forward with clarity.

## Features

### Core Modules
- **CRM** - Deals pipeline, contacts management
- **Tasks** - Task management with assignees and due dates
- **Projects** - Project tracking and milestones
- **Finance** - Invoices, payments, expense tracking
- **Inventory** - Product catalog, stock management
- **Accounting** - Double-entry bookkeeping, balance sheets
- **People** - Team management, invites, roles

### Communication
- **Chat** - Real-time team messaging with channels
- **Knowledge Base** - Internal wiki and documentation
- **Notifications** - Real-time in-app notifications

### Automation
- **Automations** - Visual workflow builder
- **Webhooks** - Event-driven integrations (17+ events)
- **API** - Full REST API with API keys

### Marketing & Sales
- **Social Media** - Post scheduling and branding
- **Email Campaigns** - Drip sequences and analytics
- **Customer Portal** - Client self-service portal

### Enterprise Features
- **SSO/SAML** - Okta, Azure AD, Google Workspace
- **2FA** - Two-factor authentication
- **Custom Branding** - White-label with colors and logo
- **Multi-language** - 10 languages including RTL
- **Audit Logging** - Complete activity tracking
- **PWA** - Installable as mobile app

## Stack
- Vite + React + TypeScript
- Tailwind CSS v4
- Supabase (Postgres + Row-Level Security, Auth)
- Vercel primary web deployment; Cloudflare Workers + Static Assets retained as a controlled fallback

## Setup

1. Use the repository's supported Node.js version from `.nvmrc`.
2. Install the locked dependency graph with `npm ci`.
3. Copy `.env.example` to `.env` and provide local development values. Use only a local/test Supabase project; never commit `.env` or paste secrets into issues or pull requests.
4. Apply migrations only to a disposable local/test database using the documented migration workflow. Do not point local setup at production.
5. Start the app with `npm run dev`.

## Verification

Run the checks appropriate to the change before opening or certifying a release candidate:

| Purpose | Command |
| --- | --- |
| TypeScript | `npm run typecheck` |
| Lint | `npm run lint` |
| Unit tests | `npm run test:unit` |
| Browser E2E | `npm run test:e2e` |
| UX and accessibility suite | `npm run test:ux` |
| Migration replay | `npm run verify:migrations` |
| Vercel configuration | `npm run verify:vercel-config` |
| Static security audit | `npm run avenize:security-audit` |
| Ads / acquisition readiness | `npm run avenize:ads-readiness` |

A passing local command is not production certification. Some release gates intentionally return a blocked/NO-GO result when live provider, DNS, payment, authentication or customer-journey evidence is missing. Do not convert a blocked result into a pass or bypass a failing security gate.

## Maintainer and release references

- [Deployment, Preview acceptance and release discipline](DEPLOY.md)
- [AI governance and human approval boundaries](docs/ai/AVENIZE_AI_GOVERNANCE.md)
- [International privacy and legal readiness ledger](docs/compliance/INTERNATIONAL-READINESS.md)
- [Turnstile and bot-protection configuration](docs/security/TURNSTILE_CONFIGURATION.md)
- [Cloudflare fallback operations](docs/operations/CLOUDFLARE_PRODUCTION.md)

Keep privileged credentials in protected provider environments, never in the repository or browser bundle. Keep Vercel on the Free plan until paying customers justify an upgrade. No production deployment, migration, DNS change, secret rotation or real payment is implied by running these checks.

## Deploying

See [DEPLOY.md](DEPLOY.md) for detailed instructions.

Normal production delivery uses the connected Vercel Git integration on `main`. The manual command below is only for an explicitly authorized production release:
```bash
npm run deploy
```

Cloudflare remains an explicit fallback: `npm run deploy:cloudflare`.

## Pages

| Module | URL | Description |
|--------|-----|-------------|
| Dashboard | `/` | Home screen |
| CRM | `/crm` | Deals & contacts |
| Chat | `/chat` | Team messaging |
| Tasks | `/tasks` | Task management |
| Calendar | `/calendar` | Events & meetings |
| Projects | `/projects` | Project tracking |
| Finance | `/finance` | Invoices & billing |
| Accounting | `/accounting` | Double-entry bookkeeping |
| Inventory | `/inventory` | Stock & products |
| People | `/people` | Team & invites |
| Knowledge | `/knowledge` | Docs & wiki |
| Automations | `/automations` | Workflow builder |
| Tickets | `/tickets` | Support desk |
| Campaigns | `/campaigns` | Email marketing |
| Reports | `/reports` | Analytics |
| Branding | `/branding` | Colors, logo, theme |
| Security | `/security` | 2FA, audit log |
| SSO | `/sso` | SAML/OIDC setup |
| API | `/api` | API keys, webhooks |
| Portal | `/portal` | Client access |

## Database

Authoritative Supabase migration chain with production verification and RLS coverage.

## License

Private - All rights reserved
