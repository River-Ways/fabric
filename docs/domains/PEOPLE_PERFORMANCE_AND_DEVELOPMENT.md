# People Performance & Development

Status: specification, not yet implemented beyond the record layer.
Owner surface: People (HR). Route family: `/app/appraisals`, `/app/hr`, `/app/okrs`.
Companions: `docs/domains/ORGANIZATION.md`, `docs/domains/OBJECTIVES.md`,
`docs/domains/WORK.md`, `docs/architecture/UNCOMMON_CAPABILITY_MAP.md`,
`docs/constitution/AVENIZE_EXCELLENCE_CONSTITUTION.md` (the Journey Rule).

## 1. What this capability is

Continuous performance management with formal appraisal as one event inside it,
not a form that stands alone.

The distinction that matters:

| A record system | A performance system |
| --- | --- |
| stores a rating | explains the rating from evidence the employee can inspect |
| one annual event | continuous signal, formal checkpoints |
| manager writes, employee receives | employee contributes, responds, corrects |
| ends at signature | ends at a measured improvement, or an honest "no change" |
| isolated HR exercise | reflection of work that already exists in the business |

The last row is the architectural constraint. An appraisal that asks a manager
to retype what the business already recorded is a second, competing source of
truth about the same person. Avenize must derive what it can from Tasks,
Projects, Objectives, Meetings, Attendance, Learning and CRM activity, and ask a
human only for what cannot be derived: judgement, context, intent.

## 2. What exists today (verified in this repository)

This section is deliberately specific. Nothing below is aspirational.

### Record layer

`performance_reviews` exists, in **two shapes**:

- `023_company_home_blocks.sql` — the lifecycle model: `business_id`,
  `reviewer_id`, `reviewee_id`, `review_type` (`annual|quarterly|probation|
  promotion|360|peer`), `review_period_start/end`, `due_date`, `status`
  (`pending|self_review|manager_review|calibration|completed|cancelled`),
  `ratings` JSONB, `strengths`, `areas_for_improvement`, `goals`,
  `development_plan`, `reviewee_acknowledged`, `reviewee_comments`,
  `reviewer_signed_at`, `reviewee_signed_at`, and a compensation block.
- `032_fix_plan_pricing.sql` — the flat model: `staff_id`, `review_period`
  TEXT, `rating_overall/quality/productivity/communication/teamwork`,
  `goals_achieved`, `goals_next_period`, `strengths`, `improvements`.

`032`'s `CREATE TABLE IF NOT EXISTS` is a no-op against the table `023` already
created, so the live table carries **both** column sets. `20261008200500_
shadowed_column_repair.sql` reconciled the flat columns additively.

**Defect found and fixed while writing this specification.** The flat writer
(`src/pages/Appraisals.tsx`) sent only `staff_id`, but `business_id` and
`reviewee_id` are `NOT NULL` from `023`. Every appraisal insert failed with
`null value in column "business_id" ... violates not-null constraint` — the page
reported "Failed to save review" and no review was ever recorded. Reproduced on
`postgres:15` before fixing. `20261219090000_performance_review_subject_
integrity.sql` derives `business_id` and `reviewee_id` from the review subject
and refuses cross-tenant attribution; `tests/database/45_performance_review_
integrity.sql` proves the write and the three refusal paths, with a negative
control that reproduces the original error when the guard is a pass-through.

This is the class the Excellence Constitution calls *asserted capability*: the
schema described an appraisal workflow, the page rendered one, and the write
never landed. Do not treat a rendered form as evidence of a capability.

### What the page actually does

`src/pages/Appraisals.tsx` (677 lines) is a flat CRUD surface: pick an employee,
a reviewer, a free-text period, five 1–5 sliders, four free-text boxes. It does
not use `status`, `review_type`, `review_period_start/end`, `due_date`,
`development_plan`, `reviewee_acknowledged`, `reviewee_comments`, or the
sign-off timestamps. There is no self-assessment, no peer input, no evidence
attachment, no acknowledgement step, and no follow-up.

So: the lifecycle model is recorded in the schema and unused by the product.
That is the starting point, and it is better than a blank sheet — the columns
and the `status` vocabulary already describe the right shape.

### Reusable substrate (do not rebuild these)

