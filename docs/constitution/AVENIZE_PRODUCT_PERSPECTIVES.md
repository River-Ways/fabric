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
