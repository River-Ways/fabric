# AVENIZE UX/UI CONSTITUTION

**Version:** 4.0  
**Effective:** 2026-09-19  
**Status:** Governing product experience law

Brand identity is governed only by `docs/constitution/AVENIZE_BRAND_CONSTITUTION.md`. This UX/UI constitution governs product experience and may not override the active brand identity, palette, wordmark or typography rules.

This constitution extends and supersedes the product UX portions of the prior design constitution. It governs Avenize web, mobile web, Capacitor mobile, onboarding, CRM, Projects, Finance, HR, Knowledge, meetings, quotes/orders, dashboards, Sarah, settings and shared components.

## 0 — THE NORTH STAR

> **Make the complexity invisible.**

Avenize is a sophisticated Business OS that must feel remarkably simple to the person using it.

Avenize must feel:

**human · simple · calm · clear · capable · thoughtful · empathetic · premium · intelligent · alive**

Avenize is not an AI-themed interface, an enterprise control panel, or a collection of dashboard widgets.

Every experience should answer:

1. **Where am I?**
2. **What matters now?**
3. **What can I do next?**

## 1 — HUMAN FIRST

The interface speaks to people, not databases.

Use plain, specific language. Prefer:
- "Your quote is waiting for approval."
- "3 customers need your attention."
- "We couldn't save your changes. Try again."

Avoid raw status codes, internal identifiers, database terminology, blame, hype and AI clichés.

Errors explain. Loading reassures. Empty states teach. Success confirms.

## 2 — EMPATHY IS FUNCTIONALITY

Every important interaction must communicate:
- what happened;
- whether it worked;
- what is happening now;
- what happens next;
- how to recover if it failed;
- whether the user can undo or safely leave.

Avenize must reduce uncertainty, not transfer it to the user.

## 3 — THE COMPLETE STATE SYSTEM

No feature is UX-complete until its meaningful states are handled.

Required state vocabulary:
- loading;
- skeleton;
- first-use/onboarding;
- empty;
- populated;
- refreshing;
- saving/processing;
- success;
- error;
- partial/degraded;
- offline/reconnecting;
- permission denied;
- not-found;
- no-results;
- disabled/unavailable;
- destructive confirmation;
- undo/recovery;
- searching;
- filtering.

These map to `StateKind` in `src/components/AvenizeState.tsx` (`loading`,
`first-use`, `empty`, `refreshing`, `saving`, `success`, `error`, `partial`,
`offline`, `permission`, `not-found`, `no-results`). A surface must never
invent a state outside this vocabulary; add it here first, then to the
primitive.

### Loading
Use skeletons for known content structure, small spinners only for immediate control actions, and progress indicators for measurable multi-step work.

### Skeleton
Skeletons mirror the actual content hierarchy. They must not create misleading layout or visual noise.

### Empty
Explain why the space is empty and provide the useful first action.

### First-use
Teach the user what the feature is for and give them a concrete first step. Do not confuse first-use with a failure.

### Refreshing
Retain useful existing content while newer information is retrieved whenever safe.

### Saving/processing
Acknowledge the user's action immediately and make the operation state visible.

### Success
Confirm completion and reveal the resulting object or next action. Never use theatrical celebration for ordinary business work.

### Error
Explain what happened, what it means, and how to recover. Never expose raw stack traces or provider/database errors to ordinary users.

### Partial/degraded
Show the parts that still work. Do not blank an entire screen because one dependency failed.

### Offline
Never silently lose work. Preserve drafts where possible, explain connection status and provide retry/recovery.

### Permission
Explain the user's access boundary in plain language and, where appropriate, how access can be requested.

### Not found
Explain that the object or destination is unavailable and provide a useful way back.

### Search/filter empty
Distinguish "nothing exists" from "nothing matches the current query."

## 4 — INFORMATION ARCHITECTURE

Navigation must preserve context.

Required:
- clear active location;
- predictable back behavior;
- meaningful breadcrumbs where useful;
- deep links that preserve context;
- browser history that behaves naturally;
- no dead ends;
- no unexplained route changes;
- company/workspace context always visible where it affects data.

A user should never have to remember where a business object lives.

## 5 — SEARCH AND COMMAND

Search is a core product capability.

Support appropriate combinations of:
- global search;
- contextual search;
- recent searches;
- suggestions;
- object search;
- filtering;
- command actions;
- keyboard shortcuts for power users.

Search must explain no-result states and should help users recover.

Power-user shortcuts are optional accelerators, never mandatory.

## 6 — BUSINESS OBJECTS FIRST

The basic product unit is a business object, not a generic widget.

Examples:
**Person · Customer · Lead · Request · Quote · Order · Payment · Revenue · Task · Meeting · Project · Employee · Document**

