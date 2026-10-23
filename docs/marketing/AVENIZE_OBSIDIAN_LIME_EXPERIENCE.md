# Avenize marketing & product experience — Obsidian / Electric Lime
**Working implementation on a branch stacked on branding PR #607.**
Brand direction selected 23 October 2026. This document is a source-of-truth
copy and experience checklist, not a production readiness claim.

## Identity
- First-party Avenize symbol: four connected geometric parts, Electric Lime on
  Obsidian. Use the real `/logo.svg` or React `AvenizeMark`, never a standalone
  letter `A`, a connected-A redesign or old blue stacked mark.
- Obsidian `#0B0F0D`; Electric Lime `#D9F319`; Mist `#F5F5F0`.
- Typeface: self-hosted Hanken Grotesk Variable. Static public HTML copies the pinned Latin WOFF2 from the installed Fontsource package to `dist/fonts/` on build and uses a matching CSS `@font-face`; avoid a remote CDN. Bright lime belongs on dark
  hero/identity surfaces, not as small text on a white functional workspace.
- Reduce animated decoration when `prefers-reduced-motion: reduce`.

## Product position
**The Business Operating System.** One connected place for customers, money,
people and work. Visitors should understand that CRM, finance, people and
projects share business context without implying all teams have identical
access permissions.

Approved front-page headline: **Run your business. With everything connected.**
Supporting benefit: see what needs attention, understand the context and move
work forward. Don't imply Avenize has features that are only planned.

## Conversion journey
1. Landing hero explains what the product is, for whom and the principal
   connected business jobs. Primary CTA `/signup` creates a workspace,
   secondary `/features/crm` explains the platform.
2. Platform pages show specific jobs and link to next steps, not fabricated
   usage statistics. Shared public shell includes visible, keyboard-operable
   navigation and a close-of-page choice between `/signup` and platform tour.
3. Pricing `/pricing` must match live checkout/catalog **before any paid ad**.
   This marketing change does NOT certify, activate or alter pricing/payment.
4. Signup uses a first-party brand illustration rather than a remote stock
   photo. Keep attribution, sign-in options, MFA, permissions and form
   validation entirely intact.
5. In-product brand accents belong in chrome, selection state and first-party
   AI entry points. Keep work surfaces quiet, readable and customer-specific
   branding independent.

## Copy and evidence safeguards
- No invented testimonials, logos, customer counts, review ratings, security
  certifications, incident response SLAs or promises of assured outcomes.
- Don't call subscription activation successful without verified provider
  settlement and entitlement.
- Distinguish existing access controls from security audit certification.
- Do not claim the international checkout is enabled until verified live.
- Avoid forced popups that obscure mobile navigation or user tasks.
- Hanken and high contrast; minimum 44px tap targets for primary CTAs.

## Source files
- Homepage: `public/marketing/index.html`, `public/discovery.css`.
- Marketing identity: `public/marketing-experience.css`.
- Other public routes: `scripts/normalize-marketing-shells.mjs` writes
  `dist/**/index.html` during production build.
- React/product brand: `src/styles/avenize-marketing-experience.css`,
  `src/pages/Login.tsx`, `src/pages/Signup.tsx` and
  `src/components/MarketingFooter.tsx`.
- Regression guard: `npm run avenize:marketing:check`.

## Non-negotiable release gate
Marketing and branding improvements do not remove the separate release NO-GO.
Run build, typecheck, unit tests, static markup checks and mobile/browser
screenshots against the exact integrated head; preserve tenant overrides.
Do not merge or deploy on source-only evidence, and do not charge real
customers before approved production security/recovery/payment gates.
