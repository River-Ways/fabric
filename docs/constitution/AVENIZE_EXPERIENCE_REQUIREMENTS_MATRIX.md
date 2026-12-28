# Avenize Experience Requirements Matrix

**Framework:** AEEC 1.0  
**Status:** Initial mapping — proposed, not certified  
**Repository:** `River-Ways/fabric`  
**Purpose:** Map the 30 governing experience domains to existing source-of-truth documents, implementation surfaces, enforcement and evidence gaps.

## Status vocabulary

- **Existing standard:** a written rule already exists.
- **Candidate implementation:** source work exists on a feature branch but is not integrated/certified.
- **Partial enforcement:** a validator covers a subset of the rule.
- **Gap:** no sufficient evidence of implementation or enforcement has been established.
- **Unverified:** source assertions exist but required execution/review evidence is absent.

Do not interpret any status as a pass.

## Requirements matrix

| ID | Domain | Existing authority / repository surface | Minimum acceptance evidence | Initial status |
|---|---|---|---|---|
| AEEC-01 | Brand identity | `AVENIZE-BRAND-CONSTITUTION.md`; brand CSS/assets; `scripts/check_brand_constitution.py` | Brand gate, asset validation, rendered website/app/mobile review | Existing standard; gate partial |
| AEEC-02 | Visual composition | `AVENIZE-DESIGN-CONSTITUTION.md`; visual-system spec | Screenshot review across representative routes and breakpoints; hierarchy/usability review | Existing standard; visual candidate unverified |
| AEEC-03 | Layout and grid | UX constitution; `src/styles/avenize-visual-system.css` on visual branch | Responsive grid tests, overflow tests, viewport screenshots | Candidate implementation; browser checks pending |
| AEEC-04 | Spacing and whitespace | UX constitution; canonical spacing tokens | Token scan, density review, legacy compatibility tests | Candidate 8px grid; runtime enforcement partial |
| AEEC-05 | Typography | Brand constitution; `docs/constitution/AVENIZE_TYPOGRAPHY.md`; self-hosted font imports | Font-load/fallback tests, NGN/numeral/script QA, responsive text review | Existing standard; multilingual visual QA pending |
| AEEC-06 | Colour and contrast | Brand constitution; `src/styles/avenize-brand-final.css` | Contrast automation plus manual semantic-state review | Existing standard; automated coverage partial |
| AEEC-07 | Surfaces and materials | Visual-system spec; shared card/dialog primitives | Fallback tests, contrast tests, surface taxonomy and screenshot review | Candidate implementation; browser validation pending |
| AEEC-08 | Graphics and imagery | Brand constitution; public/brand assets and marketing assets | Asset provenance, responsive crop, optimisation and visual review | Gap / needs inventory |
| AEEC-09 | Iconography | Avenize icon adapter and shared primitives | No direct feature icon imports; size/RTL/accessible-name and state tests | Existing standard; coverage requires audit |
| AEEC-10 | Information architecture | UX constitution; route definitions/navigation | Route inventory, deep-link/back tests, role-aware nav and task-based findability tests | Existing standard; route-level certification incomplete |
| AEEC-11 | Content design | UX and brand constitutions; copy in pages/components | Plain-language review, content glossary, error/empty-state audit, localisation readiness | Existing standard; systematic audit gap |
| AEEC-12 | Component engineering | Shared Avenize components and primitives | Duplicate-component scan, component contracts, visual regression and accessibility tests | Existing architecture; completeness unverified |
| AEEC-13 | Interaction design | UX constitution; forms, tables, search and state primitives | Interaction inventory, keyboard tests, workflow tests, undo/recovery and failure-path coverage | Existing standard; route-level coverage incomplete |
| AEEC-14 | Motion physics | Visual-system spec; canonical motion tokens | Motion token scan, reduced-motion tests, spring/boundary review and frame-performance evidence | Candidate policy; enforcement gap |
| AEEC-15 | Motion choreography | UX constitution and motion guidance | Recorded interaction review, focus/staging review, interruption and reduced-motion tests | Partial written guidance; evidence gap |
| AEEC-16 | Transitions | Visual-system spec; route and component transitions | Transition inventory, continuity review, route tests and reduced-motion alternatives | Partial written guidance; implementation evidence gap |
| AEEC-17 | Human-computer interaction | UX constitution | Task-based usability tests, error rate, completion time and learnability evidence | Existing principles; research evidence gap |
| AEEC-18 | Cognitive psychology | UX constitution | Comprehension tests, cognitive-load review, choice and recall audit | Principles present; measured validation gap |
| AEEC-19 | Behavioural psychology | AEEC ethical engagement standard | Return-journey research, reminder utility, user controls, opt-out and harm guardrails | New governing standard; implementation gap |
| AEEC-20 | Spatial ergonomics | UX constitution; shared controls | Target-size/spacing scan, thumb reach and pointer/keyboard testing | Partial standards; systematic evidence gap |
| AEEC-21 | Feedback and sensory design | `src/components/AvenizeState.tsx`; feedback primitives | State coverage, truthful transaction feedback, sensory preference and accessibility tests | Existing state vocabulary; route coverage unverified |
| AEEC-22 | Workflow design | UX constitution; module business-object relationships | End-to-end journey maps and tests for create/edit/approve/fail/recover/resume | Existing principles; module certification incomplete |
| AEEC-23 | Data visualisation | UX constitution; dashboard and analytics surfaces | Data provenance, correct scales, context/uncertainty, accessible charts and action comprehension | Existing principles; chart audit gap |
| AEEC-24 | Trust and security experience | UX constitution; auth, permission and consent components | Role/permission scenarios, consent tests, auditability and transaction-state verification | Existing security work; experience-level audit incomplete |
| AEEC-25 | Accessibility | UX constitution; accessibility workflows | WCAG 2.2 AA automated + manual audit, keyboard, screen reader, zoom and reduced-motion tests | Existing target; independent certification pending |
| AEEC-26 | Responsive/adaptive design | UX constitution; responsive styles and visual-system spec | Representative route/viewport matrix, touch/pointer tests and no-overflow evidence | Candidate implementation; browser validation pending |
| AEEC-27 | Internationalisation | Visual-system spec; locale utilities and UI copy | NGN and other supported locale tests, expansion/RTL/script screenshots | Written standard; rendered QA gap |
| AEEC-28 | Performance engineering | Performance workflows, Vite/build and monitoring | Field/core-web-vitals evidence at p75, low-end device/network tests and animation profiling | Budgets proposed; current experience evidence not established |
| AEEC-29 | Research and measurement | Existing analytics/governance standards; AEEC | Event dictionary, proxy-vs-measurement labels, usability studies and guardrail reporting | Governance foundations exist; product research loop gap |
| AEEC-30 | Design governance | Design constitution, governance registry and CI scripts | Single ownership map, blocking validators, exception register and independent certification records | Partial enforcement; consolidation needed |