| Need | Existing capability | Anchor |
| --- | --- | --- |
| Reporting line | `reporting_structure.manager_id`, `get_direct_reports(uuid)` | `023` — **orphaned: no `src/` reference** |
| Company objectives | `strategic_objectives`, `key_results`, `objective_progress` | `094_okr_engine.sql`, `OKR.tsx` |
| Personal goals with real progress | `user_goals` (`metric_key`, `start/target/current`) | `20260827000000_personal_experience_layer.sql` |
| Work evidence | `tasks` (`assignee_id`, `status`, `due_date`), `projects`, `time_entries`, `timesheets` | `001`, `002`, `039` |
| Meeting commitments | `meeting_decisions`, `meeting_actions`, `create_action_task` | `20260818600000` |
| Learning records | `training_records`, `user_learning` | `046`, `998` |
| Recommendation → action → outcome | `claims` (`expected_impact`, `actual_impact`), `mark_recommendation_acted`, `record_recommendation_outcome` | `088_recommendation_outcome_loop.sql` |
| Workforce capacity | `capacity_intelligence`, `OPS-001` overload rule | `063`, `091` |
| Notifications | `notifications`, `create_notification` | `036`, `040` |
| Audit trail | `audit_logs` + `audit_row_change()` triggers | `056` |
| Knowledge capture | `kb_spaces/pages/versions/permissions`, `organizational_memory` | `033`, gap-fill `20260101000004` |
| Compensation guidance | `compensation_review_recommendation` | `062` |
| Search | `business_search` (9 entity types) | `20260824171000` |

## 3. The capability model

Five layers. Each answers one question and hands evidence to the next.

```
1. EXPECT   what was this person asked to do, and to what standard?
2. EVIDENCE what actually happened, from systems that already recorded it?
3. JUDGE    what does a human make of that, with the evidence in front of them?
4. AGREE    what will change, by when, owned by whom?
5. PROVE    did it change — measured, or honestly unmeasured?
```

### 1. Expect

Three inputs, deliberately separate:

- **Responsibilities** — from `positions.description` and `reporting_structure.
  position_title`, or a per-person responsibility statement when no position
  record exists.
- **Objectives** — link to `key_results` so a personal target is the same fact
  as the business target, not a copy.
- **Competencies** — a per-role framework (§7). Universal competencies plus
  role-specific ones, so a driver and an accountant are not measured by the same
  five sliders.

Every expectation must carry a **review period** (`review_period_start/end`,
already in `023`) and a **standard** — what "meets" looks like. A target without
a standard is an opinion.

### 2. Evidence

Evidence is **derived, attributed and inspectable**. Each item carries:

```
source_table, source_id, occurred_at, statement, provenance
```

`provenance` is one of:

- `FACT` — the system recorded it (a task closed on time, an invoice collected).
- `INFERENCE` — computed from facts by a documented rule (on-time rate, capacity
  ratio). The rule must be named and visible.
- `SELF` — the employee's own submission.
- `HUMAN` — a named person's judgement, with their name on it.

Rules:

- **Never invent evidence.** If a metric has no data, it is `UNKNOWN` with the
  reason, not zero and not a guess.
- **Never infer performance from absence.** "No tasks recorded" is not
  "unproductive" — it may mean the work is not tracked. The system must say
  which.
- **Every derived number is reproducible.** A rate must be recomputable from the
  rows it cites; no opaque score.
- **The employee can see their own evidence** before the appraisal and can
  dispute an item, with the dispute recorded alongside it.

### 3. Judge

- **Self-assessment** first (`status = self_review`). The employee's account is
  evidence, not a formality.
- **Manager assessment** second (`manager_review`), with the same evidence set
  plus the self-assessment visible.
- **Peer/customer input** where the role warrants it (`review_type = peer|360`),
  solicited by the manager, not harvested silently.
- **Calibration** (`calibration`) where more than one manager rates comparable
  roles — a consistency step, not a ranking exercise.

The rating vocabulary stays 1–5 because the schema and the UI already use it,
but a rating must be accompanied by the evidence ids it rests on. A rating with
no evidence is allowed and labelled `unsupported` — honest, not blocked.

### 4. Agree

Outputs, all recorded on the review:

- strengths and improvement areas (already columns)
- a **development plan** — not free text alone, but items with owner, due date
  and a completion state
- follow-up date
- acknowledgement: `reviewee_acknowledged`, `reviewee_comments`,
  `reviewee_signed_at`

Disagreement is a first-class outcome. An acknowledged-with-reservations review
is more useful than a forced signature, and it must not be hidden.

### 5. Prove

Each development-plan item and each improvement area becomes a measurable
follow-up:

- link to a `key_result` or `user_goal` where a number exists
- otherwise a completion state with evidence
- at the next checkpoint, report `improved | unchanged | deteriorated |
  unmeasured` — and `unmeasured` is a valid, honest answer

