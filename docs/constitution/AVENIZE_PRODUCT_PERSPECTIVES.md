# Avenize Product Perspectives — v1

Status: Active product implementation layer

Avenize uses external perspectives as design tests, not as personalities to imitate.

| Perspective | Product rule |
|---|---|
| Customer value | Every major feature must reduce delay, effort, uncertainty or missed opportunity and make the desired business outcome clearer. |
| Product simplicity | Complexity belongs in the system, not in the user's head. Prefer one clear next action over exposing every capability at once. |
| First principles | Model the business around durable primitives and relationships rather than reproducing disconnected software categories. |
| Memorable positioning | The product should be easy to describe and recognize: a visual business operating system that helps people see, understand and improve the business. |
| Management | Owner-facing surfaces answer what is happening, what matters, what needs a decision and what should happen next. |
| Human-centered usability | A first-time user should be able to infer what an object, control and next action means without training. |
| Continuous improvement | Actions should produce outcomes that can be measured and used to improve future recommendations and workflows. |
| Experience design | Product journeys deliberately move the user from uncertainty to clarity to confidence to action. |
| Customer obsession | Time-to-value matters. Avenize becomes more useful as it learns the business without forcing the customer to manage the complexity. |
| Craft | Copy, spacing, interaction states, loading, errors and transitions are part of the product, not polish after the product. |
| Jobs-to-be-done | Features map to a real customer job rather than existing because another SaaS product has the feature. |
| Execution | Insights connect to actions, owners, deadlines and evidence of completion where the workflow supports it. |
| Business-owner reality | The final test is whether the owner can understand the business and make a better decision faster. |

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

## Named perspective implementation matrix

These perspectives are product design tests, not personas or instructions to imitate a public figure. The test is whether the underlying product principle is visible in the shipped experience.

| Perspective | Design test | Required product expression |
|---|---|---|
| Alex Hormozi | Value, clarity, outcome | Show the business outcome, reduce friction, make the next valuable action obvious, and avoid feature-first presentation. |
| Steve Jobs | Simplicity, focus, coherence | Remove unnecessary choices, protect hierarchy, make the core experience immediately understandable, and keep the system visually coherent. |
| Elon Musk | First principles, systems | Connect business objects and workflows around durable primitives instead of reproducing disconnected SaaS categories. |
| Donald Trump | Direct communication, positioning, attention | Use short, concrete language, strong hierarchy and unmistakable calls to action; never let visual theatrics replace evidence. |
| Jeff Bezos | Customer obsession, scale | Absorb complexity in the system, shorten time-to-value, personalize useful surfaces, and automate repetitive coordination. |
| Dieter Rams | Discipline, restraint | Every surface needs a job; remove decoration, duplication and unnecessary controls. |
| Walt Disney | Experience journey | Move the user deliberately from uncertainty → clarity → confidence → action, with warmth in onboarding, empty states and meaningful transitions. |
| Reed Hastings | Simplification, personalization | Adapt the information density and entry point to the user's role, business size and active needs without fragmenting the core product. |
| Satya Nadella | Platform, ecosystem | Keep integrations, meetings, data and external tools connected to the same business context rather than creating parallel experiences. |
| Peter Drucker | Management effectiveness | Owner surfaces connect objectives → metrics → decisions → execution → results. |
| W. Edwards Deming | Continuous improvement | Actions produce outcomes; outcomes feed learning, organizational memory and future recommendations. |
| Don Norman | Human-centered usability | Clear affordances, plain terminology, recoverable errors, useful empty states, progressive disclosure and intentional mobile behavior. |
| Clayton Christensen | Jobs-to-be-done | Every major capability must correspond to a real business job and expose that job before its technical feature set. |
| Sheryl Sandberg | Execution, organizational scale | Make ownership, deadlines, handoffs, approvals and completion evidence visible where the workflow requires them. |
| Paul Graham | Velocity, user feedback | Reduce time between intent and useful action; capture feedback from real usage and keep workflows lightweight. |
| Jony Ive | Product coherence | Typography, controls, icons, spacing, motion and object behavior must feel like one product across web and mobile. |

### Five highest-leverage perspective gates

1. **Drucker:** objectives → metrics → decisions → execution → results.
2. **Norman:** affordances, terminology, navigation, states, recovery and mobile UX.
3. **Deming:** recognize → understand → decide → act → learn → implement → improve.
4. **Disney:** the emotional journey from overwhelmed → clear → confident → moving forward.
5. **Bezos:** time-to-value, automation, personalization and scalable complexity absorption.

### Implementation rule

A perspective is not considered implemented because its principle exists in documentation. It must be observable in the shared UI system and at least one representative end-to-end workflow. The closeout therefore requires:

- shared visual tokens and primitives;
- business-object hierarchy and relationship visibility;
- role-aware information density;
- explicit action/recovery affordances;
- module recognition without relying on color alone;
- purposeful motion with reduced-motion support;
- outcome/learning feedback;
- mobile-first compositions;
- representative Dashboard, CRM, Finance, Projects, HR and Sarah surfaces using the same system.
