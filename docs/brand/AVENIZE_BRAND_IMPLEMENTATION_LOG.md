# Avenize Brand Implementation Log

**Date:** 2026-12-16  
**Repository:** `River-Ways/fabric`  
**Branch:** `brand/pre-market-evolution-2`  
**Release state:** Working-branch changes only; no merge or production deployment.

## Objective

Begin implementation of the evidence-led Avenize brand system while keeping all unapproved visual identity choices open. The governing strategic territory is **The Home of Human Progress**.

## Changes implemented

| Area | Change | Evidence |
|---|---|---|
| Brand authority | Set Brand Standard 1.0 as the strategic source of truth; Strategy Evolution 2.0 is supporting rationale and validation detail | `AVENIZE-BRAND-CONSTITUTION.md`; `docs/brand/AVENIZE_BRAND_STRATEGY_EVOLUTION_2.0.md` |
| Brand guidelines | Aligned purpose and promise with Brand Standard 1.0; clarified that no palette or typeface is automatically selected | `Avenize-Brand-Guidelines.md` |
| Product design governance | Replaced legacy business-only and fixed visual assumptions with human-progress, evidence-led design rules; retained semantic tokens, accessibility, numerical integrity, responsive design, customer-brand isolation and production safeguards | `docs/constitution/AVENIZE_DESIGN_CONSTITUTION.md` |
| Brand CI gate | Removed hard-coded legacy tagline, category, exact palette and exact typeface approval assumptions; now checks semantic token roles, governing standard, stylesheet entrypoint and Cloudflare/Vercel release safeguards | `scripts/check_brand_constitution.py` |
| Design drift gate | Removed purple-family prohibition so no colour family is excluded before research; retained hard-coded colour drift detection and distracting bounce-animation detection | `scripts/check_design_constitution.py` |

## Decisions now established

- Selected creative hierarchy: D (The Intelligent Advantage) is the foundation; C (The Future of Possibility) supplies controlled creative influence; B (The Human Connection) is the intended emotional outcome.
- Selected working colour direction and values: Intelligent Aubergine `#342B40`, Creative Violet `#685A91`, Human Coral `#D87866`, Possibility Amber `#D8A96A`, Warm Ivory `#F3EDE5`, Grounded Ink `#211C25`. Contrast and full-system certification remain pending.
- **Typeface decision closed:** Manrope Variable is the primary Avenize typeface; IBM Plex Mono is the restricted numerical/technical companion. Both are published under SIL Open Font License 1.1; licence notices must accompany bundled files. Manrope's documented coverage includes Latin/Latin Extended, Cyrillic/Cyrillic Extended, Greek and Vietnamese, not every world script. Script-specific fallbacks, currency/glyph checks (including ₦), exact asset pinning, rendering and performance remain implementation acceptance checks. Typeface choice is not to be reopened absent material evidence of failure.
- Option D is the selected logo foundation. Its exact silhouette must be preserved; the original reference artwork is still needed before exact geometry can be refined.
- “The Home of Human Progress” remains the brand territory and “Make More Possible” is the selected master brand line.

## Decisions intentionally not made

- No final logo artwork, custom wordmark or app icon has been created or approved.
- No claim of palette accessibility certification has been made.
- No font licence/glyph audit has been certified.
- No live website metadata or marketing copy changed.
- No production CSS palette, logo, favicon or app icon replaced.
- No workspace/customer branding behaviour changed.

## Verification status

**Source verification:** The changed files were fetched back from the target branch after updates. Their current contents and blob SHAs were confirmed.

**Automated execution:** Not run in this session. The repository test suite, Python brand gate, design drift gate, build, CI workflows and rendered browser QA remain unverified.

**Production verification:** Not performed. No production deployment or configuration change was made.

## Required next steps

1. Run the Python syntax check and both brand/design constitution gates in the repository environment.
2. Run relevant unit tests, type checks and production build.
3. Inspect CI results and fix any compatibility issues.
4. Complete the asset, font, colour-token and route inventory.
5. Obtain and inspect the original Option D logo reference; refine that silhouette rather than inventing a replacement.
6. Build controlled, non-production specimens using the selected palette and type direction.
7. Calculate contrast and validate light/dark themes, charts, responsive layouts and multilingual typography.
8. Capture rendered evidence across marketing, onboarding and app roles.
9. Obtain explicit approval before replacing production identity assets.

## Quality control

