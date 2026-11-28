# Avenize experience resource adaptation

Status: implementation in progress  
Scope: product-wide visual and interaction consistency  
Authority: Avenize design constitution, UI constitution registry, existing Supabase/RLS and Cloudflare architecture

## Principles

- Adapt techniques and source patterns; do not copy unrelated product branding or import entire templates.
- Keep one canonical stylesheet entry point: `src/styles/avenize.css`.
- Keep shared primitives owned by the UI constitution registry. Do not introduce parallel buttons, cards, overlays, toasts, skeletons, or command surfaces.
- Use Avenize's Obsidian + Electric Lime direction, Hanken Grotesk, editorial hierarchy, accessible contrast, restrained motion, and responsive layouts.
- Preserve existing route logic, business data, Supabase persistence, tenant scoping, role checks, RLS, consent, payment and release controls.
- Verify every implementation against the actual rendered experience and existing gates. A source change is not a certification.

## Resource-to-capability map

| Reference | Patterns to inspect/adapt | Avenize targets | Adoption rule |
|---|---|---|---|
| Shadcn Dashboard | React/Vite dashboard composition, form and table patterns, theme handling | Shell, CRM, Finance, People, Projects | Reuse only compatible primitives; Avenize owns tokens and behaviour |
| Kiranism Dashboard Starter | Workspace navigation, information architecture, responsive admin layouts | Workspace switcher, navigation, administration | Adapt layout patterns; do not import Next.js/Clerk assumptions |
| dashboardcn | KPI, chart, funnel, ranked-list and table compositions | Executive Cockpit, Sales, Finance, Reports | Use real business data; no decorative or fabricated metrics |
| Motion Primitives | Small React interaction patterns | Feedback, cards, transitions, onboarding | Add only where it clarifies state or action |
| GSAP / ScrollTrigger | Scroll-linked storytelling and staged reveals | Marketing and product introduction | Keep out of dense operational workflows |
| Wizard's Agency | CSS composition, typography, responsive grids, scroll motion | Marketing site | Study architecture; verify licence and commercial-use terms |
| scrolltide.co | Scroll and 3D interaction references | Marketing/product storytelling | Reference only until each technique is performance-tested |
| scrollshaders.com | Shader and atmospheric visual effects | Marketing hero or optional product surfaces | Do not put heavy effects in core workflows |
| footer.design / cta.gallery | Footer and conversion patterns | Public site, signup entry points | Preserve legal, consent and accessibility requirements |
| styles.refero.design / Vantaui | Visual and component references | Shared component refinements | Rebuild within canonical Avenize primitives |
| Remotion / Motion Canvas / Motion | Motion engineering patterns | Product demos, micro-interactions, marketing | Respect reduced motion and bundle/performance budgets |

## App-wide coverage map

| Surface | Target experience |
|---|---|
| Public website | Clear positioning, product proof, responsive navigation, useful CTA hierarchy, legal/trust footer |
| Sign in / sign up / recovery | Consistent visual frame, legible forms, accessible validation, MFA/passkey/OAuth states, clear next steps |
| Onboarding | Role-aware setup, progress, workspace context, invitation and first-value paths |
| Global shell | Workspace identity, navigation hierarchy, search/command palette, notifications, account controls, mobile navigation |
| CRM / Sales | Overview, pipeline, deals, contacts, activity and forecast only from supported data |
| Projects / Tasks / Calendar | Clear work queues, ownership, deadlines, timelines and empty/error/loading states |
| Finance / Accounting | Reconciliation-friendly tables, cash-flow clarity, transaction state and auditable actions |
| People / HR | Role-aware employee journeys, attendance, leave, recruitment and performance |
| Inventory / Procurement / Operations | Stock, vendors, purchase workflows, approvals and status clarity |
| Support / Tickets / Portal | Customer context, ticket status, response and self-service paths |
| Reports / Intelligence / Sarah | Traceable metrics, source context, useful recommendations and explicit uncertainty |
| Settings / Security / Billing | Discoverable settings, permissions, plan state, consent and security feedback |

## Implemented in this change

- Added `src/styles/experience-resource-adaptations.css`.
- Routed it through the canonical `src/styles/avenize.css` entry point.
- Applied an Obsidian workspace shell with Electric Lime action accents and a darker accessible primary colour for controls that retain white text.
- Standardised authenticated shell chrome: sidebar, active navigation, desktop search header, Ask Avenize action, and mobile navigation.
- Improved consistent focus, form-control and touch interaction feedback across authenticated modules.
- Unified sign-in and sign-up framing with responsive layouts, consistent form sizing and visible focus states.
- Added reduced-motion handling scoped to the authenticated and authentication surfaces.

No third-party CSS, component implementation, external asset, dependency, authentication logic, route, database schema, payment, consent or production configuration was changed.

## Verification required

1. Run brand and UI constitution gates; confirm the stylesheet is reachable through the canonical entry point.
2. Run lint, typecheck, unit tests, UI contract and production build on the exact commit.
3. Inspect desktop and mobile screenshots for sign-in, sign-up, shell navigation, CRM, Finance, Projects, People and Reports.
4. Run keyboard and screen-reader checks, contrast checks, and reduced-motion checks.
5. Confirm authentication, MFA, OAuth, workspace switching, role visibility, tenant boundaries and real-data rendering are unchanged.
6. Record failures and evidence by commit SHA. Do not merge or deploy until the release and Ads Gate approvals are satisfied.

## Deferred source adoption

External repositories and libraries are references, not approved dependencies. Before copying code or adding a dependency, record the exact repository, revision, licence, attribution obligations, dependency footprint, maintenance status, accessibility quality and compatibility with React 19, Vite 8, Tailwind 4 and Avenize's existing primitives.
