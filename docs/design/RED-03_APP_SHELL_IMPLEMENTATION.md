# RED-03 — Application shell and navigation implementation

**Status:** Source changes committed on the redesign branch; rendered and browser verification pending  
**Date:** 2026-11-06  
**Branch:** `redesign/global-excellence-20261106`  
**PR:** [#659](https://github.com/akinsify00511-cpu/fabric/pull/659)

## Implemented

### Navigation hierarchy and progressive disclosure
- Preserved the existing five business groups and all existing destination definitions.
- Removed explicit `defaultOpen: false` overrides so the group containing the current route opens by default.
- Large groups now show six destinations plus the current route when it falls outside the first six.
- Added a clear Show all / Show less control for the rest of a large group.
- The collapsed icon sidebar continues to expose all authorized icon destinations.
- Existing role, tool authorization, module activation, owner-only, and direct-route guards were not rewritten.

### Accessibility and keyboard operation
- Group disclosure buttons expose `aria-expanded` and control stable panel IDs.
- Controlled panels remain mounted while collapsed, with the native `hidden` state applied.
- Desktop and mobile navigation landmarks now have distinct accessible labels.
- Added a visible-on-focus Skip to main content link and a focusable main workspace landmark.
- User menu exposes its expanded state.
- Added explicit labels to calendar month navigation and the approvals filter.

### Responsive shell and interaction
- Preserved desktop left/right sidebar positioning and collapse behavior.
- Preserved the mobile four-destination navigation model and safe-area inset.
- Kept quick capture, workspace switching, search/command palette, notifications, and Sarah entry points.
- Primary shell actions now consume the semantic on-primary text token, including the Obsidian/Lime dark palette.

## Verification added

The UX suite now covers:
- active-route group expansion;
- collapsed disclosure panel existence and manual expansion;
- progressive Show all / Show less behavior for large groups;
- keyboard skip-link focus transfer;
- shared CRM page header rendering at 390px.

The redesign static gate checks skip navigation, progressive disclosure, and distinct desktop/mobile navigation labels.

## Not yet certified

No browser execution or screenshot review has been completed for this candidate. The latest GitHub Actions attempts failed before executing any steps because the repository's available runner could not be allocated (the job summaries returned no steps). Therefore none of the new tests is claimed as passed.

Still required:
- desktop, tablet, and mobile screenshots;
- owner/admin/manager/employee role navigation matrix;
- all module activation combinations;
- keyboard and screen-reader review;
- sidebar collapse/right-position regression;
- route and deep-link regression;
- performance and scroll behavior under the full navigation tree.

## Safety

All changes remain on the redesign branch and draft PR #659. No merge, push to main, production write, migration, Cloudflare configuration change, deployment, payment action, paid spend, or ads-gate decision was performed.

## RED-09 continuation — shell visual finish

The app shell had a style-cascade conflict: the global app-normalisation layer intentionally flattened generic surfaces and disabled backdrop filters, which also flattened the desktop sidebar and mobile/desktop shell chrome. The redesign now scopes a higher-specificity finish to the actual shell landmarks:
- translucent, blurred desktop workspace sidebar and top command header;
- translucent, blurred mobile header and bottom navigation, with safe-area behavior retained;
- a visible Electric Lime/semantic-primary active-route indicator on the mobile navigation;
- explicit keyboard focus outlines for shell navigation and search;
- a reduced-motion fallback that removes backdrop filtering as well as motion;
- a dark-theme-specific neutral glass surface.

The change is limited to shell presentation. It does not alter route definitions, navigation destinations, role/module filtering, workspace selection, search, notifications, or business data.

The closeout gate now checks the desktop/mobile glass treatment, mobile active-route marker, focus treatment, and reduced-motion fallback. These are source-level assertions; real browser screenshots and contrast checks remain mandatory before production deployment.

## Cloudflare preview pipeline correction

The Cloudflare preview build log exposed a deployment-command configuration defect after the application build had completed: `npx wrangler preview` requires a top-level `"previews": {}` block in Wrangler configuration. The redesign branch now adds that empty preview-only configuration and both the Cloudflare configuration verifier and redesign closeout gate assert it remains present. The live production Worker configuration has not been changed; this is a branch-local configuration fix awaiting a fresh preview build.
