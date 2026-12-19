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

## Still open (owner decision, not a defect)

The logo mark is blue. Under the rule above it is the single permitted accent,
so the identity is coherent — but if the mark should also be neutral, that is a
brand decision, not a code fix.

## Verified

tsc 0 · brand constitution PASS · UI constitution PASS · design constitution
PASS (38 files improved) · dead-UI OK · schema drift OK · unit 1372/1372 ·
build clean · screenshots at 1440 and 390 reviewed.
