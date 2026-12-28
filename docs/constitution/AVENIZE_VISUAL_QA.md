# Avenize Visual QA Gate v1

Every visual-system change must be verified at minimum for:

- desktop and mobile composition;
- light and dark themes;
- keyboard focus;
- reduced motion;
- empty/loading/error/success states;
- long and short text;
- NGN, USD, EUR and GBP formatting;
- RTL directionality where supported;
- accessibility contrast and semantics;
- icon recognizability at 16px and 24px.

Typography QA must verify the v4 roles: Fraunces/Newsreader editorial, Plus Jakarta Sans/Inter interface, and JetBrains Mono technical/data, with fallbacks. A CSS declaration is not proof of a loaded font. Record the computed font family, network/bundle evidence, glyph coverage and actual rendering on desktop/mobile, light/dark, NGN/USD/EUR/GBP, long labels, RTL and supported scripts. A typography migration is not considered closed merely because the font package compiles. The rendered application must be inspected before the migration is certified.
