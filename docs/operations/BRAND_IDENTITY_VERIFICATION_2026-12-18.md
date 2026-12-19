# Brand identity verification — 2026-12-18

**Method:** render the built application in a real browser (Chromium, 1440×900
and 390×844), read the *computed* values of the identity tokens, and look at the
result. Gates alone could not find this: every gate passed while the product
rendered three different primary colours.

## What was measured

`getComputedStyle(document.documentElement).getPropertyValue('--av-primary')`
on `/` and `/pricing`:

| | before | after |
|---|---|---|
| `--av-primary` | `rgb(6, 74, 143)` (blue) | `#111111` |
| `--av-text` | `rgb(17, 24, 39)` | `#111111` |
| Pricing headline (`var(--av-primary)`) | blue | `rgb(17, 17, 17)` |
| Nav CTA background | blue | `rgb(17, 17, 17)` |

The stylesheets define `--av-primary` five times (`#111111` ×3, `#0B1F44`,
`#155bb4`). None of them was winning: the rendered value came from **inline
styles**, which beat every stylesheet.

## The three defects

1. **Runtime branding repainted the whole product, including the public site.**
   `BrandingContext` applied `DEFAULT_BRANDING` (a legacy blue `rgb(6, 74, 143)`)
   to `document.documentElement` for every visitor, signed in or not. It also
   never removed those properties, so a signed-out visitor kept the previous
   tenant's colours.

2. **A later rule recoloured the hero green.** `.av-home-primary` and
   `.av-business-core` are each defined three times in
   `avenize-homepage-excellence.css`; the last definition set `#26372b` (dark
   green) and won. Nothing in the brand constitution mentions green.

3. **The cookie banner kept a hardcoded blue** (`#155BB4`) on "Accept All" and
   the "Learn more" link — the last non-token colour in the consent UI.

## The fix

- `DEFAULT_BRANDING` now carries the constitutional identity (`#111111` primary,
  `#52525B` accent, `#F5F5F5` page, `#FFFFFF` surface).
- Branding is applied **only when a business is signed in**. On the public
  surface and for signed-out visitors the stylesheet identity is the only
  identity — a tenant colour must never repaint `avenize.com`.
- A `clearThemeVariables()` path removes the inline overrides on sign-out, so
  the next visitor does not inherit them.
- The hero card and hero CTA are neutral (`#111214`), matching the nav CTA.
- The consent UI uses tokens.
- `index.html` now carries the canonical brand line in the Organization schema
  (`slogan: "The Avenue for Business"`); the gate had been failing on it.

## The identity rule this establishes

- **One primary**: near-black (`#111111` chrome, `#111214` dark surfaces).
- **One accent**: the logo mark. It is the only colour in the public identity.
- **Tenant branding is scoped**: it applies inside the product, to a signed-in
  business, and never to the marketing surface.
- **No literal colours in shared chrome.** Tokens or nothing.

## Re-verify

```bash
npm run build && npx vite preview --port 4173 &
# then, in a browser console on / and /pricing:
getComputedStyle(document.documentElement).getPropertyValue('--av-primary')  // #111111
```

Visually: the nav CTA, hero CTA, cookie "Accept All" and the pricing headline
must all read as the same near-black.

## Accent: NOT approved (owner decision)

The blue logo mark is **provisional**. It is not frozen as the Avenize accent
merely because the code now treats it consistently. The recorded brand
direction is a connected lowercase `avenize` wordmark without a separate icon,
and a restrained green progress accent. Until that is decided explicitly:

- the primary stays neutral near-black (this is settled);
- the accent stays **undecided**, and no code should depend on blue being
  permanent;
- introducing a new logo mark is out of scope.

Surfaces that would change with the decision (so the work is scoped, not
guessed): `public/logo.svg`, `public/favicon.svg`, `public/logo.png`,
`public/icon-1024.png`, `public/og-image.png`, and the mark markup in 12 pages
(LandingCanonical, Pricing, Login, Signup, ForgotPassword, UpdatePassword,
Contact, LeadCapture, PublicCompare, PublicAnswers, GrowthTools,
GrowthResources, IndustryPage).

