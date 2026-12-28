# Avenize Experience Engineering Constitution (AEEC)

**Version:** 1.0  
**Status:** Proposed governing framework — draft for review  
**Scope:** Avenize public website, authenticated web application, mobile web, installable PWA, native wrappers, onboarding, lifecycle communications and shared experience systems.

## 1. Purpose

Avenize must make running a business feel clearer, lighter and more manageable. The website must help the right people understand the product, trust it and take an informed next step. The application must help people understand their business, complete meaningful work and confidently return when there is something useful to do.

The experience should be compelling because it delivers recurring value—not because it exploits attention, anxiety, social pressure or compulsive behaviour.

**North star:** Make the complexity invisible. Help every user answer:
1. Where am I?
2. What matters now?
3. What can I do next?
4. Did my action work?
5. Can I trust the result?

## 2. Governing principles

1. **Clarity before decoration.** Visual richness must never obstruct comprehension or task completion.
2. **Value before attention.** Optimise for useful outcomes and earned return visits, not raw session duration.
3. **Consistency without uniformity.** Shared design language; workflows adapted to their real jobs.
4. **Human language before system language.** Explain business outcomes, not implementation details.
5. **Truthful feedback.** Never imply a save, payment, message, permission change or other transaction succeeded before authoritative confirmation.
6. **Progress without pressure.** Make progress visible without shame, artificial scarcity or manipulative streaks.
7. **Accessible by default.** Accessibility is part of the implementation, not a finishing pass.
8. **Performance is experience.** A beautiful screen that is slow, unstable or unreliable is not high quality.
9. **Privacy by design.** Collect only what is needed; explain personalisation and provide control.
10. **Evidence over assertion.** No standard is certified merely because it is documented or committed.

## 3. Website and product experience objectives

### 3.1 Public website: understand, trust, decide

The public experience should:
- Explain who Avenize serves, the business problems it addresses and the outcomes it enables.
- Show the product in credible, current, representative contexts; never fabricate customer logos, testimonials, metrics or endorsements.
- Make pricing, scope, limitations, security posture and onboarding expectations understandable.
- Establish a clear narrative: problem → understanding → product proof → value → trust → next step.
- Provide clear, consistent routes to explore, contact, sign up and recover from errors.
- Work exceptionally well on mobile, low-bandwidth connections and assistive technology.
- Preserve campaign attribution only with appropriate consent and privacy controls.
- Avoid dark patterns, false urgency, obstructive pop-ups and deceptive CTA hierarchy.

**Website success measures:** qualified visits, meaningful product exploration, CTA comprehension, signup completion, verified account completion, conversion quality, accessibility, performance and trust feedback. Bounce rate and time-on-page are diagnostic metrics, not goals by themselves.

### 3.2 Authenticated app: orient, act, progress, return

The app should:
- Open with a useful orientation, not an indiscriminate wall of metrics.
- Surface important exceptions, pending decisions, commitments and next actions with context.
- Connect customers, money, people, projects, tasks and work into understandable business relationships.
- Make frequent work efficient and rare/complex work understandable.
- Preserve context and unfinished work safely.
- Make progress visible and help users resume without reconstructing their history.
- Offer relevant guidance at the moment it is useful, with user control.
- Make notifications actionable, proportionate, configurable and easy to quiet.
- Provide a satisfying stopping point: users should know what is handled and what can wait.

**App success measures:** task success, time-to-completion, first-value time, workflow completion, error/recovery rate, meaningful weekly return, successful resumption, user-reported confidence and support burden. Screen time, notification opens and daily streaks must not be treated as standalone success measures.

## 4. Ethical engagement and retention standard

Avenize should earn a place in the user's routine through dependable business value.

