# Avenize Experience Acceleration → Ads Gate Execution Contract

**Date:** 2026-11-28  
**Target:** `akinsify00511-cpu/fabric`  
**Base snapshot:** `fix/certification-powershell-shell` at `60b13bc5624d9f75e501f084c6d98389cdab790b`  
**Work branch:** `work/ads-gate-experience-acceleration-20261128`  
**Status:** Active implementation contract; no production deployment or merge authorization.

## Mission

Unify the current Avenize brand refresh, UX constitution, motion/interaction improvements, design-resource intake and Ads Gate closeout into one evidence-led programme. The release path must get shorter, not wider.

**Order of execution:** Ads Gate security/reliability blockers → brand foundation on launch-critical surfaces → conversion and onboarding UX → production Ads Gate certification → broader experience acceleration.

The 72-hour experience milestone is an acceleration target, not permission to weaken security, accessibility, test coverage or release approval.

## Governing authority and reconciliation

1. `AVENIZE-BRAND-CONSTITUTION.md` governs brand identity.
2. `AVENIZE-DESIGN-CONSTITUTION.md` governs product UX, interaction, accessibility, responsive behavior and motion.
3. `docs/operations/ADS_READINESS.md` governs the paid-acquisition journey and live proof.
4. `docs/operations/CLOUDFLARE_RELEASE.md` governs production deployment. Cloudflare Workers are authoritative; Vercel is not the production path.
5. `docs/design/AVENIZE_DESIGN_REFERENCE_REGISTRY.md` governs how external references are adapted.

**Reconciliation implemented on this work branch:** the governing brand constitution and runtime token layer now define Obsidian `#111410`, Graphite `#242820`, Electric Lime `#D8F45B`, Porcelain `#F5F5F0`, Sage `#74796F`, and Hanken Grotesk Variable. The UX constitution now describes the Obsidian + Electric Lime editorial identity. The older `AVENIZE-DESIGN-SPECIFICATION.md` is explicitly marked historical/superseded. `scripts/check_brand_constitution.py` was updated to enforce the new canonical tokens. `src/lib/BrandingContext.tsx` now uses the same palette for new/default workspaces and keeps customer-saved brand customizations intact. Full local execution of the brand/UI/build gates is still required before this change can be certified. Do not layer another global stylesheet over the existing cascade.

## Release-critical workstream — Ads Gate first

Track each item as `PASS`, `FAIL`, `BLOCKED`, or `NOT RUN`. A PASS requires current executable evidence.

- [ ] Confirm the exact candidate commit and branch; preserve uncommitted local work.
- [ ] Run the repository's existing Ads readiness gate and retain its full output.
- [ ] Verify CSP permits only the intended, documented advertising and measurement origins; do not broadly add `unsafe-inline`, wildcards or unreviewed script hosts.
- [ ] Verify consent defaults, consent updates, withdrawal, and that non-essential measurement/ad tags do not fire before the required consent.
- [ ] Verify Cloudflare Worker/custom-domain production attachment and live HTTP/auth smoke checks.
- [ ] Verify real signup → business creation → onboarding → first workspace activation.
- [ ] Verify Paystack checkout → server-side payment verification → ledger/entitlement → one Purchase event and one attributed revenue record using a controlled test transaction.
- [ ] Verify Meta Pixel / GA4 production identifiers and privacy posture; never use placeholder IDs or fabricated events.
- [ ] Certify the exact release SHA. Do not deploy, merge, or promote without the existing explicit approval path.

The repository's Ads readiness script already distinguishes source checks from live proof and explicitly blocks on a real production payment lifecycle. Do not replace that gate with a design checklist.

## Brand and UX workstream — launch surfaces only

Apply the approved brand system first to:
1. Public homepage and shared marketing sections.
2. Pricing and primary conversion CTAs.
3. Signup/sign-in and onboarding.
4. Authenticated app shell and first-use/empty/loading/error states.

Preserve Avenize's human-first promise: clarity in motion, business understanding, plain language and visible next actions. No AI-themed purple gradients, decorative glow, synthetic people, or animation that obscures business information.

Before changing runtime CSS:
- Map the actual import/cascade order and identify token ownership.
- Verify the reconciled brand constitution, runtime token layer and enforcement gate together.
- Reuse existing shared primitives and state vocabulary.
- Preserve business logic, auth, RLS, tenant boundaries, payment flows, localization and route behavior.
- Add no competing theme or global override layer.

## Motion and component resource registry

External resources are inspiration/source candidates, not authorities. For every adopted asset or code sample, record exact URL, repository/file path, commit or release, license, attribution, dependencies, bundle impact, reduced-motion behavior and Avenize destination. Prefer existing dependencies; no bulk installation.

