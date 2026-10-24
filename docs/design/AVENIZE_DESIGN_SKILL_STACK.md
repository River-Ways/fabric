# Avenize Design Skill Stack

**Status:** Governing review map  
**Effective:** 2026-10-06

This document maps external design/agent skill families into the existing Avenize design system. It does **not** create a competing design system.

## Authority order

Avenize constitutions and tokens remain authoritative. External skills are review lenses and execution/verification tooling only.

**Constitution → Design system → reference lens → implementation → runtime verification → legacy sweep → security gate**

## Reference and execution lenses

| Lens/tool | Primary use | Avenize output |
|---|---|---|
| Impeccable | Visual critique, polish, hierarchy, consistency | Concrete cleanup/refinement findings |
| UI/UX Pro Max | Pattern, typography, UX and product-pattern exploration | Candidate principles normalized into Avenize tokens/components |
| Emil Kowalski | Motion, timing, easing, interaction quality | Purposeful motion states with reduced-motion behavior |
| shadcn/ui | Component composition and implementation patterns | Avenize-native components, never an imported second visual identity |
| interaction-design | Affordances, feedback, transitions, state behavior | Explicit interaction/state contracts |
| interface-design | Hierarchy, controls, density, visual organization | Clear information architecture and component composition |
| web-design-guidelines | Accessibility, responsive behavior, semantic quality | Browser-verifiable accessibility/responsive checks |
| **UI Skills** | Focused UI craft/context selection for the smallest useful skill | Targeted implementation guidance without context bloat |
| **Chisel** | Structured prompt architecture and explicit success criteria | Repeatable agent tasks with objective definition-of-done |
| **Reticle** | Runtime perception and assertion against the actual running app | Evidence that the shipped UI behaves/looks as intended |
| **NVIDIA SkillSpector** | Pre-install security/supply-chain scanning for agent skills | Install gate for prompt injection, exfiltration, privilege, MCP/tool poisoning and dependency risk |

| Taste Skill | Distinctive art direction and anti-generic redesigns; use the local Avenize copy for eligible pages | Avenize-native design decisions with real-browser review |
| UI/UX Pro Max | Searchable UI/UX patterns, typography, palette, responsive, accessibility, interaction and chart guidance | Candidate patterns normalized into Avenize tokens/components; install only after SkillSpector review |
| Awesome Claude Design | Public `DESIGN.md` reference collection for exploring design-system directions | Extract principles only; never import another product's identity wholesale |
| Design Motion Principles | Context-aware motion creation and audit, frequency gate, reduced-motion and performance checks | Purposeful motion using Avenize motion tokens; install only after SkillSpector review |
| Design MD Chrome | Optional Chrome extension to extract reference-site styles into `DESIGN.md` / `SKILL.md` | Reviewed reference artifact; manual browser install only, never an Avenize runtime dependency |

## Activation routing

Use the narrowest relevant lenses; **at most three focused external design lenses per task**.

| Task | Primary lens | Supporting lens(es) |
|---|---|---|
| Marketing / public landing page | Taste Skill | UI/UX Pro Max; Awesome Claude Design reference |
| Authenticated dashboard, settings or business workflow | Avenize Design Intelligence | UI/UX Pro Max; canonical Avenize component/state contracts |
| Motion, transitions or micro-interactions | Design Motion Principles | Avenize motion tokens; UI/UX Pro Max |
| Redesign based on a reference site | Avenize Design Intelligence | Design MD Chrome if manually installed; Taste Skill only for eligible pages |
| Accessibility and responsive review | UI/UX Pro Max when installed | Avenize UX tests and browser verification |

**Availability honesty:** Taste Skill already has an Avenize-local entry at `.agents/skills/taste-skill/SKILL.md`. UI/UX Pro Max and Design Motion Principles are not considered installed merely because they are listed here; follow `docs/design/AVENIZE_DESIGN_SKILL_SETUP.md` and the SkillSpector gate. Awesome Claude Design is a reference collection. Design MD Chrome is an optional, manually installed browser extension. Never claim a skill or extension was loaded unless that was verified.

## Mandatory normalization

No external reference is implemented blindly.

1. Identify the principle or capability needed.
2. Check whether Avenize already has a token, primitive, component, agent skill or verification contract.
3. Extend the existing contract when possible.
4. Create a shared primitive only when behavior is genuinely reusable.
5. Use the narrowest UI Skills context necessary; do not load broad skill bundles unnecessarily.
6. Structure substantial agent tasks with explicit intent, constraints, implementation steps and acceptance criteria.
7. Verify desktop and mobile behavior against the real running surface.
8. Verify accessibility and reduced motion.
9. Sweep obsolete visual language from the affected surface.
10. Do not install third-party agent skills without a security review.

## Runtime verification rule

Reticle is the preferred runtime verification lens when available because it observes the actual running application rather than relying only on source inspection or screenshots.

A UI change is not considered visually closed from source review alone. Verification should cover:

- route loads successfully;
- intended navigation/action works;
- visual hierarchy and surface treatment are present;
- old/retired UI is absent;
- responsive behavior is correct;
- key interactive states are correct;
- console/runtime failures are absent or explained.

## Skill security rule

The requested third-party resources are catalogued in `docs/design/AVENIZE_DESIGN_SKILL_SETUP.md`. Listing a resource does not mean it has been installed. Do not bypass the pre-install SkillSpector review for UI/UX Pro Max or Design Motion Principles. Design MD Chrome is a manually installed optional browser extension, not a runtime dependency.


NVIDIA SkillSpector is a **pre-install gate**, not a replacement for sandboxing or normal application security.

Before adopting an external agent skill:

1. Scan the repository/URL/package with SkillSpector.
2. Review the risk score, severity and findings.
3. Reject skills with unresolved high-risk findings.
4. Record accepted exceptions/baselines explicitly.
5. Prefer static-only scanning when source contents must not leave the local environment; use LLM analysis only when the egress is acceptable.
6. Re-scan when the external skill materially changes.

SkillSpector itself must not be treated as proof that an installed skill is harmless; it is defense-in-depth.

## Avenize execution loop

For broad UI/UX work, use at most three focused design lenses at once.

**Chisel → UI Skills → Avenize implementation → Reticle verification → legacy sweep**

For external skill adoption:

**SkillSpector → review findings → approve/reject → install → Reticle/runtime verification**

The Avenize constitutions always outrank all external references.

## Legacy-zero rule

A redesign is not closed while an affected surface still contains:

- retired logos or marks;
- obsolete animation systems;
- duplicate component patterns;
- stale typography/color treatment;
- legacy copy that contradicts current product positioning;
- one-off visual hacks that bypass Avenize tokens;
- decorative UI without product meaning;
- old navigation/shell variants that compete with the current design.

## Evidence standard

Every design closeout should identify:

- files/components changed;
- design principles applied;
- external lenses used;
- legacy patterns removed;
- browser/runtime routes or surfaces verified;
- mobile behavior verified;
- accessibility checks performed;
- security checks performed for newly adopted skills;
- remaining findings, if any.

## Relationship to existing governance

This stack is subordinate to:

- `AVENIZE-DESIGN-CONSTITUTION.md`
- `AVENIZE-BRAND-CONSTITUTION.md`
- `DESIGN.md`
- `docs/design/AVENIZE_DESIGN_REFERENCE_REGISTRY.md`
- `.agents/skills/avenize-design-intelligence/SKILL.md`