### Required experience loop
1. **Cue:** a meaningful, explainable business event or user-chosen reminder.
2. **Orientation:** show why it matters and its source/time context.
3. **Action:** provide the shortest safe route to resolve, delegate, schedule or dismiss it.
4. **Feedback:** report the actual authoritative result and any remaining work.
5. **Progress:** update the relevant business object and show what changed.
6. **Return:** retain useful history and context so the next visit begins intelligently.

### Approved engagement patterns
- User-configurable daily/weekly business summaries.
- Actionable reminders tied to real deadlines, events or user-defined schedules.
- Persistent but dismissible work queues for genuinely outstanding items.
- Saved views, recent work and resumable drafts.
- Relevant recommendations with a reason, evidence/source and dismissal control.
- Milestones that represent real progress.
- Contextual education that can be skipped, revisited and disabled where appropriate.
- Clear "nothing needs your attention" states that let users leave confidently.

### Prohibited patterns
- Fake urgency, fake scarcity, fabricated activity or misleading counters.
- Shame-based streaks, loss aversion traps or punitive inactivity messaging.
- Infinite feeds or deliberately fragmented workflows designed to prolong sessions.
- Notification spam, forced opt-ins or repeated prompts after dismissal.
- Hidden unsubscribe, cancellation, privacy or notification controls.
- Artificial delays, fake progress, false success animations or misleading unread badges.
- Personalisation that covertly exploits vulnerability or sensitive traits.
- Ranking people or employees through opaque engagement scores.

### Engagement controls and measurement
- Users control notification channels, categories, quiet hours and frequency where supported.
- Critical security/transactional notices are distinguished from optional engagement messages.
- Every notification must have an identified event, recipient rationale, urgency class, expiry/deduplication policy, destination and measurable outcome.
- Measure whether reminders help users complete work, not simply whether they click.
- Review notification opt-outs, dismissals, complaint rates and task outcomes alongside delivery/open rates.
- Provide a clear route to pause or reduce nonessential prompts.

## 5. Thirty governing domains

Each domain is mandatory where applicable. Its detailed checks, repository ownership and evidence are maintained in `AVENIZE_EXPERIENCE_REQUIREMENTS_MATRIX.md`.

1. **Brand identity:** canonical wordmark, approved artwork, palette, typography, voice and cross-channel consistency.
2. **Visual composition:** hierarchy, balance, proportion, rhythm, figure-ground and purposeful negative space.
3. **Layout and grid:** responsive columns, content measure, alignment, safe areas and structural consistency.
4. **Spacing and whitespace:** semantic spacing tokens, density modes, grouping and documented exceptions.
5. **Typography:** semantic type roles, line-height, measure, responsive scaling, numerals and script coverage.
6. **Colour and contrast:** semantic colour roles, contrast, non-colour state cues and theme behaviour.
7. **Surfaces and materials:** canvas/group/card/floating/modal hierarchy, elevation, borders, glass and fallbacks.
8. **Graphics and imagery:** illustration, photography, 3D, texture, cropping, asset quality and art direction.
9. **Iconography:** canonical adapter, optical alignment, recognisability, labels and state transitions.
10. **Information architecture:** navigation, route hierarchy, findability, breadcrumbs, deep links and context preservation.
11. **Content design:** plain language, terminology, headings, labels, errors, confirmations and localisation-ready copy.
12. **Component engineering:** reusable primitives, variants, tokens, semantics, states and API consistency.
13. **Interaction design:** controls, forms, search, tables, gestures, keyboard operation, undo and recovery.
14. **Motion physics:** timing, easing, springs, damping, velocity, boundaries and physical plausibility.
15. **Motion choreography:** staging, focus, anticipation, sequencing, interruption and motion economy.
16. **Transitions:** container transform, shared axis, fade-through, crossfade, continuity and navigation semantics.
17. **Human-computer interaction:** affordance, feedback, mapping, direct manipulation, learnability and efficiency.
18. **Cognitive psychology:** cognitive load, attention, working memory, recognition, decision complexity and comprehension.
19. **Behavioural psychology:** motivation, progress, habit support, defaults, trust and ethical choice architecture.
20. **Spatial ergonomics:** Fitts, Hick-Hyman, Steering, target size, reachability and input modality.
21. **Feedback and sensory design:** status, confirmation, error, haptics, optional sound and sensory restraint.
22. **Workflow design:** end-to-end business tasks, object relationships, dependencies, interruption and resumption.
23. **Data visualisation:** accurate encodings, context, uncertainty, accessible charts and action-oriented interpretation.
24. **Trust and security experience:** identity, permissions, privacy, consent, auditability and truthful transaction states.
25. **Accessibility:** WCAG 2.2 AA baseline, assistive technology, keyboard, focus, zoom, cognition and reduced motion.
26. **Responsive and adaptive design:** device, viewport, orientation, touch, pointer, density and user-controlled adaptation.
27. **Internationalisation:** locale-aware currency/date/number, translation expansion, scripts, RTL and regional conventions.
28. **Performance engineering:** loading, responsiveness, stability, animation, resilience, offline and low-bandwidth behaviour.
29. **Research and measurement:** usability research, analytics integrity, experiments, feedback and outcome measurement.
30. **Design governance:** ownership, change control, automated gates, exceptions, review and certification.

