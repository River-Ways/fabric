# Avenize Global Localization Constitution

## Target
Avenize targets **40 primary product languages** as the global language architecture. This is a product-scope target, not a claim that 40 is a universal industry standard.

Language and locale are separate:
- Language = translation catalog and linguistic identity.
- Locale = language + regional conventions such as currency, date, numbering, script, and region.
- Regional variants use BCP-47 tags and Unicode CLDR/ECMAScript Intl for formatting.

## Current state
The product currently exposes only languages with an existing translation catalog. The global registry contains the full 40-language target so untranslated languages are not accidentally exposed in production.

## Rollout rules
1. A language may be marked live only when its complete product catalog is translated and tested.
2. Regional locale support must not create a second translation source of truth unless regional wording genuinely differs.
3. Dates, numbers, currencies, plural rules and language/script direction come from Intl/CLDR.
4. Every customer-facing surface must use translation keys; hard-coded user-facing strings are defects.
5. New source keys must fail localization coverage checks until every live language has a value or an explicitly approved fallback.
6. RTL languages require independent layout testing.
7. Marketing, transactional email, notifications and mobile strings are part of localization scope.

## Source of truth
- src/lib/languageRegistry.ts = global language/locale registry.
- src/lib/LocaleContext.tsx = runtime language selection and translation catalogs.
- Unicode CLDR/ECMAScript Intl = locale formatting rules.
- Translation tooling assists translation but is not a runtime dependency.

## Development MCP/tooling
- GitHub MCP Server: repository-wide search, PRs, issues and Actions.
- i18n MCP tooling: catalog/key coverage and hard-coded string discovery.
- Translation MCP tooling: draft translation, language detection, glossary and translation memory.
- Unicode CLDR: authoritative locale-data foundation.

MCPs assist development and QA; Avenize runtime remains deterministic and does not depend on an MCP being available.