## Website experience journeys to certify

| Journey ID | Journey | Required proof |
|---|---|---|
| WEB-01 | First landing → understand Avenize | Clear positioning, audience, problem and product explanation |
| WEB-02 | Explore product → see credible proof | Real product imagery/flows; no fabricated metrics or testimonials |
| WEB-03 | Pricing → make an informed decision | Transparent price, scope, limits and billing terms |
| WEB-04 | Signup → verify email → enter workspace | Accessible, recoverable, secure completion on mobile and desktop |
| WEB-05 | Contact/investor/partner enquiry | Correct destination, clear expectation and privacy-respecting capture |
| WEB-06 | Public website performance/accessibility | Responsive screenshots, WCAG review and p75 performance evidence |

## Authenticated app journeys to certify

| Journey ID | Journey | Required proof |
|---|---|---|
| APP-01 | First login → first meaningful value | Guided setup, no fabricated business data, clear next step |
| APP-02 | Daily return → business orientation | Prioritised real signals, current context and useful next actions |
| APP-03 | Signal → action → confirmed outcome | Source, status, authoritative result and recoverable failure |
| APP-04 | Create work → interruption → resume | Draft persistence, saved-state clarity and safe recovery |
| APP-05 | Delegate → track → close | Correct roles, assignment clarity, updates and completion evidence |
| APP-06 | Review business performance | Contextual metrics, date ranges, definitions and actionable insight |
| APP-07 | Notification → destination → resolve | Relevant event, deduplication, preference controls and outcome |
| APP-08 | Mobile continuation of desktop task | Preserved business context, object identity, state and action |
| APP-09 | Permission boundary → request access | Clear denial, no data leakage and safe request path |
| APP-10 | Offline/error → reconnect/retry | No silent data loss, truthful state and reliable recovery |