## 6. Human factors: application rules

Use established principles with context, not as magic formulas:
- Fitts's law: make important and frequent targets easier to acquire; protect destructive actions.
- Hick-Hyman law: reduce unnecessary choices and group decisions; do not hide essential options.
- Steering law: keep nested menus and guided paths easy to traverse.
- Doherty threshold: provide prompt acknowledgement and visible progress; never fake completion to appear fast.
- Miller/working-memory findings: chunk related information; do not impose a rigid seven-item limit.
- Jakob's law: use familiar conventions unless a better model is clearly justified.
- Tesler's law: absorb avoidable complexity in the system, not the user.
- Gestalt principles: use proximity, similarity, continuity and figure-ground to explain relationships.
- Recognition over recall: make options, history and context visible.
- Peak-end and serial-position effects: make important journeys coherent and close with clear outcomes, without theatrical manipulation.
- Aesthetic-usability effect: visual polish supports perceived usability but does not prove actual usability.

Every application must identify whether a rule is a research finding, heuristic, platform convention or Avenize-specific policy. Do not present approximate response-time targets as universal laws.

## 7. Motion and interaction policy

- Motion must communicate state, relationship, direction, progress or meaningful feedback.
- Frequent actions receive restrained, fast feedback; first-use guidance may be more expressive.
- Pulse-to-confirm may acknowledge input acceptance, but only authoritative system confirmation may communicate transaction success.
- Expand/collapse should preserve spatial continuity where the same content transforms.
- Crossfade/blur icon transitions must remain brief, legible and nonessential to understanding.
- Rubber-band/overscroll is permitted only where platform conventions and boundary clarity support it.
- Mask reveals and staged focus are primarily for storytelling or meaningful transitions, not routine data entry.
- Spring effects must be bounded, interruptible and restrained; no uncontrolled content escape.
- Respect `prefers-reduced-motion`; provide equivalent non-motion state changes.
- Avoid perpetual animation, flashing, unnecessary parallax, large-area blur and animation that delays critical content.
- All motion tokens live in the canonical token system. No parallel motion token source.

## 8. Accessibility, privacy and internationalisation

- WCAG 2.2 AA is the minimum target for applicable experiences.
- Use semantic HTML, accessible names, logical focus order, visible focus and keyboard-operable controls.
- Test zoom/reflow, contrast, screen readers, reduced motion, touch targets and error identification.
- Colour must never be the only carrier of meaning.
- Personalisation must be explainable and user-controllable where it affects material experience.
- Do not infer or target sensitive personal traits for engagement.
- Format currency, dates, times and numbers by locale; test NGN and other supported currencies.
- Support text expansion and right-to-left layout without reversing meaning or data semantics.

## 9. Performance and resilience budgets

