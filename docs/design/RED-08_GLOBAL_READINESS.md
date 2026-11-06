# RED-08 — International readiness foundation

**Status:** Runtime foundation and preference controls implemented; full translation and country-specific business rules remain incomplete  
**Date:** 2026-11-06  
**Branch:** `redesign/global-excellence-20261106`  
**PR:** [#659](https://github.com/akinsify00511-cpu/fabric/pull/659)

## Language readiness

- The language registry contains 40 unique language codes.
- 10 language catalogs are complete and exposed in the product language selector.
- 30 additional codes remain planned and are deliberately not exposed until their translation catalogs are complete.
- RTL direction is applied from the live language registry; Arabic is covered by the existing direction test.
- New workspaces use the browser's preferred language when that language has a live catalog, otherwise they safely fall back to English.
- Regional locale selection is preserved independently of the language code.
- The locale test now asserts the 40-code target, unique codes, live/planned split, and full coverage of every exposed catalog.

## Currency readiness

- The currency catalog contains 46 unique ISO 4217 codes, including NGN, USD, EUR, GBP, CAD, AUD, JPY, INR, and ZAR.
- Currency remains independent of language, locale, and country.
- Persisted and newly selected currency codes are validated against the catalog; invalid values are ignored rather than leaking into `Intl.NumberFormat`.
- The Settings page exposes the supported currency selector.

## Time-zone readiness

- New workspaces default to the browser's IANA time zone rather than a fixed Nigeria time zone.
- Settings now exposes a workspace time-zone selector using the browser's complete `Intl.supportedValuesOf('timeZone')` catalog, with a portable fallback list.
- Time-zone preference labels and help text are translated across all 10 complete live catalogs.
- Invalid persisted and newly selected time-zone identifiers fall back safely or are ignored.
- The selected time zone is published to the shared localization runtime.
- Shared date, month, and time formatters use the workspace time zone for timestamps; ISO date-only values remain calendar dates and do not shift to the previous/next day across time zones.
- Tests cover browser locale/time-zone defaults, explicit time-zone selection, persistence, invalid identifiers, a timestamp that crosses a UTC/local calendar boundary, and date-only preservation.

## Explicitly incomplete

This is a foundation, not a claim of complete global localization. Remaining work includes:
- professional translation and linguistic review for the 30 planned languages;
- locale-specific pluralization, date/number/currency display review, and untranslated string inventory;
- right-to-left layout review across the app and public site;
- country-specific tax, payroll, invoicing, legal, address, and regulatory rules;
- exchange-rate sourcing, rate timestamps, and multi-currency accounting policy;
- region-specific onboarding and data-residency decisions.

The current currency selector changes display currency only. It does not convert stored amounts, change ledger currency, or apply exchange rates.

## Safety

No financial ledger values, exchange rates, tax calculations, payroll rules, production records, migrations, payment execution, Cloudflare configuration, deployment, merge, paid spend, or ads-gate decision were changed.
