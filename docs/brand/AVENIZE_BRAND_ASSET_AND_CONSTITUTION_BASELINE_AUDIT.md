# Avenize Brand Asset & Constitution Baseline Audit

**Status:** Initial source-level audit — rendered verification pending  
**Date:** 2026-12-16  
**Repository:** River-Ways/fabric  
**Branch inspected:** `brand/pre-market-evolution-2`  
**Purpose:** Record the existing identity assets and conflicts before exploration or replacement.  
**Important:** This is not a visual approval, legal clearance, full repository scan or production audit.

---

## 1. Executive finding

Avenize has multiple generations of brand authority and implementation rules. The latest pre-market strategy and newly established Brand Standard point toward a broader people-centred identity, but older design governance and automated checks still enforce legacy business-focused wording and selected visual assumptions.

**The first critical task is authority reconciliation—not logo replacement or palette selection.**

No production asset has been changed by this audit.

## 2. Documents and authority map

| Document | Current observed position | Audit finding |
|---|---|---|
| `docs/brand/AVENIZE_BRAND_STRATEGY_EVOLUTION_2.0.md` | Pre-market strategic direction; active working authority | Proposes Make More Possible; broader audience; Clarity in Motion retained as experience principle |
| `docs/brand/AVENIZE_BRAND_STANDARD_1.0.md` | Strategic standard; approved working direction | Defines The Home of Human Progress as strategic territory |
| `docs/brand/AVENIZE_VISUAL_IDENTITY_STANDARD_1.0.md` | Proposed working standard | Correctly keeps final logo and palette open |
| `AVENIZE-BRAND-CONSTITUTION.md` | Version 4.0; says strategy evolution 2.0 is strategic authority | Must be checked against the Brand Standard 1.0; currently expresses Make More Possible and Clarity in Motion |
| `Avenize-Brand-Guidelines.md` | Version 4.0; visual lock pending audit | Treats Make More Possible as proposed and visual identity as pending |
| `docs/constitution/AVENIZE_DESIGN_CONSTITUTION.md` | Version 3.0 dated 2026-09-17 | Contains legacy positioning and hard-coded palette/type rules |
| `scripts/check_brand_constitution.py` | Runtime/release gate | Still hard-codes legacy brand line, product category, neutral-first values and Hanken requirements |
| `docs/design/AVENIZE_BRAND_MARK_SYSTEM.md` | Temporary canonical mark documentation | Explicitly calls the layered mark temporary |

### 2.1 Strategic authority conflict — critical

The Brand Standard 1.0 states **The Home of Human Progress** as the governing strategic territory. The Strategy Evolution 2.0 file calls itself the active working authority and defines the proposed master line, purpose, promise and audience architecture, but does not use that same territory as its governing brand definition. The Brand Constitution v4.0 points to Strategy Evolution 2.0 as strategic authority.

These documents need one explicit hierarchy and a reconciled definition of:
- Strategic territory.
- Purpose.
- Promise.
- Master line.
- Brand essence / experience principle.
- Product descriptor.
- Audience architecture.

Do not silently treat these different layers as synonyms. Do not resolve the conflict by inventing another positioning. Record a single decision and update downstream documents only after explicit approval.

## 3. Existing logo and mark inventory

| Asset | Observed implementation | Status |
|---|---|---|
| `src/components/AvenizeMark.tsx` | React SVG mark; three interlocking/layered planes; brand and mono variants | Temporary implementation; final approval not evidenced |
| `public/brand/avenize-mark.svg` | Three-plane mark using navy and blue-to-cyan gradient | Temporary asset |
| `public/brand/avenize-mark-mono.svg` | Single-colour currentColor variant | Temporary variant |
| `public/logo.svg` | Content SHA matches `public/brand/avenize-mark.svg` in inspected branch | Duplicate symbol asset; no separate wordmark visible in file |
| `public/favicon.svg` | White rounded background and the same layered symbol | Temporary favicon treatment |

The current mark system document describes the symbol as three geometric planes and lists temporary mark colours:
- Navy `#0B1F44`
- Blue `#086CFF`
- Cyan `#0ED7FF`

These are inventory observations, not recommended or approved future brand colours. The mark should be tested for distinctiveness, meaning, recognition, silhouette, small-size performance, monochrome use and similarity risk before any long-term approval.

## 4. Colour and theme baseline

Observed source-level foundations include:
- `src/styles/avenize-brand-final.css`: neutral-first core runtime values, including black/white/grey surfaces and separate semantic success, warning, danger and information tokens.
- `src/styles/avenize-visual-system.css`: semantic design-system layer using the current tokens.
- `src/lib/BrandingContext.tsx`: workspace branding defaults and runtime CSS variable mapping, including configurable primary/accent/background/surface/text values.
- Temporary mark SVGs: hard-coded navy/blue/cyan identity values.
- Workspace branding defaults observed in code: primary `rgb(6, 74, 143)`, accent `rgb(22, 138, 85)`.

Implications:
1. There is no evidence yet that the master brand colour system and product semantic system have been comprehensively reconciled.
2. Customer/workspace colours are a separate customisation layer and must not be mistaken for master-brand decisions.
3. The old mark palette must not be inherited as the future palette.
4. Neutral-first styling is an implementation baseline, not an automatic final brand identity.
5. A future palette must be tested in semantic UI roles, data visualisation, themes and customer customisation—not merely as a logo swatch.