Initial experience budgets (to be measured at the 75th percentile on representative mobile devices and network conditions):
- LCP: <= 2.5 seconds.
- INP: <= 200 milliseconds.
- CLS: <= 0.1.
- Main interaction acknowledgement: immediate local acknowledgement where safe; no false server-success state.
- Long operations: visible progress, cancellation where safe, retry/recovery and preserved work.
- Images, fonts and animation must have bounded loading and rendering costs.

Budgets are release targets, not claims of current performance. Exceptions require measured evidence and an owner.

## 10. Research and analytics integrity

- Define the user task and expected outcome before instrumenting an event.
- Events must have stable names, documented semantics, ownership and privacy classification.
- Distinguish measured events from proxies, estimates and inferred behaviour.
- Do not label a proxy as retention, abandonment, conversion or task success without a validated definition.
- Use qualitative research to explain quantitative changes.
- Run experiments only with a clear hypothesis, guardrails and adequate evidence.
- Review outcomes by user task and cohort where lawful and privacy-safe; avoid unnecessary personal profiling.

## 11. Design system and repository law

- Extend canonical Avenize tokens, components, icon adapter and state primitives.
- Do not create competing token files, component libraries or icon systems.
- Existing legacy values remain stable until a planned migration proves compatibility.
- The current visual-system candidate defines an 8px grid with a controlled 4px half-step while preserving legacy `--av-space-*` values. This is a compatibility contract, not permission to introduce another scale.
- Feature code must use canonical semantic tokens and shared primitives.
- Exceptions require a documented reason, scope, owner, expiry and test.
- Domain constitutions remain authoritative for detailed brand, UX and visual rules; AEEC governs their relationship and quality model.

## 12. Verification and certification

A requirement is not complete because it is written, committed or locally asserted.

Required evidence sequence:
1. **Specified:** requirement and acceptance criteria exist.
2. **Implemented:** code/configuration is present.
3. **Verified:** automated checks and focused tests pass on the exact commit.
4. **Independently validated:** reviewer or separate validation path confirms behaviour and visual result.
5. **Certified:** all applicable requirements and evidence are accepted.
6. **Released:** approved deployment is live and post-release checks pass.

Certification levels:
- **L0 Non-compliant:** one or more mandatory blockers.
- **L1 Structural:** correct foundations, tokens, layout and components.
- **L2 Interaction:** workflows, states, recovery and keyboard behaviour pass.
- **L3 Experience:** visual, responsive, accessibility and usability review passes.
- **L4 Production:** exact-release performance, security, regression and post-release evidence passes.

No level may be inferred from a lower level. A blocked or untested check is not a pass.

## 13. Exception and change control

Every exception records:
- requirement ID and affected surface;
- reason and user impact;
- risk and compensating control;
- accountable owner;
- expiry/review date;
- verification evidence.

Exceptions may not waive security, privacy, legal obligations, truthful transaction state or critical accessibility without an explicit authorised risk decision.

## 14. Initial implementation priorities

1. Reconcile existing brand, UX/UI and visual-system constitutions; preserve canonical ownership.
2. Establish the requirements matrix and evidence register.
3. Complete website funnel and public-page experience review.
4. Complete authenticated app shell, home/orientation and global navigation review.
5. Define meaningful daily/weekly return journeys and notification policy.
6. Extend automated design, accessibility, responsive and motion gates.
7. Certify representative journeys before broad module rollout.
8. Measure real task outcomes and iterate.

## 15. Explicit non-goals

AEEC does not authorise:
- production deployment, DNS changes or hosting cutover;
- changes to customer data, payment flows, permissions or secrets;
- new analytics collection without privacy review;
- paid infrastructure upgrades;
- fabrication of customer proof, engagement metrics or certification evidence.

**Governing statement:** Avenize should be the place people return to because it helps them run their business with greater clarity, control and confidence—and should make it easy to leave when their work is done.
