# RED-06 — Public website brand and accessibility pass

**Status:** Source implementation committed; browser review pending  
**Date:** 2026-11-06  
**Branch:** `redesign/global-excellence-20261106`  
**PR:** [#659](https://github.com/akinsify00511-cpu/fabric/pull/659)

## Brand alignment

- The public homepage now has an explicit dark/system theme surface aligned to Obsidian and Electric Lime, including navigation, hero, CTA, perspective switcher, product map, module tiles, role cards, and closing CTA panel.
- Legacy homepage module blue/green/amber/purple accents were removed from the module identity tokens and now use the restrained Avenize palette.
- The old gold-named path accent was renamed to the neutral brand accent and its colour is Electric Lime.
- The pricing hero's blue decorative glow now uses the Avenize accent.
- Pricing, Contact, and Growth Resources use the same semantic public theme tokens and dark utility compatibility.
- Contact and Growth Resources primary actions use the semantic on-primary contrast token.

## Public keyboard access

Landing, Pricing, Contact, and Growth Resources now provide a visible-on-focus skip link to the main landmark. The public theme UX test verifies both system dark-mode application and keyboard focus transfer on the canonical homepage.

## Not claimed

No content, pricing, checkout, subscription, tax, analytics, or attribution business logic was changed. Public pages have not yet received screenshot-based desktop/tablet/mobile review, full screen-reader review, or Lighthouse verification. The current implementation is a source-level brand/accessibility pass, not final public-site certification.

## Safety

No checkout or payment execution, production data write, migration, Cloudflare change, deployment, merge, paid spend, or ads-gate decision was performed.