### Interface inspiration and component discovery
- https://scrolltide.co/ — scroll/3D prompts and component ideas; inspiration only.
- https://scrollshaders.com/ — shader references; post-launch/opt-in visual experiments.
- https://footer.design/ — footer patterns for marketing-site refinement.
- https://cta.gallery/ — CTA and conversion-pattern references.
- https://styles.refero.design/ — real-product interface references.
- https://www.vantaui.com/explore — Vanta UI effects; evaluate against Avenize's restrained visual language.

### Open-source animation and graphics candidates
- https://github.com/remotion-dev/remotion — programmatic video workflows; not a default UI animation dependency.
- https://github.com/motion-canvas/motion-canvas — animation/video authoring.
- https://github.com/motiondivision/motion — React motion patterns; compare with current stack before adoption.
- https://github.com/franciscop/ola — lightweight interpolation.
- Julian Garnier repository — original post URL was truncated; resolve exact repository before use.
- https://github.com/ManimCommunity/manim — mathematical/technical animation.
- https://github.com/jeremyckahn/shifty — tweening.
- https://github.com/jonobr1/two.js — 2D vector graphics.
- https://github.com/airbnb/lottie-web — Lottie playback.
- https://github.com/CreateJS/TweenJS — tweening.
- https://github.com/lume/lume — 3D/web graphics.
- https://github.com/mattdesl/gifenc — GIF encoding.
- https://github.com/konvajs/konva — canvas/2D interaction.
- https://github.com/blender/blender — 3D authoring/rendering pipeline.
- https://github.com/mrdoob/three.js — 3D web graphics.
- https://github.com/godotengine/godot — game/interactive engine; separate from core web bundle.
- https://github.com/BabylonJS/Babylon.js — 3D web engine.
- https://github.com/drawcall/Proton — particle effects; only if purposeful and performance-safe.

The original social post contained shortened GitHub URLs for some entries. Those entries remain unresolved until their exact repository URLs are confirmed. Check current license files and maintenance before copying or installing anything.

### Existing stack to prefer
The inspected package manifest already includes GSAP and Lenis, plus Hanken Grotesk Variable. Reuse these where appropriate; do not add another motion engine merely to reproduce an effect. Keep Remotion, Manim, Blender, Godot and other authoring/rendering tools outside the shipped application bundle unless a separately justified product feature requires them.

## Implementation sequence and acceptance

### A. Establish baseline
- [ ] Record branch, commit, worktree cleanliness from the actual local environment.
- [ ] Run existing Ads readiness, security, typecheck, design constitution, UI constitution, anti-slop, unit and relevant UX gates.
- [ ] Record exact failures and external blockers without converting skipped checks into passes.

### B. Reconcile brand tokens
- [ ] Approve one current brand token contract (Obsidian / Electric Lime / Hanken / neutral editorial).
- [ ] Map CSS imports, runtime token sources, theme overrides and business-custom branding boundaries.
- [ ] Implement tokens centrally, with light/dark and workspace theme behavior preserved.
- [ ] Add or update regression checks for forbidden legacy fonts/colors and token drift.

### C. Improve the launch funnel
- [ ] Refine only homepage, pricing, CTA, signup and onboarding surfaces.
- [ ] Make each CTA's destination, event contract, loading/error/success state and consent behavior explicit.
- [ ] Verify responsive behavior, keyboard access, visible focus, WCAG 2.2 AA contrast and touch targets.
- [ ] Honor `prefers-reduced-motion`; motion must explain state, direction or progress.

### D. Certify and release
- [ ] Run exact repository checks after implementation.
- [ ] Test desktop and mobile journeys with real supported environments.
- [ ] Run production checks only through the existing controlled Cloudflare workflow.
- [ ] Keep a per-finding evidence ledger with changed paths, test command/output, commit SHA and production verification.
- [ ] Close Ads Gate before broad 3D/shader/graphics work.

## Guardrails

- No self-hosted runner requirement or new paid CI dependency.
- No fake/demo customer, payment, analytics or ad data presented as real.
- No production writes, migrations, deployment, merge or payment actions without explicit authorization.
- No weakening CSP, RLS, authentication, consent, rate limits or tenant isolation.
- No claims that agents are running in the background unless an execution provider confirms it.
- No blanket dependency installs, full-template replacement or unreviewed copied code.
- Keep independent QA genuinely independent; same-model self-review is not independent certification.

## No-runner exact-SHA certification

To avoid blocking on the unavailable Avenize self-hosted runner or spending time on GitHub Actions archive downloads, the branch now includes `scripts/certify-local.ps1`. It:

1. Resolves the selected branch to one exact commit SHA using Git over HTTPS.
2. Fetches only that commit into a new temporary working directory (no third-party GitHub Actions and no destructive cleanup of the user's existing checkout).
3. Verifies the repository-pinned Node version.
4. Runs locked dependency installation, typecheck, lint, unit tests, localization gates, design gates, brand/UI constitution checks and the production build.
5. Writes a local transcript and JSON evidence ledger under `.local-audit/` in the temporary checkout.
6. Does not deploy, merge, run migrations, write to production, or process payments.

Run from a Windows PowerShell session in an authenticated Git checkout:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\certify-local.ps1
```

Optional read-only production Ads Gate probe (may report external Cloudflare/payment blockers; it does not simulate a payment):

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\certify-local.ps1 -IncludeAdsReadiness
```

The script uses the normal Git Credential Manager session; never paste a token into the command or script. Each run uses a fresh temporary directory and refuses to overwrite an existing destination. A failed check stops at the first actionable failure; fix that finding and certify the next exact branch SHA.

**Current remote check state:** GitHub reports failures for the PR's brand, preview and performance checks, but the connector did not return usable job-step logs. These are not accepted as code-level findings or passes. The exact failure must be established by a local run or retrievable job evidence before changing code to address it.

## Evidence ledger template

| ID | Finding / gate | Status | Evidence / command | Changed paths | Commit | Live verification |
|---|---|---|---|---|---|---|
| ADS-01 | CSP and tag policy | NOT RUN | — | — | — | — |
| ADS-02 | Consent and measurement | NOT RUN | — | — | — | — |
| ADS-03 | Signup and activation funnel | NOT RUN | — | — | — | — |
| ADS-04 | Verified payment and attribution | BLOCKED until controlled proof | — | — | — | — |
| BRAND-01 | Approved token contract | BLOCKED by spec reconciliation | — | — | — | — |
| UX-01 | Launch funnel responsive/accessibility | NOT RUN | — | — | — | — |
| MOTION-01 | Reduced-motion and performance | NOT RUN | — | — | — | — |

**Definition of done:** the exact candidate has passing repository checks, verified launch-surface behavior, complete Ads Gate evidence, and explicit release authorization. Visual polish alone is not release completion.

## Execution evidence update — 2026-11-28

| Check | Evidence | Status |
|---|---|---|
| Brand constitution | Cloudflare Workers Build ran `python3 scripts/check_brand_constitution.py` on `a0dd83fec69f712488df8513485f229b352f6808`; output: `PASS: Avenize Brand Constitution is enforced.` | PASS |
| Application build | Cloudflare Workers Build completed `npm run build` on the same candidate, including ASAL-5 secret scan, static security gate, payment/invitation/meeting/campaign/email/currency audits, dependency integrity, TypeScript and Vite build. | PASS |
| Branch preview | Wrangler preview completed successfully and updated the branch preview at `https://work-ads-gate-experience-acceleration-20261128-fabric.akinsify00511.workers.dev`. | PASS on earlier candidate |
| Live Cloudflare production probe | Ads readiness execution on `4f5b6638c20e68852e8a0083fbf620aa11e219c2` returned a live HTTP verification PASS. | PASS |
| GitHub Actions | Latest jobs completed with `runner_id=0`, empty `runner_name`, and `steps=[]`; no workflow step executed. | BLOCKED — runner allocation |
| Ads purchase lifecycle | A real provider payment, settled ledger row, active entitlement and persisted attribution have not been executed/verified. No payment was initiated by this work. | BLOCKED — real transaction evidence |
| Meta Pixel deployment | The branch Cloudflare build environment exposes no `VITE_META_PIXEL_ID`; direct Meta Pixel calls are no-ops without it. A GTM-hosted equivalent has not been independently verified. | BLOCKED — deployment configuration evidence |
| Cloudflare Web Analytics consent | The exact beacon URL is now permitted by the branch Worker CSP, but automatic injection mode and jurisdictional consent behavior still require dashboard/runtime verification. | BLOCKED — privacy evidence |

### No-runner execution path

The branch-scoped Cloudflare Workers Build trigger is configured to run the brand and UI constitutions, lint, unit tests, localization gates, design gates, UI contract, full security/typecheck/Vite build, and Ads readiness gate. It uses the Cloudflare preview build service; no GitHub or self-hosted runner is required. Ads readiness exit code 2 is retained as an explicit external-evidence NO-GO while allowing the isolated preview build to complete. Any source/test failure (exit code 1) still fails the build.

The current candidate is `32c1602b18033fd6f8e8359fec71b4262aa9bf63`. Its expanded no-runner certification build is running/queued; no result is claimed until its logs report completion.
