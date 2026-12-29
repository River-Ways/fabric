# GTM → Meta Pixel container configuration

Status: application-side dataLayer bridge implemented; app container ID and origin split recovered from the prior Avenize setup record. This document is the required external-container configuration and verification contract. Do not publish changes to either live GTM container until the container ID and current tags have been exported and reviewed.

## Container identity

Keep the two existing containers and their origin split:

- `GTM-P5V9QWQX` — app container for `https://app.avenize.com` (also used on localhost for testing). The app loads it only after analytics **or** marketing consent is granted.
- `GTM-KJT3DL6K` — marketing container for `https://avenize.com` and its public marketing routes. Do not load this container from the app host.

Do not create a second container, swap the IDs, or overwrite either container export. GTM container publication remains a separate externally reviewed action.

Meta Pixel ID: `1406504881658302`.

## DataLayer contract

The application publishes two governed event streams:

- `avenizeAnalyticsEvent` — the canonical GA4 event source, emitted by `src/lib/ga4.ts` for each GA4 event:
  - `avenizeAnalyticsEventName`: original GA4 event name
  - `avenizeAnalyticsEventParams`: original event parameter object
- `avenizeMetaConsentUpdate` and `avenizeMetaEvent` — Meta consent and public-funnel events from `src/lib/metaPixel.ts`:
  - `avenizeMarketingConsent`: explicit boolean
  - `metaPixelId`: configured Pixel ID
  - `metaEventName` / `metaEventParams`: Meta-only public funnel event and parameters

The GA4 module continues calling the existing `gtag('event', ...)` API, while also publishing the same event name and parameters to GTM. This lets GTM map the existing Google event stream to Meta without making Meta depend on GA4 consent or duplicating payment tracking. Meta tags must apply their own marketing-consent gate. The application no longer injects `fbevents.js` directly.

## GTM variables

Create Data Layer Variables (Version 2):

| Variable | Data layer variable name |
|---|---|
| DLV – Avenize marketing consent | `avenizeMarketingConsent` |
| DLV – Meta Pixel ID | `metaPixelId` |
| DLV – Meta event name | `metaEventName` |
| DLV – Meta event content name | `metaEventParams.content_name` |
| DLV – Meta event value | `metaEventParams.value` |
| DLV – Meta event currency | `metaEventParams.currency` |
| DLV – Meta event industry | `metaEventParams.industry` |
| DLV – Meta event team size | `metaEventParams.team_size` |
| DLV – Meta event first win | `metaEventParams.first_win` |

## Triggers and tags

Create Custom Event triggers:

1. `CE – Avenize Meta Consent Update` matches `avenizeMetaConsentUpdate`.
2. `CE – Avenize Meta Event` matches `avenizeMetaEvent` and requires `DLV – Avenize marketing consent` equals `true`.

Create a Meta base/grant tag on the consent-update trigger filtered to marketing consent `true`. It must load the standard Meta Pixel library once, initialize `DLV – Meta Pixel ID`, then grant Meta consent. Use GTM tag sequencing so this base tag runs before event tags.

Create a separate revoke tag on the consent-update trigger filtered to marketing consent `false`. It must call `fbq('consent', 'revoke')` when the Pixel is present. It must not initialize the Pixel or load `fbevents.js`.

Do not use an unconditional All Pages trigger for the Meta base tag. Do not initialize or send Meta requests before the affirmative marketing-consent event.

## Canonical GA4 → Meta mapping

Create Data Layer Variables (Version 2):

| Variable | Data layer variable name |
|---|---|
| DLV – GA4 event name | `avenizeAnalyticsEventName` |
| DLV – GA4 event parameters | `avenizeAnalyticsEventParams` |
| DLV – GA4 value | `avenizeAnalyticsEventParams.value` |
| DLV – GA4 currency | `avenizeAnalyticsEventParams.currency` |
| DLV – GA4 transaction ID | `avenizeAnalyticsEventParams.transaction_id` |
| DLV – GA4 method | `avenizeAnalyticsEventParams.method` |