**FIX → VERIFY → INDEPENDENTLY VALIDATE → CERTIFY → CLOSE**

The work remains open until automated checks pass, rendered evidence is captured and the final identity has been explicitly approved.


## Repository asset inventory — first pass

The following working-branch files were fetched and inspected. This is a source-level inventory, not rendered browser verification.

| Asset | Finding | Decision |
|---|---|---|
| `public/logo.svg` | Three layered planes using legacy navy and blue/cyan gradient | Preserve; not assumed to be the selected Option D reference |
| `public/brand/avenize-mark.svg` | Same three-plane SVG content as `public/logo.svg` | Preserve pending canonical asset consolidation |
| `public/brand/avenize-mark-mono.svg` | Monochrome version of the same three-plane geometry | Preserve pending logo decision |
| `public/favicon.svg` | Three-plane geometry with a white rounded-square background and legacy colours | Preserve pending logo decision |
| `src/components/AvenizeMark.tsx` | React implementation of the three interlocking planes; comment describes connected business structure | Legacy working mark; do not silently relabel it as Option D |
| `src/styles/avenize-brand-final.css` | Runtime currently uses Hanken Grotesk Variable, neutral/black surfaces and existing semantic tokens | No palette or font replacement made |
| `src/styles/avenize.css` | Canonical global stylesheet imports the runtime brand layer | Keep production-facing stylesheet unchanged until palette and visual regression checks pass |

**Important reference gap:** The original Option D concept image is not present among the inspected repository assets. The current three-plane mark cannot be assumed to be Option D. Its geometry must not be changed or claimed as the approved logo until the user-provided Option D reference can be inspected.

**Implementation safeguard:** The selected aubergine/violet/coral/amber/ivory/ink palette and Manrope + IBM Plex Mono type direction have been recorded in the visual identity standard, but have not been inserted into the imported runtime stylesheet. This avoids changing the live application appearance before contrast certification, rendered review and explicit release approval.


## Typeface decision closure — 2026-12-16

**Decision:** Manrope Variable is the primary Avenize typeface. IBM Plex Mono is the numerical/technical companion, used selectively rather than as a general UI font.

**Research evidence:**
- Google Fonts records Manrope as SIL Open Font License 1.1 and lists Latin, Latin Extended, Cyrillic, Cyrillic Extended, Greek and Vietnamese subsets, with a variable weight axis of 200–800. Source: https://github.com/google/fonts/blob/main/ofl/manrope/METADATA.pb and https://github.com/google/fonts/blob/main/ofl/manrope/OFL.txt
- IBM states that IBM Plex is available under the SIL Open Font License 1.1 and documents the family, language variants and web font packages. Sources: https://github.com/IBM/plex and https://www.ibm.com/design/language/typography/typeface/
- IBM's published Plex materials identify IBM Plex Mono as the monospaced family; the actual production font file still needs glyph-level validation, including the naira sign (₦).

**What this closes:** The brand typeface selection. Manrope + IBM Plex Mono are now the governing direction; Hanken Grotesk is legacy and is not the selected future primary face.

**What remains before implementation certification:** retain OFL notices, pin exact versions, verify actual bundled glyphs and currency symbols, create script-specific fallback and RTL rules, test shaping and layout in supported languages, measure font loading/performance, and complete rendered accessibility/visual QA. These are implementation checks, not open typeface-selection questions.

**Scope safeguard:** No runtime font files, CSS stacks, website styles or production interfaces were changed by this decision record.


## Brand signature and Option E evaluation — 2026-12-16

**Typeface:** Selection is closed: Manrope Variable is primary; IBM Plex Mono is the selective numerical/technical companion. Remaining work is implementation certification only.

**Signature system documented:** Option D geometry remains the core mark and must be preserved against the original reference. The wordmark is a custom asset, not simply the product name set in Manrope. The identity is to be recognised through the coordinated mark, wordmark, graphic behaviour, colour behaviour, composition and purposeful motion.

**Option E — The Bold Original:** Recorded as an exploratory influence only, not an approved identity or replacement for D. E may be evaluated for distinctive expressive treatment, graphic language and composition. It must not alter D's underlying silhouette or compromise clarity, trust, accessibility or usability. Side-by-side specimens and explicit rejection criteria are required before any approval.

**Current status:** The identity signature is specified at the system level; original Option D artwork is still required for geometry-level refinement. No final artwork, runtime assets, production CSS or live interface has been changed.