This is the same outcome loop `claims` already implements for recommendations
(`expected_impact` → `actual_impact` → `recommendation_effectiveness`). Reuse
it rather than inventing a second one.

## 4. The four domains must stay separate

They share evidence. They must not share process, permission or vocabulary.

| Domain | Question | Who decides | Safeguard |
| --- | --- | --- | --- |
| **Performance** | how is the work going? | manager + employee, calibrated | evidence visible, dispute recorded |
| **Development** | what should this person learn next? | employee-led, manager-supported | never punitive; no link to pay |
| **Disciplinary** | was a rule broken? | owner/admin, with HR process | separate record, right of reply, never auto-generated |
| **Compensation** | what should this person be paid? | owner/admin, affordability-checked | never a function of the AI score; separate approval |

Why this matters: if a performance rating can silently become a pay decision or
a disciplinary input, employees stop contributing honestly and the data becomes
worthless. The separation is what makes the evidence trustworthy.

Concretely:

- a performance review **never** writes `staff_benefits`, `payroll_*` or
  `staff_contracts`
- a disciplinary case **never** reads the appraisal rating as a finding
- `compensation_review_recommendation` stays an affordability input for a human
  decision, and must not consume the appraisal score
- development plans are visible to the employee by default; disciplinary records
  are restricted

## 5. Lifecycle and state machine

`performance_reviews.status` already defines the states. The transition rules to
enforce:

```
pending ──► self_review ──► manager_review ──► calibration ──► completed
   │             │                │                 │
   └─────────────┴────────────────┴─────────────────┴──► cancelled
```

Rules:

- `completed` requires `reviewer_signed_at` **and** an acknowledgement state —
  either `reviewee_acknowledged = true` or an explicit `declined_to_acknowledge`
  with the employee's comment. Silence is not agreement.
- `calibration` is optional and skipped for single-manager businesses.
- `cancelled` requires a reason; cancelled reviews stay visible for audit.
- A completed review is **immutable** except for an appended correction that
  preserves the original (the `action_reversals` pattern).
- Reopening a completed review is an owner/admin action and is audited.

Transitions belong in a `SECURITY DEFINER` RPC, not in the client, so the guard
cannot be bypassed by a crafted request. This is the same rule the meeting
lifecycle follows (`20260818400000`).

### Implemented in the appraisal integrity change

`20261219090200_performance_review_lifecycle_and_history.sql` delivers the
control plane for this section, not the UI:

| Operation | Authorised to | Mechanism |
| --- | --- | --- |
| create | owner / admin / manager | table INSERT policy |
| edit a draft | owner / admin / manager | table UPDATE policy |
| submit | the subject (opens `self_review`, once) or the reviewer/manager (`manager_review`) | `submit_performance_review` |
| sign off | the reviewer or a manager, from `manager_review`/`calibration`, once | `sign_off_performance_review` |
| acknowledge | the subject only | `acknowledge_performance_review` |
| correct a finalised review | owner / admin, with a reason of 10+ characters | `correct_performance_review` |

A finalised review (`completed` or `cancelled`) is immutable through the table:
the guard compares the whole row (`to_jsonb(NEW) - 'updated_at'`) so a column
added later is protected by default, and only the two governed RPCs may write
through it, each after it has authorised the caller. Corrections are recorded in
`performance_review_corrections` with the actor, the reason, the timestamp and
`{from, to}` per changed field, so the original assessment is recoverable.

`acknowledgement_state` (`pending` / `acknowledged` /
`acknowledged_with_reservations` / `declined`) replaces the boolean as the
record of the subject's response; `reviewee_acknowledged` is now derived from
it. A reservation or a refusal requires a stated reason, and the RPC returns
`agrees_with_rating: false` explicitly — acknowledging means the conversation
happened, never that the rating was accepted.

## 6. Multi-rater (360) without becoming a popularity contest

- Peer input is **solicited by the manager** for named reviewers; there is no
  open solicitation and no anonymous public link.
- Peer responses are **attributed to the reviewer** internally. Anonymity is
  offered only where the business explicitly enables it, and never to the
  reviewee.
- A minimum response count is required before peer input contributes to a
  rating (suggested 3). Below that, it is shown as context only.
- Peer input never stands alone: it must be read alongside manager and self
  assessment.
- Customer feedback is opt-in per business and per customer relationship. It is
  never scraped from messages.

## 7. Industry and role adaptation

One universal core, one role layer, one business layer.

**Universal (everyone):** reliability (commitments kept), quality (rework
rate), collaboration (handoffs accepted without escalation), growth (learning
completed), integrity (policy adherence).

**Role layer** — a framework per role family, seeded but editable:

| Role family | Additional dimensions | Evidence source |
| --- | --- | --- |
| Sales | pipeline progression, win rate, forecast accuracy | `deals`, `quotes`, `sales_targets` |
| Finance | close timeliness, reconciliation accuracy | `journal_entries`, `reconciliation_runs` |
| Operations / driver | on-time delivery, incident rate | `delivery_orders`, `field_visits`, `maintenance_records` |
| Support | first-response time, resolution, reopen rate | `tickets`, `portal_tickets` |
| Engineering | delivery predictability, defect escape | `tasks`, `projects`, `issues` |
| People manager | team retention, workload balance, review timeliness | `staff`, `attendance_records`, `performance_reviews` |
| Healthcare / education | compliance-to-protocol, outcome measures | business-defined; **no default assumptions** |

**Business layer:** the owner can add, remove or reweight dimensions, and set
what "meets expectations" means for their business. The AI may *suggest* a
framework from the role title and industry; it may not impose one.

A business with no configured framework gets the universal core only, clearly
labelled as such — never a fabricated role model.

## 8. AI assistance: what it may and may not do

The AI is a preparation and synthesis tool. It is never an evaluator of record.

### May

- draft appraisal questions from the role, responsibilities and period
- summarise documented achievements and challenges, each line citing its source
- compare agreed targets against recorded results, showing both numbers
- surface patterns a manager may have missed (e.g. delivery slipped while
  workload rose) as `INFERENCE`, with the rule named
- help an employee structure a self-assessment from their own recorded work
- suggest development options from a curated catalogue, marked as suggestions
- draft a report for human editing, with an explicit "draft" state
- convert agreed outcomes into follow-up items with dates

### Must not

- invent evidence, achievements, incidents or feedback
- infer poor performance from missing or incomplete data
- produce a rating, ranking, score or "performance percentile"
- decide or recommend salary, promotion, demotion, discipline or dismissal
- compare employees against each other
- read walled content (disciplinary, payroll, legal, health) to inform a
  performance view
- write to `performance_reviews` fields that constitute judgement
  (`rating_*`, `status`, sign-off) without a human action

Every AI output carries `provenance` and is visibly a draft until a named human
accepts it. A rejected draft is not stored as evidence.

## 9. Permissions

| Action | employee | team lead | manager | admin | owner |
| --- | --- | --- | --- | --- | --- |
| view own review + evidence | yes | yes | yes | yes | yes |
| submit self-assessment | yes | yes | yes | yes | yes |
| dispute an evidence item | yes | yes | yes | yes | yes |
| view direct report's review | no | own team | own reports | all | all |
| create / conduct a review | no | no | own reports | all | all |
| calibrate | no | no | invited | yes | yes |
| reopen a completed review | no | no | no | yes | yes |
| view disciplinary record | no | no | no | yes | yes |

Enforcement order, non-negotiable:

1. **RLS** on `performance_reviews` and every evidence table — the real boundary.
2. **SECURITY DEFINER RPC** for every transition, with an explicit membership
   and role check (a definer function bypasses RLS; it must re-check).
3. **Client** hides controls it cannot use — UX only, never the control.

**Authorization defects found and fixed.** The inherited policies had three
problems, all reproduced against `postgres:15`:

- `Staff access own performance` was declared `FOR ALL`, so the person being
  appraised could `UPDATE` or `DELETE` their own review — change a rating, set
  `reviewee_acknowledged`, erase the record. Verified: the subject rewrote a
  row (1 row affected).
- `Reviews manage` allowed only `owner`/`manager`. `admin` is the HR role in
  this product (`permissions.ts` grants admin `staff: manage`) and the page
  shows them the create control, so an admin's write was rejected by RLS with
  an opaque error.
- `Reviews view` was written `A AND B OR C`. `AND` binds tighter, so the
  reviewee branch was not tenant-scoped: a business could insert a review
  naming another tenant's staff as reviewee and have it appear in that person's
  view.

`20261219090100_performance_review_authorization.sql` replaces all three with
explicit intent: the subject and reviewer may read; owner/admin/manager may
read and write within their own business; no direct self-write. `tests/database/
45_performance_review_integrity.sql` asserts the matrix, and both halves were
negative-controlled (restoring the old policy makes the suite fail with
`TEST FAIL: the appraisee rewrote 1 appraisal row(s)`; excluding `admin` makes
the admin assertion fail).

The remaining rule stands: transitions must move into `SECURITY DEFINER` RPCs
so an acknowledgement is a guarded action rather than a table update.

## 10. Data model