Create Custom Event trigger `CE – Avenize Analytics Event` matching `avenizeAnalyticsEvent`. The Meta event tags must require `avenizeMarketingConsent=true`; do not gate Meta tags on `analytics_storage`.

| Canonical GA4 event | Meta standard event | Notes |
|---|---|---|
| `signup_started` | `Lead` | Marketing consent required |
| `sign_up` | `CompleteRegistration` | Use method only if approved for the event payload |
| `begin_checkout` | `InitiateCheckout` | Map value and currency |
| `trial_started` | `StartTrial` | Do not infer from page views |
| `subscription_started` | `Subscribe` | Only after the entitlement/subscription transition is verified |
| `purchase` | `Purchase` | Only after server-verified payment success; map value and currency |

Do not map `payment_verified` to a second Meta Purchase: it is a separate payment-ledger milestone and would duplicate the canonical `purchase` event. Keep `login`, `workspace_activated`, `entitlement_granted` and `retained_usage` GA4-only unless a separately reviewed advertising purpose is established. Never pass email, phone, user ID, business ID or other direct identifiers to Meta.

The application no longer calls Meta Purchase directly from the payment return path. It emits the canonical GA4 `purchase` once after server verification; GTM maps that event to Meta only when marketing consent is granted. This prevents parallel Purchase emitters.

## Event mapping

Create Meta event tags, each triggered by `CE – Avenize Meta Event`, marketing consent true, and its matching event name:

| Application `metaEventName` | Meta event | Parameters |
|---|---|---|
| `PageView` | `PageView` | none |
| `ViewContent` | `ViewContent` | `content_name` |
| `StartOnboarding` | `StartOnboarding` | none |
| `PreSignupComplete` | `PreSignupComplete` | `industry`, `team_size`, `first_win` |

Each tag must call the corresponding Meta `fbq('track', ...)` event. Use Data Layer Variables for values; do not hard-code event values or infer a purchase from a client-side success screen. Checkout and Purchase are not Meta-only `avenizeMetaEvent` emissions: they come only from the canonical GA4 `begin_checkout` and server-verified `purchase` events in the table above. Do not create a second `InitiateCheckout` or `Purchase` tag from `avenizeMetaEvent`.

## GA4 consent separation

- GA4/Google tags must require `analytics_storage` consent before firing.
- Meta tags must require `avenizeMarketingConsent=true` and the Meta consent update flow.
- Marketing-only consent must not fire GA4 event tags.
- Analytics-only consent must not initialize Meta Pixel or send Meta events.
- Reject-all must send neither analytics nor marketing tags.
- Withdrawal must revoke Meta consent and stop future Meta events immediately.
- Keep the existing first-party gtag bootstrap and direct GA4 sender as the only GA4 sender; do not add a duplicate GA4 tag in GTM.
- Meta Pixel must be delivered only through GTM; do not add a direct Meta Pixel snippet to the app.

## Required preview tests before publishing

Use GTM Preview/Tag Assistant, GA4 DebugView and Meta Events Manager Test Events. Test in a clean browser profile and record network requests:

| Scenario | Expected result |
|---|---|
| No decision / reject all | No GTM non-essential tags, no GA4 requests, no Meta requests |
| Analytics only | GA4 permitted; Meta Pixel absent |
| Marketing only | Meta Pixel permitted; GA4 tags blocked |
| Both granted | GA4 and Meta receive the mapped event once |
| Withdraw marketing | Meta revoke; no subsequent Meta events |
| Re-consent marketing | Meta resumes without duplicate PageView |
| Authenticated `/app/*` route | No automatic Meta PageView |
| Purchase | Only after server-verified payment; one event per verified reference |

Do not publish the GTM container until the test matrix passes. Save the GTM container version and Preview evidence in the Ads Gate evidence register. The application branch and GTM container publish are separate changes; one does not certify the other.


## Build-time Pixel identifier

The Vite build accepts `VITE_META_PIXEL_ID` as the canonical variable and `META_PIXEL_ID` as a compatibility alias for the existing Vercel/GitHub environment configuration. The final Preview bundle must be inspected to confirm the intended Pixel ID is embedded. The Pixel ID is public configuration, never a secret.