Important objects should expose, where relevant:

**identity → status → relationship → context → next action**

Avenize must make relationships understandable.

Example:
**Lead → Request → Quote → Accepted → Order → Revenue**

Users should not mentally reconstruct relationships that Avenize already knows.

## 7 — HOME AND DASHBOARDS

The home surface is an orientation space, not a KPI wall.

Preferred sequence:
**orientation → attention → understanding → action**

Every metric should answer "So what?"

Prefer:
**metric → context → change → implication → action**

Avoid giant isolated numbers, decorative charts and dashboard-card accumulation.

## 8 — DATA-DENSE UX

Desktop may be information-dense. Mobile must prioritize.

Tables and dense views must define:
- sorting;
- filtering;
- selection;
- bulk actions;
- column behavior;
- pagination/infinite loading where appropriate;
- responsive transformation;
- empty/loading/error states;
- export where applicable.

On mobile, dense tables should become useful cards/lists or intentionally scrollable data surfaces. Never allow critical controls to become unusable.

## 9 — FORMS AND INPUT

Forms must minimize cognitive work.

Use:
- clear labels;
- sensible defaults;
- autocomplete where useful;
- inline validation;
- progressive disclosure;
- meaningful grouping;
- input formatting;
- dependent fields;
- correct mobile keyboards;
- draft preservation;
- autosave where appropriate.

The user should know whether their work is saved.

## 10 — AUTOSAVE, DRAFTS AND RECOVERY

When a workflow can be interrupted, Avenize should preserve work where safe.

Handle:
- autosave;
- draft status;
- unsaved changes;
- accidental navigation;
- refresh;
- interrupted sessions;
- reconnect;
- retry;
- undo;
- restore.

Prefer recovery over confirmation dialogs.

## 11 — DESTRUCTIVE ACTIONS

Use the least disruptive safe recovery mechanism.

Preference:
1. undo;
2. reversible archive/cancel;
3. clear confirmation for significant consequences;
4. exceptional confirmation patterns for irreversible actions.

Do not use giant confirmation dialogs for routine reversible actions.

## 12 — MOBILE-FIRST

Mobile is a first-class experience, not compressed desktop.

Use:
- touch-sized controls;
- bottom navigation where appropriate;
- bottom sheets for contextual tasks;
- safe-area support;
- keyboard avoidance;
- sticky actions only when they do not obstruct content;
- touch feedback;
- mobile-native capture/share patterns;
- appropriate swipe/drag interactions;
- predictable scrolling.

Desktop and mobile may differ structurally while preserving the same mental model.

## 13 — RESPONSIVE CONTINUITY

A task started on desktop should remain understandable on mobile and vice versa.

Responsive behavior must preserve:
- business context;
- object identity;
- state;
- terminology;
- primary actions;
- navigation mental model.

## 14 — DESIGN SYSTEM

All product UI uses the Avenize design system.

Canonical foundations:
- Avenize tokens;
- Fraunces Variable / Newsreader display typography;
- Plus Jakarta Sans Variable interface typography;
- JetBrains Mono for technical and tabular data;
- semantic color;
- 4px spacing grid;
- controlled radius scale;
- restrained elevation;
- canonical controls;
- canonical states;
- canonical navigation.

Use existing shared components before creating new primitives.

shadcn-style composable primitives may be used where they fit the existing architecture; do not introduce a second competing component language.

## 15 — TOKEN LAW

Runtime product colors, spacing, radii, typography and motion values must resolve through Avenize tokens.

No arbitrary visual values should be introduced when an existing token exists.

Design corrections must be centrally enforceable.

## 16 — SURFACE AND VISUAL LANGUAGE

Avenize is forest-led, warm, human and clear.

Prefer:
- Forest `#12372A` as the primary brand colour;
- Parchment `#F5F1E6` as the warm page surface;
- Obsidian `#101614` for primary text;
- Slate `#55615C` for secondary text;
- Emerald `#0F7A55` for success and progress;
- Solar Gold `#D9A21B` for selected accents;
- restrained, purposeful surface contrast;
- clear hierarchy;
- purposeful borders;
- subtle elevation;
- real business imagery where imagery helps;
- object-focused cards;
- generous but efficient whitespace.

Avoid:
- purple/violet AI gradients;
- excessive glass;
- glowing blobs;
- futuristic holographic UI;
- excessive pills;
- card-within-card nesting;
- decorative metric walls;
- noisy icon decoration.

## 17 — TYPOGRAPHY

Fraunces Variable (or Newsreader) is the display face; Plus Jakarta Sans Variable is the interface face; JetBrains Mono is reserved for technical and tabular data. All fonts must be self-hosted and loaded through the canonical entrypoint.