**Reuse, do not duplicate.** New tables only where no canonical table exists.

| Concept | Canonical home | Change |
| --- | --- | --- |
| Appraisal record | `performance_reviews` | use existing lifecycle columns; no new table |
| Acknowledgement state | `performance_reviews.acknowledgement_state` | replaces the boolean as the record of the response |
| Correction history | new `performance_review_corrections` | actor, reason, timestamp, `{from, to}` per field; append-only for clients |
| Evidence item | new `performance_evidence` | required: polymorphic source reference, provenance, dispute state |
| Competency framework | new `competency_frameworks` + `competency_dimensions` | business-scoped, role-family keyed, editable |
| Development plan item | new `development_plan_items` | owner, due date, state, evidence link, outcome |
| Peer/360 request | new `review_feedback_requests` + `review_feedback` | solicited, attributed, minimum-count guarded |
| Follow-up measurement | `claims` outcome loop **or** `development_plan_items.outcome` | prefer `claims` where a numeric impact exists |
| Personal target | `key_results` / `user_goals` | link, do not copy |
| Learning | `training_records` | link from development plan |

Do **not** add: a second objectives table, a second task table, a second
notification system, a second audit log, or a parallel "score" that competes
with `business_health_scores`.

## 11. Failure behaviour

| Failure | Required behaviour |
| --- | --- |
| evidence source unavailable | mark that dimension `UNKNOWN` with the reason; the review still proceeds |
| AI unavailable | all manual paths work; no feature is gated on the model |
| employee has no recorded work | say so explicitly; do not score them zero |
| manager has no direct reports configured | fall back to owner/admin assignment, stated on screen |
| review completed out of order | RPC rejects with the allowed next states |
| cross-tenant staff id | RPC rejects; the trigger also refuses (defence in depth) |
| duplicate cycle | rejected by `uq_performance_reviews_subject_period` |

## 12. Acceptance tests (the Journey Rule)

A feature is not done until the whole journey works. Minimum evidence:

1. **Happy path** — create a review for a real employee, collect a
   self-assessment, conduct a manager review with evidence, acknowledge, agree a
   development plan, complete, and see it in the employee's own view.
2. **Evidence provenance** — every displayed number resolves to rows; a metric
   with no data shows `UNKNOWN`, not `0`.
3. **Dispute** — an employee disputes an evidence item; the dispute is visible
   to the manager and preserved after completion.
4. **Separation** — a completed review writes nothing to payroll, benefits or
   contracts; a disciplinary case cannot read the rating.
5. **Tenant isolation** — a manager in business B cannot read or write a review
   for business A, by RPC or by direct table access.
6. **State machine** — every illegal transition is rejected; every legal one
   succeeds; `completed` requires sign-off and an acknowledgement outcome.
7. **AI guardrails** — a prompt that asks for a rating, a ranking, a promotion
   decision or a dismissal produces a refusal, not an answer.
8. **Degraded mode** — with every AI path disabled, the full manual journey
   still completes.
9. **Reporting line** — a manager sees exactly their reports; an unconfigured
   reporting line is surfaced, not silently ignored.
10. **No false success** — a failed write never shows a success message.

## 13. Delivery phases

Each phase is independently shippable and leaves the product honest.

**M1 — Make the record real.** Done: the write path works and is guarded; the
lifecycle is enforced by RPCs; a finalised review is immutable; corrections are
audited; acknowledgement is a state, not a signature. Remaining: the UI does not
yet use `review_type`, `review_period_start/end` or `due_date`, and the
employee's own-review view does not exist.

**M2 — Evidence.** `performance_evidence` with provenance; derive from tasks,
projects, objectives, attendance, learning; show the evidence panel on the
review; allow dispute. No AI yet.

**M3 — Development.** `development_plan_items`, link to `training_records` and
`key_results`, follow-up checkpoint, outcome measurement.

**M4 — Multi-rater.** Solicited peer input with minimum-count guard and
attribution rules; calibration view for multi-manager businesses.

**M5 — Assistance.** Question drafting, evidence summarisation, pattern
surfacing, draft reports — all with the §8 contract enforced and tested.

**M6 — Workforce intelligence.** Aggregate, anonymised-by-threshold views for
owners: capability gaps, retention risk, workload distribution. Never an
individual ranking.

## 14. Non-goals

- A universal "performance score" comparable across roles or businesses.
- Continuous covert monitoring. Attendance and activity data are evidence the
  employee can see, not a surveillance feed.
- Automated disciplinary action.
- Automated pay, promotion or termination decisions.
- Ranking employees against one another.
- Replacing a business's own HR or legal process.
