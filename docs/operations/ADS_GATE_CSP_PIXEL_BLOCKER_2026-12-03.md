# Ads Gate blocker — the CSP blocks the Meta Pixel (2026-12-03)

Found while verifying the Ads Gate items "consent, CSP and ad-measurement" that
do not depend on hosted CI or production credentials.

**Severity:** release-critical for paid acquisition, not a security exposure.
Enabling the pixel in production would produce **zero** conversion events while
reporting no application error.

---

## The defect

The Cloudflare Worker emits a strict CSP whose `script-src` does not include the
Meta Pixel origin, but the pixel loads its loader from exactly that origin.

| Evidence | Location |
| --- | --- |
| CSP emitted: `script-src 'self' https://www.googletagmanager.com` | `cloudflare/worker.ts:111` |
| Pixel loads `https://connect.facebook.net/en_US/fbevents.js` | `src/lib/metaPixel.ts:64` |

`connect.facebook.net` is absent from `script-src`, so the browser blocks the
loader. `inject()` appends the `<script>` regardless — the block happens in the
browser, after the code has run — so the failure is a console-only CSP violation
with no user-visible or application-level error.

The other directives are already sufficient:

- `img-src 'self' data: https:` — permits the `https://www.facebook.com/tr` beacon
- `connect-src 'self' https: wss:` — permits any XHR to Meta

Only `script-src` is the gap.

## Why this is silent, and why it matters

The pixel is gated on `VITE_META_PIXEL_ID`. Setting that variable is the
documented activation step, so the natural sequence is: set the variable, ship,
assume measurement is live. It would not be. Paid campaigns would be optimised
against zero conversions, which is worse than not running them — spend would be
allocated without signal.

`www.googletagmanager.com` is allowed and genuinely used
(`src/components/CookieConsent.tsx:38` loads `gtm.js`), so the CSP was written
with GTM in mind and the Meta origin was simply never added.

## What is already correct (verified, no change needed)

These were checked because a CSP finding invites the assumption that consent or
measurement logic is also broken. Neither is.

- **Consent gates the pixel.** `ensureInit()` returns false unless
  `hasMarketingConsent()` — injection only happens through `ensureInit()`
  (`src/lib/metaPixel.ts:69-79`).
- **The consent contract matches.** The banner writes
  `localStorage['cookie_consent'] = {...prefs, timestamp}` where `prefs.marketing`
  is a boolean (`CookieConsent.tsx:152`), and the pixel reads exactly
  `parsed.marketing === true` (`metaPixel.ts:29-38`). Same key, same shape.
- **GTM does not load before a decision.** `ensureGtmLoaded` is called only from
  the restore path (a stored prior decision, `CookieConsent.tsx:92`) and from
  `saveConsent` (`:160`).
- **`Purchase` requires a server-verified verdict** and deliberately does not
  consume the dedupe key before consent, so a payment verified pre-consent is not
  suppressed (`metaPixel.ts:95-108`).

## The minimal change (needs approval — not applied)

The assignment for this workstream forbids weakening CSP without explicit
approval, and `script-src` widening is a security-relevant change, so it was
**not** made.

`cloudflare/worker.ts:111` — add one origin to `script-src`:

```
script-src 'self' https://www.googletagmanager.com https://connect.facebook.net
```

Everything else in the policy stays as-is. `connect.facebook.net` serves only
the Meta Pixel loader; it is a single, named origin rather than a wildcard.

## If the pixel is not going to be used

Then the correct action is the inverse: do **not** set `VITE_META_PIXEL_ID`, and
remove the pixel calls from the funnel so the code does not imply measurement
that cannot happen. Leaving the variable unset is safe today — every function is
a synchronous no-op and no script is injected — so this is a decision about
intent, not a live outage.

## Verification after the change

The check is empirical, not a reading of the policy string: load a page with
`VITE_META_PIXEL_ID` set behind `wrangler dev`, grant marketing consent, and
confirm `window.fbq` is defined and no `Refused to load the script` violation
appears for `connect.facebook.net`. A unit-level assertion cannot prove this,
because CSP is enforced by the browser and not by the application.

## Scope

This is one focused finding from the Ads Gate list, not a wider audit. It does
not affect tenant isolation, authentication, or any existing gate.