Typography must establish hierarchy through:
- size;
- weight;
- line-height;
- tracking;
- measure;
- tabular figures for dense numeric data where appropriate.

Use sentence case. Avoid unnecessary all-caps UI.

## 18 — WORDMARK LAW

The canonical product wordmark is lowercase text only: `avenize`. No standalone icon, initial badge, geometric mark, symbol, or decorative glyph may accompany it. Do not uppercase the wordmark or duplicate it with adjacent brand text. Customer-owned logos remain separate and must never be replaced with the Avenize wordmark.

## 19 — ACCESSIBILITY

WCAG 2.2 AA is the baseline.

Required:
- keyboard navigation;
- visible focus;
- semantic HTML;
- accessible labels;
- accessible icon-only controls;
- meaningful status announcements;
- appropriate contrast;
- reduced-motion support;
- screen-reader-compatible structure;
- touch accessibility;
- accessible charts/data where applicable.

Critical workflow accessibility failures are release blockers.

## 20 — MOTION

Motion explains:
**direction · continuity · state · progress · cause and effect**

Motion must not exist merely to impress.

Preferred:
- opacity;
- short translation;
- layout continuity;
- contextual expansion;
- progressive reveal;
- restrained scale.

Default product timing:
- 100ms immediate feedback;
- 200ms normal interaction;
- 280ms structural transition;
- 360ms emphasis.

Respect `prefers-reduced-motion`.

No perpetual movement, flashing, ornamental particles or gratuitous bounce.

## 21 — CREATIVE INTERACTION

Creative techniques may be used for:
- onboarding;
- meaningful success;
- product storytelling;
- important transitions;
- marketing;
- empty states.

Creativity must follow clarity.

> **Delight follows clarity. Never the reverse.**

React Bits, Magic UI, 21st.dev, Rive, Lottie, GSAP or other resources are references/tools, not visual authorities. They must never override Avenize's design language.

## 22 — NOTIFICATION AND ATTENTION

Notifications must respect attention.

Every notification must have a reason to interrupt or appear.

Distinguish:
- informational;
- reminder;
- action required;
- approval;
- warning;
- security;
- financial;
- system.

Avoid notification spam. Important events should be actionable.

## 23 — PERMISSIONS AND MULTI-COMPANY CONTEXT

Avenize supports complex organization relationships.

The interface must make clear:
- organization;
- company/subsidiary;
- workspace;
- current context;
- permissions;
- data boundaries.

Users must not accidentally operate on the wrong company.

Permission failures must be understandable without exposing security internals.

## 24 — DATA TRUST

Business users need to know:
- when information was updated;
- who changed it when relevant;
- whether an operation completed;
- whether information may be stale;
- where an important figure came from;
- whether an automation or integration acted.

Use activity history, provenance and audit surfaces where the workflow requires them.

## 25 — AUTOMATION

Automation must not feel like invisible magic.

For consequential automation, show:
- what will happen;
- when;
- under what condition;
- who authorized it where relevant;
- whether it succeeded;
- what failed;
- how to pause/recover.

## 26 — SARAH

Sarah is part of Avenize, not a separate visual product.

Sarah must use:
- Avenize typography;
- tokens;
- controls;
- object cards;
- motion;
- accessibility;
- product language.

Sarah should act as a thoughtful colleague.

For consequential actions:
**show → explain → preview → confirm → execute → report outcome**

Sarah responses should prefer actionable business objects over walls of prose.

AI suggestions must be distinguishable from completed actions.

## 27 — GLOBAL UX

Avenize is designed for global businesses.

Handle:
- currencies;
- currency symbols;
- decimal/number formatting;
- dates;
- time zones;
- international phone numbers;
- addresses;
- fiscal periods;
- longer translated text;
- RTL readiness.

Do not assume Nigerian formatting is universal.

## 28 — PRIVACY AND SECURITY UX

Privacy and security should be understandable.

Handle clearly:
- session changes;
- sensitive actions;
- security settings;
- device/session management;
- personal data;
- employee/customer data;
- recordings/transcripts;
- AI processing;
- exports;
- deletion.

Do not create fear through unnecessary security theatre.

## 29 — PERFORMANCE AS UX

A beautiful interface that feels slow has failed.

Prefer:
- immediate feedback;
- progressive loading;
- skeletons;
- optimistic updates when safe;
- preserved context;
- stable layout;
- prefetching where useful;
- minimal dependencies;
- efficient rendering.

Do not add a library when CSS, native browser capability or an existing Avenize primitive is sufficient.

## 30 — HELP AND LEARNING

Teach users in context.

