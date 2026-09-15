# Avenize Global Product Design Constitution

**Status:** Canonical redesign standard
**Scope:** Marketing, authenticated product, mobile, desktop, workflows, AI, states, accessibility, localization

## 1. Product thesis
Avenize is the operating interface for a business. It must make the state of a business understandable, the next move obvious, and execution easy without requiring users to understand the underlying system.

## 2. Reference principles
- **Raylight app:** smart defaults, templates, direct manipulation, progressive complexity, live feedback, high ceiling.
- **Apple HIG:** clarity, consistency, accessibility, feedback, user control, recovery.
- **Raycast:** speed, command-first discovery, keyboard actions, compact navigation.
- **Notion:** calm workspace, flexible organization, contextual depth.
- **Linear:** operational precision, workflow states, density, speed.
- **ChatGPT:** natural-language access to complex capabilities and contextual actions.
- **Claude:** calm, readable, non-performative intelligence.
- **Nike:** confident brand expression and purposeful emotional hierarchy.

These are references, not visual templates. Avenize must remain visually and behaviorally distinct.

## 3. Avenize interaction loop
Every important workflow follows:

**SEE → UNDERSTAND → DECIDE → ACT → CONFIRM → LEARN**

The interface should expose only the next useful layer until deeper detail is requested.

## 4. Business State model
Major surfaces use:

**STATE → SIGNAL → CONTEXT → ATTENTION → NEXT MOVE → RESULT**

Facts must be distinguishable from interpretation. Human context must never be presented as a certainty when the data does not establish it.

## 5. Navigation
Primary navigation follows user intent, not database modules. Deep capabilities remain discoverable through contextual navigation, search and command actions.

Users must be able to reach common actions without learning the application architecture.

## 6. One primary action
Every screen has one dominant objective and one visually dominant primary action. Secondary actions remain quieter. Destructive actions are explicit and recoverable where possible.

## 7. Progressive complexity
The first useful action must be simple. Advanced controls appear only when relevant. Power users must retain access to depth without forcing that depth on everyone.

## 8. Direct manipulation
Where the task benefits from visual organization, users may reorder, pin, group, expand, collapse or otherwise manipulate information directly. Direct manipulation never replaces accessible keyboard and form alternatives.

## 9. State truthfulness
Every meaningful action has visible idle, processing, success, failure and recovery states. Toasts supplement persistent state; they never substitute for it.

Never fabricate metrics, trends, AI confidence, activity or business outcomes.

## 10. Human-centered business intelligence
Avenize measures business performance without turning business signals into unsupported judgments about people.

Use:
**Observed fact → relevant context → possible implication → action**

Never:
**Metric → diagnosis of a person**

## 11. Forms
Labels remain visible. Validation is local and timely. User-entered data survives recoverable failures. Defaults are helpful but consequential decisions require explicit confirmation.

## 12. Empty states
Every empty state explains:
1. what the surface is,
2. why it is empty,
3. what the user can do next.

A valid zero state may say that nothing needs attention.

## 13. Errors
Errors use human language, protect user work, provide recovery and optionally expose technical detail to authorized users.

## 14. Accessibility
Keyboard access, semantic controls, visible focus, contrast, non-color status, screen-reader names, focus management, reduced motion and touch targets are design-system requirements, not late QA.

## 15. Responsive behavior
Mobile is a first-class composition. Desktop layouts are not compressed onto phones. Tables become task-oriented records where appropriate. Content hierarchy determines responsive transformation.

## 16. Internationalization
Core UX must not assume Nigeria, a currency, date format, timezone, week start, tax model, language or writing direction. Locale is configuration.

## 17. Visual language
Raylight defines Avenize visual physics: depth, light, surfaces, motion and tactile response. Brand expression remains restrained inside the product.

Avoid decorative gradients, ornamental animation, excessive glass, excessive cards and AI theatre.

## 18. Motion
Motion explains state change, spatial relationship or interaction feedback. No animation exists solely to impress.

## 19. AI/Sarah
Sarah is an intelligence layer over the product, not a replacement for the product. She should answer, explain evidence, surface relevant UI and execute authorized actions. She must not invent certainty or pretend to have emotions.

## 20. Search and command
Global search should find objects. Command search should perform actions. Natural language can bridge the two.

## 21. Role adaptation
Roles change priority and depth, not the fundamental interaction grammar. The same business state can be viewed through owner, manager, employee, sales, finance or HR lenses.

## 22. Component discipline
One canonical component should represent each interaction pattern. Variants are tokenized. Page-specific visual inventions require a documented product reason.

## 23. Quality gates
A redesigned surface is not complete until it passes:
- functional correctness
- responsive integrity
- accessibility checks
- loading/empty/error/success states
- keyboard/focus behavior
- localization tolerance
- visual consistency
- real production verification where deployment is involved

## 24. The five-second test
A user should be able to identify within approximately five seconds:
- where they are,
- what is happening,
- what matters,
- what they can do,
- what happens next.

## 25. North-star statement
> **Avenize should be easy to enter, fast to operate, calm under complexity, intelligent when the path is unclear, and trustworthy when the decision matters.**