## 5. Typography baseline

Observed:
- `src/styles/avenize-brand-final.css` uses Hanken Grotesk Variable as `--av-font-sans` and `--av-font-numeric`.
- `src/styles/avenize-visual-system.css` uses Hanken Grotesk Variable as product type, with Georgia as an editorial fallback and system monospace for code/data contexts.
- `scripts/check_brand_constitution.py` requires Hanken Grotesk Variable and pins the font package version.
- `docs/constitution/AVENIZE_DESIGN_CONSTITUTION.md` mandates Hanken as the single typeface.

Hanken is a current working baseline, not a final selection by the new qualification process. Audit its actual files, license, glyph coverage, variable axes, numerical legibility, rendering, performance, fallback behaviour and global language coverage. Compare alternatives on equivalent specimens before retaining or replacing it.

## 6. Verbal and metadata baseline

The inspected `index.html` currently contains:
- Title: `Avenize — The Business Operating System`
- Description: “Avenize is the Business Operating System for bringing people, customers, money and work together and moving the business forward.”
- Keywords include “the avenue for business” and business software terms.
- Open Graph title also uses “The Business Operating System”.
- Open Graph description begins “A clearer way to run your business.”

This is inconsistent with the wider audience ambition in the newer strategic material. Metadata and public messaging should be reconciled after the strategic authority and product descriptor are settled. Do not change public-facing metadata in this audit.

## 7. Automated enforcement conflict — critical

The inspected `scripts/check_brand_constitution.py` still:
- Describes the gate as protecting the v3 identity and “The Avenue for Business”.
- Requires `The Avenue for Business` in `index.html`.
- Requires `The Business Operating System` in `index.html`.
- Requires Hanken Grotesk Variable and its package version.
- Requires neutral-first CSS fragments including `--av-primary: #111111`.
- Prohibits selected purple/violet runtime tokens.
- Checks Cloudflare/Vercel deployment safeguards.

The visual design constitution v3 also asks every new screen to feel like “The Avenue for Business”, and hard-codes a neutral-first palette and Hanken-only typography.

This creates a risk: a future evidence-approved identity could fail CI because automated checks still encode legacy identity choices. Conversely, simply removing those checks would weaken release governance.

Required response:
- Separate brand strategy assertions from technical/release safeguards.
- Keep accessibility, token discipline, deployment safeguards and runtime integrity checks.
- Replace hard-coded visual preferences only after new identity decisions are approved.
- Add checks for approved asset IDs, semantic tokens, required variants and accessibility evidence.
- Ensure the gate validates the current approved standard rather than a retired one.

No checker or CI behaviour has been changed in this audit.

## 8. Known gaps and unverified items

The following are not yet certified by this source-level review:
- Complete repository-wide asset and colour inventory.
- All font files, package licences and third-party font usage.
- All logo/wordmark lockups and rendered usage.
- Complete social, email, document, presentation and campaign assets.
- Full list of CSS colour literals and semantic-token overrides.
- Actual runtime behaviour of workspace custom branding.
- Rendered screenshots across routes, roles, mobile and desktop.
- Dark theme and contrast compliance across all important components.
- Data visualisation colour and non-colour differentiation.
- Trademark and design similarity clearance.
- User research, audience recognition, comprehension and preference.
- Current production deployment assets and cache state.

Search results and selected source files are not proof of full runtime or production behaviour.

## 9. Prioritised next actions

| Priority | Action | Exit evidence |
|---|---|---|
| P0 | Reconcile strategic authority between Strategy Evolution 2.0 and Brand Standard 1.0 | One approved hierarchy and exact governing statements |
| P0 | Map all brand constitution and design-gate dependencies | File-by-file conflict register |
| P1 | Complete repository asset and token inventory | Searchable asset register with file paths and owners |
| P1 | Capture rendered baseline across marketing and product | Dated screenshots and route/role coverage |
| P1 | Audit typography files, licensing and glyph coverage | Font evidence report |
| P1 | Research competitive visual landscape | Category matrix and distinctiveness observations |
| P2 | Develop distinct identity territories | Comparable concept set |
| P2 | Prototype and test colour/logo/type systems | Matched specimens, scores and feedback |
| P2 | Trademark and usage-rights review | Search evidence and professional clearance plan |
| P3 | Approve final identity | Explicit approval record |
| P3 | Plan controlled implementation | Asset/token migration, tests and rollback plan |

## 10. Safeguards

- Preserve current production assets while the research is open.
- Do not silently change brand line, logo, palette, fonts or public metadata.
- Do not merge or deploy identity changes as part of this audit.
- Do not treat a source-code search or successful build as rendered visual validation.
- Protect Customer One readiness and codebase stability from unrelated identity changes.
- Follow **FIX → VERIFY → INDEPENDENTLY VALIDATE → CERTIFY → CLOSE** for implementation defects.

**Audit conclusion:** Avenize has enough existing material to begin a rigorous identity programme, but its authority hierarchy and enforcement rules must be reconciled before any final identity is selected.
