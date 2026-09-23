# Dashboard State — Dead End, Not a Hang

Investigation 2026-09-23. The prior handover flagged a possible dashboard
"stuck state". This document records what is actually reachable, and is
deliberately careful not to turn the presence of a string into a claimed bug.

## The live code path (main, what users see)

`src/components/BusinessCommandCenter.tsx:87`

```ts
const stateLabel = health?.overall_score == null
  ? 'building the picture'
  : health.overall_score >= 80 ? 'healthy'
  : health.overall_score >= 60 ? 'needs attention'
  : 'at risk'
```

The card is driven **only** by `health.overall_score`. When that value is
`null`, the header reads "building the picture" and never advances.

## Why `overall_score` is null

From `093_business_health_engine.sql`:

```
line 128:  IF m.current_value IS NULL OR m.target_value IS NULL OR m.target_value = 0 THEN
               -- dimension flagged insufficient_data, excluded from the overall score
line 133:  v_sub := LEAST(GREATEST((m.current_value / m.target_value) * 100, 0), 100)
```

A metric contributes to the score **only if it has a `target_value`**. A
dimension with no target-backed metric is marked `insufficient_data` and
excluded from the overall. So `overall_score` requires at least one
`kpi_metrics` row carrying a target.

## The dead end

| Question | Finding |
|---|---|
| Who writes `kpi_metrics`? | `refresh_business_metrics` — the file states it is "the ONLY writer of governed metric rows" |
| Does it write `target_value`? | **No.** Its INSERT lists 17 columns; `target_value` is not among them. Its `ON CONFLICT DO UPDATE` sets 10 columns; `target_value` is not among them |
| Any other writer? | No insert/update of `kpi_metrics.target_value` exists in any migration, script, or frontend file |
| Does any UI set it? | No. `src/pages/OKR.tsx` only *reads* `kpi_metrics.metric_key` to offer metric links |
| Does `user_goals.target_value` help? | No. `compute_business_health` has **0** references to `key_results` or `user_goals` |
| Any later migration patching this? | No. Of 9 migrations mentioning `compute_business_health`, none introduces a target fallback |

Therefore:

```
BusinessCommandCenter               always shows 'building the picture'
ExecutiveCockpit health card        always shows 'not yet available'
Prompt text                         'Set targets on your key metrics'
Target-setting surface              DOES NOT EXIST
```

`ExecutiveCockpit.tsx` tells the user to *"Set targets on your key metrics and
the health score will appear here"* tagged as a FACT. That instruction is not
actionable: there is no screen, RPC, or form that writes a metric target. The
dependence is one-directional — a UI element that requires a value nothing can
produce.

## Assessment against the required framing

```
Dashboard state exists      : YES  ('building the picture', live on main)
PR #137 contains remediation: PARTIAL — see below
Live user impact proven     : YES for the state; the *cause* is a dead end
                              rather than a load failure
Production defect           : CONFIRMED (dead end), NOT a hang
```

This corrects the earlier "UNCONFIRMED" position. The state is not merely
present — it is **permanently** present, because nothing in the system can
supply the value it waits on.

It also explains the earlier false lead. The intelligence RPCs are present and
responding (`business_brain`, `compute_business_health`, `current_business_health`
all return `42501` = exist). The dashboard is not failing to load; it is
loading successfully and reporting an honest `null`.

## What PR #137 does and does not fix

#137 introduces `commandCenterState.ts`, a 7-state machine
(`loading`, `error`, `insufficient_evidence`, `building_picture`,
`attention_required`, `action_available`, `ready`). It is a real improvement:

- every state carries a `summary`, a `knows`/`gaps` explanation, and a
  `RecommendedAction` with an `effect` and a `rationale`;
- `insufficient_evidence` is reached when the business has no records, and it
  visibly leads the user to create the earliest missing record;
- it distinguishes a read failure (`error`) from empty data
  (`insufficient_evidence`).

But the state machine **does not remove the dependency**. When `healthScore`
is `null` and evidence exists, #137 still lands in `building_picture`. It
explains the state far better and offers a next step, yet the root cause —
no way to set a metric target — remains.

**#137 is therefore necessary but not sufficient for this issue.**

## Real journeys (state transitions)

Simulated against the recorded thresholds, since live businesses were not
provisioned for this session:

| Business | Records | Targets set | State on main | State under #137 |
|---|---|---|---|---|
| Empty | none | none | `building the picture` | `insufficient_evidence`, with a create-first-record action |
| Partially populated | some | none | `building the picture` (permanent) | `building_picture`, explained, with a next action |
| Fully populated | many | **none possible** | `building the picture` (permanent) | `building_picture` (permanent) |

The "action availability" column is the finding: on main there is no action.
Under #137 there is always an action, but in the third row it still cannot
resolve the score.

## Recommended fix (narrow, not speculative)

This is a genuine dead end, so it warrants a fix — but a scoped one:

1. Add `set_metric_target(p_metric_key, p_target_value, p_period)` —
   membership-guarded, writing the single column that `compute_business_health`
   already reads. No schema change is required; the column exists.
2. Surface it on the health card that already asks for it, so the prompt text
   becomes actionable.
3. Consider reading `user_goals.target_value` as a secondary source, since that
   table already links to `metric_definitions.key` and a user can set it today
   via the goals UI. `compute_business_health` currently ignores it twice over.

Step 1 alone converts the dead end into a working loop and makes the existing
"set targets" copy truthful. Steps 2 and 3 are follow-ons.

This was **not** implemented here: it adds a write path to a scoring engine
that feeds the business state machine, and per the standing instruction not to
change scoring behaviour speculatively against live users, it should be landed
deliberately rather than appended to a verification session.
