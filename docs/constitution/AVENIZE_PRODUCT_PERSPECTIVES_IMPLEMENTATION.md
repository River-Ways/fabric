# Avenize Product Perspectives — Implementation Contract v2

The perspectives are implemented as product behaviors, not visible personas. The system should embody them.

| Perspective | Concrete Avenize behavior |
|---|---|
| Customer value | Business Brief, value-based feature discovery, outcome-oriented action labels |
| Product simplicity | Experience Context, progressive complexity, Recommended view, one primary next action |
| First principles | Relationship Flow and connected business objects rather than isolated module views |
| Memorable positioning | Business-home language and the visual business-operating-system shell |
| Management | Business Brief: happening → matter → next; Today's Digest |
| Human-centered usability | Plain-language labels, contextual actions, responsive/reduced-motion behavior |
| Continuous improvement | Decision Review → actual outcome → learning → Organizational Memory |
| Experience design | Recognize → Understand → Decide → Act → Learn → Implement → Improve across dashboard flows |
| Customer obsession | Feature discovery uses the customer's own data to explain why a capability matters |
| Craft | Shared visual-card, state, typography, focus, loading and interaction primitives |
| Jobs-to-be-done | Quick actions and feature discovery route users directly to the job they need to complete |
| Execution | Actions route into tasks, CRM, finance, inventory and project workflows |
| Business-owner reality | Owner-facing surfaces prioritize business state, attention, decisions and next actions |
| Customer listening | Customer evidence, support friction, workflow observation and post-release follow-up inform product decisions |
| Customer continuity | Onboarding, first value, adoption, support, retention and exit form one accountable customer lifecycle |
| Strategic focus | Every material initiative states its customer evidence, opportunity cost, accountable owner and stop/continue criteria |
| Sustainable operations | Hiring, vendor and growth decisions account for capability, total cost, service capacity and customer impact |

## Product loop

**Recognize → Understand → Decide → Act → Learn → Implement → Improve**

Every new owner-facing capability should identify which stage it serves and how it hands off to the next stage.

## Dashboard contract

The authenticated home progressively answers:
1. What is happening?
2. What changed?
3. Why does it matter?
4. What needs attention?
5. What should I do next?
6. What happened after I acted?

The Business Brief is the first implementation of this contract. It must remain concise, data-backed and actionable.

## Quality gates

- No hard-coded business facts presented as current state.
- No recommendation without an understandable reason or source signal.
- No critical action without a clear destination.
- No new module surface without a defined customer job.
- No complexity added merely to expose internal system capability.
- Accessibility, localization, responsive behavior and reduced-motion behavior remain mandatory.
- No material product direction without customer evidence or a documented urgent-risk exception.
- No customer lifecycle stage without an accountable owner and a meaningful exit condition.
- No retention or health claim without a defined, privacy-appropriate source and denominator.
- No major initiative without explicit opportunity cost, acceptance evidence and a review date.

## Customer-first operating reference

The cross-functional operating controls for customer discovery, the first 90 days, customer retention, support ownership, investment discipline, hiring, cost decisions, distribution capacity and stop conditions are defined in `docs/constitution/AVENIZE_CUSTOMER_FIRST_OPERATING_DOCTRINE.md`.

That doctrine is an implementation-layer operating standard. It does not supersede the Product Constitution and does not claim that the listed runtime capabilities are already implemented.

## Implementation rule

A perspective is not considered implemented merely because it appears in this document. It requires:

1. a real user-facing behavior;
2. real business data where applicable;
3. a clear action or outcome;
4. shared Avenize visual language;
5. localization/accessibility/reduced-motion compatibility;
6. production verification.

## Current closeout focus

The decision-learning loop is now actionable from the Dashboard. Organizational Memory uses the canonical decisions model for recent decisions, and legacy perspective-critical surfaces are being migrated to the shared visual-card language.

The remaining validation is rendered/browser verification of these surfaces; code presence alone is not treated as completion.
