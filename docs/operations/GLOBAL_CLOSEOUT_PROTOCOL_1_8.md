# Avenize Continuous Closeout Protocol — Stages 1–8

**Date:** 2026-09-27  
**Protocol:** AUDIT → IMPLEMENT → TEST → DEPLOY → LIVE VERIFY → FIX → RE-TEST → CLOSE → NEXT STAGE

## Operating rule

A capability is **certified** only when source evidence, automated verification, deployment evidence, live verification and regression evidence exist. A code change alone never becomes a launch claim.

## Stage 1 — Acquisition funnel and attribution

**Source status: CLOSED**

- First-touch and last-touch UTM/referrer attribution exists.
- Campaign click IDs include gclid, fbclid, ttclid and msclkid.
- Attribution is persisted at onboarding and passed into checkout/payment metadata.
- Revenue attribution excludes E2E payment identities.
- Purchase/subscription events are emitted only after server-verified payment success.
- Meta Pixel is consent-gated; GA4 is Consent Mode v2 based; GTM container is consent-gated.
- Canonical journey: PageView → StartOnboarding → PreSignupComplete → signup_started → sign_up → business_created → onboarding_complete → workspace_activated → begin_checkout → verified purchase → subscription_started.

**Live evidence still required:** actual production ad click/session and real successful payment. Real customer checkout remains deliberately deferred.

## Stage 2 — Analytics and measurement

**Source status: CLOSED**

- usage_events is the operational product telemetry sink.
- GA4 events distinguish signup, business creation, activation, checkout, payment verification, entitlement grant and retained usage.
- Analytics is best-effort and never blocks product flows.
- Consent state is replayed on every load and can be withdrawn.
- Attribution revenue has a governed RPC boundary.

**Live evidence still required:** production tag firing and conversion/revenue reconciliation after a real successful payment.

## Stage 3 — Mobile critical path

**Source status: IMPLEMENTED / DEVICE CERTIFICATION OPEN**

- Capacitor Android/iOS targets are present.
- Native deep-link/payment return schemes exist.
- Camera, microphone and location permissions are declared.
- iOS privacy manifest and target membership are checked by the store-readiness gate.
- Android/iOS bundle identifiers are aligned to com.avenize.app.

**External evidence:** real Android and iOS device pass, signed artifacts, store-console validation.

## Stage 4 — Localization/global customer experience

**Source status: FOUNDATION CLOSED / LANGUAGE ROLLOUT CONTROLLED**

- Global language registry contains the 40-language target.
- Only complete catalogs are exposed as live languages.
- Current live catalogs remain limited to languages with complete catalog coverage.
- RTL metadata exists for Arabic, Urdu, Persian and Hebrew.
- Regional context now resolves explicit language/country/currency/timezone instead of embedding Nigeria as a global business rule.
- Currency/date/number presentation delegates to ECMAScript Intl/CLDR.

**External/continuing evidence:** full product-page translation coverage and RTL/device QA before each additional language is promoted to live.

## Stage 5 — Production regression and launch gates

**Status: FAIL-CLOSED**

- Production RLS attack suite is green.
- Paystack reconciliation scheduler is deployed and verified.
- Canonical checkout drift is closed.
- Production auth harness targets the authoritative app host without starting a local server.
- Cloudflare remains the authoritative delivery boundary.

**External blockers:** Cloudflare challenge UX tuning is deliberately deferred; production browser E2E cannot be certified while the authoritative delivery path challenges the verification environment.

## Stage 6 — Global business architecture

**Production status: VERIFIED FOUNDATION**

- Organization, legal entity, operating unit and physical location are distinct.
- 38 existing businesses have 38 legal entities and 38 operating units.
- Parent operating-unit integrity and self-parenting protection are deployed.
- Operating-structure and consolidation-scope RPCs are authenticated-only and search-path hardened.
- Management UI uses organization membership roles for global-structure administration.

## Stage 7 — Global money, tax and currency

**Production status: VERIFIED FOUNDATION**

- 46 active currency reference records are deployed.
- Financial records can carry legal-entity and operating-unit dimensions.
- 38 legal entities have migrated tax rules.
- Production exchange-rate schema drift was repaired without fabricating current rates.
- Strict FX conversion does not silently use a 1:1 fallback when a rate is unavailable.
- Protected money/tax RPCs are authenticated-only.
- Search-path advisor finding for the new strict FX functions is closed.

**Continuing rollout:** live FX provider feeds and jurisdiction-specific tax packs must be configured and evidenced per market; the core does not hard-code every country's tax law.

## Stage 8 — Final Ads Destination certification

**Status: NOT CERTIFIED — FAIL CLOSED**

Paid acquisition can be certified only after the current external evidence gates are green.

### Deliberately deferred by product owner
1. Cloudflare security challenge UX tuning.
2. Real-customer Paystack successful checkout/refund certification.

### Other required external evidence
- Production authenticated 7-leg auth journey.
- Real mobile device verification.
- Production analytics/tag firing verification.
- Real successful payment → entitlement → attributed revenue chain.
- Final fresh regression run from the authoritative production host.

The protocol does not convert a deferred item into a pass. All remaining work continues through the same closeout loop once the external evidence path is available.