Use:
- contextual help;
- progressive disclosure;
- concise explanations;
- useful tooltips;
- setup guidance;
- contextual Sarah assistance.

Do not force users through long tutorials to learn ordinary workflows.

## 31 — PERSONALIZATION

Allow useful personalization without fragmenting the product:
- saved views;
- filters;
- searches;
- pinned items;
- dashboard arrangement where appropriate;
- notification preferences;
- density/preferences where justified.

Personalization must not change core interaction rules.

## 32 — PRODUCT/MARKETING CONTINUITY

`avenize.com` and `app.avenize.com` must feel like one product.

They share:
- language;
- typography;
- color foundation;
- object language;
- imagery direction;
- brand voice;
- motion principles.

Marketing may be more expressive, but must not promise an experience the product does not deliver.

## 33 — UX OBSERVABILITY

Measure where the product makes people work too hard.

Where instrumentation exists, use it to identify:
- onboarding abandonment;
- repeated failed actions;
- validation failures;
- search failures;
- dead ends;
- feature abandonment;
- slow paths;
- error clusters.

UX data is for improving the product, not for adding noise to the interface.

## 34 — REMOVE BEFORE ADD

Before adding:
- a card;
- a button;
- a metric;
- a filter;
- a menu;
- an animation;
- a setting;
- a dependency;

ask:

> **Can we remove something instead?**

Avenize should become simpler as it becomes more powerful.

## 35 — RESEARCH LAW

Use real shipped products and real flows for research.

Primary references:
- Mobbin;
- SaaSFrame;
- SaaSUI;
- Figma Community.

Implementation references:
- shadcn/ui;
- Motion.

Selective creative references:
- React Bits;
- Magic UI;
- 21st.dev;
- Rive;
- LottieFiles;
- Godly.

Never copy a product. Extract:
**principle → pattern → Avenize implementation**

## 36 — QUALITY GATE

A feature is not UX-complete until:

- primary purpose is immediately clear;
- context is obvious;
- primary action is obvious;
- business relationships are understandable;
- all meaningful states are handled;
- mobile behavior is intentionally designed;
- accessibility is handled;
- tokens/canonical components are used;
- motion is purposeful;
- errors are recoverable;
- data-saving behavior is clear;
- performance is acceptable;
- unnecessary complexity has been removed.

## 37 — FINAL LAW

> **Avenize should feel like a calm, intelligent person helping you run your business.**

The system may be sophisticated.

The user experience must remain simple.

**Human first.  
Clarity first.  
Business context first.  
Mobile first.  
Empathy always.  
Motion with purpose.  
Intelligence without noise.  
Power without complexity.  
Simplicity without weakness.**


## 38 — MATERIAL, SECURITY AND TRUSTED INTERACTION

Material is semantic, not decorative.

### Metal
Metal treatment is reserved for high-signal objects, controls or moments where physical affordance improves recognition. It must not become a page-wide skin.

### Liquid glass
Glass is selective hierarchy: overlays, transient navigation, focused panels or surfaces that genuinely benefit from depth. It must have an opaque/fallback treatment when backdrop filtering is unavailable and must never obscure business information.

### Obsidian
Obsidian is reserved for high-focus contexts such as security, AI/developer tooling or deliberate dark inspection surfaces. It is not a second brand.

### Loading
Loading communicates structure. Skeletons mirror the content they replace; progress is shown when work is measurable; spinners are limited to immediate controls. Loading must never make the product feel frozen.

### Direct manipulation
Touch, drag, press and other direct interactions must feel immediate, reversible where practical and safe on mobile. Every direct-manipulation pattern must respect keyboard access and reduced motion.

### Security visibility
Security states are visible without exposing secrets. Use explicit **pass / warn / fail** semantics, plain-language explanations and recovery actions. Never render credentials, tokens, raw provider errors or internal security implementation details into ordinary product UI.

### Security is part of UX
HTTPS, secure session handling, secret boundaries, dependency security, error boundaries and recovery are not separate from experience quality. A trustworthy interface must make secure behavior the default while explaining meaningful security outcomes to the user.

### State and recovery contract
Every security-sensitive or consequential action must define its meaningful states: ready, processing, success, warning, failure, denied and recoverable where applicable. Error messages explain what happened, what it means and what the user can safely do next.

### Perspective contract
Every important Avenize surface should support the product perspective loop:

**See → Understand → Decide → Act → Learn → Improve**

- **See:** make the important signal recognizable.
- **Understand:** explain context, relationship and implication.
- **Decide:** expose the meaningful choice.
- **Act:** make the next action obvious and safe.
- **Learn:** preserve the result, history or feedback.
- **Improve:** feed the outcome back into the next business cycle.

The perspective loop is a product behavior standard, not a decorative marketing label.