## Ethical engagement measurement

### Primary outcome measures
- Time to first meaningful value.
- Task success and completion time.
- Successful workflow resumption.
- Percentage of meaningful reminders that lead to resolved/delegated/scheduled work.
- User-reported clarity and confidence.
- Repeat usage associated with real business tasks.
- Reduction in missed commitments and avoidable rework, where measurable.

### Guardrail measures
- Notification opt-out and mute rates.
- Dismissal and complaint rates.
- Unintended task abandonment.
- Duplicate or stale reminders.
- False-positive recommendations.
- Unnecessary session length.
- Accessibility failures and task disparities.
- Support contacts caused by confusing UI.

### Metrics explicitly not sufficient as success claims
- Raw time in app.
- Daily active users without task context.
- Notification open/click rate alone.
- Streak length.
- Number of screens visited.
- Artificially increased session frequency.

## Enforcement backlog

| Priority | Work item | Acceptance condition | Status |
|---|---|---|---|
| P0 | Reconcile canonical documents and ownership | No contradictory rules or duplicate token/component authority | Not started |
| P0 | Inspect existing visual-system branch and PR overlap | Exact diff, ancestry, changed files and dependencies reviewed | Initial source review only |
| P1 | Website journey map and route certification matrix | Public routes mapped to goals, states, evidence and owners | Not started |
| P1 | App shell/home orientation certification | APP-01/02 pass at desktop/mobile and with assistive technology | Not started |
| P1 | Ethical notification and engagement policy | Event schema, preferences, dedupe, quiet hours and outcome measurement specified | Specified here; implementation not started |
| P1 | Motion policy and token enforcement | One canonical source; reduced-motion and performance gates pass | Not verified |
| P1 | Accessibility and responsive coverage | Automated + manual checks on representative journeys | Not certified |
| P2 | Research and analytics measurement plan | Valid event dictionary, privacy review and user outcome baselines | Not started |
| P2 | Module-by-module rollout | Each module passes applicable L0–L4 evidence requirements | Not started |

## Current evidence notes

- The visual-system branch contains a v1.0 specification and a v1.1 plan. Its ledger reports 24/24 static source assertions passed, while Playwright, typecheck, production build, constitution gates and independent visual review remain unrun or pending. Treat this as candidate work, not certification.
- The visual-system specification explicitly preserves legacy `--av-space-*` values and introduces `--av-grid-*` tokens with a controlled 4px half-step. Preserve this compatibility contract.
- Existing Brand and UX/UI constitutions remain domain authorities. AEEC is their governing framework, not a replacement for their detailed rules.
- No production deployment, DNS change, customer-data mutation, payment operation or paid infrastructure change is authorised by this matrix.

## Closeout rule

A row may move to **verified** only with exact commit SHA, command/workflow and result. It may move to **independently validated** only with separate review evidence. It may move to **certified** only after all applicable acceptance criteria pass. Keep blocked, not-run and unavailable evidence visible.
