# GTM → Meta Pixel container configuration

Status: application-side dataLayer bridge implemented; this document is the required external-container configuration and verification contract. Do not publish changes to the live GTM container until the container ID and current tags have been exported and reviewed.

## Container identity

The application source currently loads `GTM-P5V9QWQX`. A previous work record mentioned `GTM-KJT3DL6K`. Confirm which container is attached to the Avenize Marketing and app origins before editing or publishing. Do not create a second container or overwrite an existing container export.

Meta Pixel ID: `1406504881658302`.

## DataLayer contract

The application emits these events only when the configured Pixel ID exists:

- `avenizeMetaConsentUpdate`
  - `avenizeMarketingConsent`: boolean
  - `metaPixelId`: configured Pixel ID
- `avenizeMetaEvent`
  - `avenizeMarketingConsent`: true
  - `metaPixelId`: configured Pixel ID
  - `metaEventName`: Meta standard event name
  - `metaEventParams`: event parameter object

The application no longer injects `fbevents.js` directly. GTM owns the Meta base tag and event delivery. Consent withdrawal emits a revoke event and suppresses subsequent application events.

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

## Event mapping

Create Meta event tags, each triggered by `CE – Avenize Meta Event`, marketing consent true, and its matching event name:

| Application `metaEventName` | Meta event | Parameters |
|---|---|---|
| `PageView` | `PageView` | none |
| `ViewContent` | `ViewContent` | `content_name` |
| `StartOnboarding` | `StartOnboarding` | none |
| `PreSignupComplete` | `PreSignupComplete` | `industry`, `team_size`, `first_win` |
| `InitiateCheckout` | `InitiateCheckout` | numeric `value`, `currency` |
| `Purchase` | `Purchase` | numeric `value`, `currency` |

Each tag must call the corresponding Meta `fbq('track', ...)` event. Use Data Layer Variables for values; do not hard-code event values or infer a purchase from a client-side success screen. Purchase is only emitted by the application's server-verified payment path.

## GA4 consent separation

- GA4/Google tags must require `analytics_storage` consent before firing.
- Meta tags must require `avenizeMarketingConsent=true` and the Meta consent update flow.
- Marketing-only consent must not fire GA4 event tags.
- Analytics-only consent must not initialize Meta Pixel or send Meta events.
- Reject-all must send neither analytics nor marketing tags.
- Withdrawal must revoke Meta consent and stop future Meta events immediately.
- Do not enable a second direct GA4 or Meta snippet outside GTM.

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