## Authenticated workspace: NOT verified (blocked)

Visual verification of the workspace, tenant switching and sign-out isolation
could not be performed. `app.avenize.com` cannot reach its database at all —
the deployed bundle was built without Supabase configuration, so there is no
working sign-in to verify against. See
`docs/operations/PRODUCTION_CONNECTIVITY_DEFECT_2026-12-18.md`.

A local preview is equally unusable for this: this environment has no `.env`, so
the build points at `placeholder.supabase.co`.

The reproducible command is ready and fails honestly until it has credentials:

```bash
E2E_EMAIL=... E2E_PASSWORD=... node scripts/verify-brand-isolation.mjs
# exits 2 (BLOCKED) with no credentials, 1 on a real failure, 0 on PASS
```

It asserts the property that matters — not that colours *look* right, but that
the inline override a tenant writes is **absent** on the public surface and
**removed** after sign-out.

## Pricing refresh: CLOSED — both paths tested, three behaviours characterised

`scripts/verify-pricing-paths.mjs` drives the page in a real browser with the
RPC intercepted, so the handling is proven without depending on the database.

| Path | Behaviour | Result |
|---|---|---|
| Live tiers returned | live prices, **no** notice | PASS — 15 price strings |
| Transport failure | notice **and** prices (fallback) | PASS — notice shown, 15 price strings |
| RPC missing (`PGRST202`) | prices, **no** notice | PASS — documented behaviour |

The third row is the interesting one and it is deliberate: the schema-availability
breaker treats a missing RPC as a known deployment state rather than a fault a
visitor can act on, so the published prices are shown silently. That is the right
visitor experience and the wrong operator signal — which is why the contract
verifier, not the page, is responsible for reporting a missing RPC.

The production notice is explained by the P0: the deployed build has no Supabase
configuration, so every call fails at the transport layer and the page shows the
notice. The fallback itself works. The Supabase project is healthy —
`get_pricing_tiers()` is live, granted to `anon`, returns five tiers.

## Identity decision: comparison prepared, decision open

`docs/brand/identity-comparison.html` renders both directions side by side at
navigation scale — the current blue mark plus spaced caps, and the recorded
connected lowercase `avenize` wordmark with no separate icon and green reserved
for progress. It is a standalone decision aid; nothing in it is wired into the
application, and no logo asset was changed.

The blue mark is therefore **provisional**: the code does not depend on it, and
`--av-primary` is neutral regardless of which direction is chosen.

**Recommended direction: B** — the connected lowercase `avenize` wordmark, no
independent logo symbol, green reserved for progress and achievement. A
lowercase `a` monogram may serve square contexts (favicon, app icon) provided it
is *derived* from the same approved typeface and geometry and never becomes a
second independent logo. Owner approval is outstanding; no asset has been
replaced.

## Verified

tsc 0 · brand constitution PASS · UI constitution PASS · design constitution
PASS (38 files improved) · dead-UI OK · schema drift OK · unit 1372/1372 ·
build clean · screenshots at 1440 and 390 reviewed.

## Verification status

| Item | Status |
|---|---|
| Public pages and auth screens (identity, computed tokens) | **Verified** |
| Tenant branding cannot paint the public surface (code path) | **Verified by construction**; behavioural check ready, blocked on credentials |
| Public surface at desktop **and** mobile | **Verified** — both viewports asserted |
| Authenticated workspace, tenant switching, two-business isolation | **Blocked** — production cannot authenticate; script reports NOT APPLICABLE per check rather than passing |
| Pricing retrieval (live / transport failure / missing RPC) | **Verified** — 5/5, three behaviours characterised |
| Final accent / logo mark | **Open** — comparison prepared, decision not inferred |
