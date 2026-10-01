# CRM Sales OS — Deskcomm-inspired implementation

Avenize CRM now includes a sales-operating layer inspired by the strongest documented DeskcommCRM patterns, adapted to Avenize's broader Business OS.

## Implemented

- Revenue radar from the canonical `smart_call_list` view.
- Evidence-backed forecast integrity checks from `forecast_integrity`.
- Cold-deal detection using real deal activity timestamps.
- Pre-call relationship context through the existing CRM intelligence layer.
- Sarah actions for stalled-revenue recovery, follow-up preparation, and customer briefings.
- Explicit human/AI boundary: Sarah prepares recommendations; consequential execution remains subject to Avenize permissions and approval rules.
- Business-scoped queries only; the intelligence views run with `security_invoker = true` so underlying RLS remains authoritative.
- CRM remains connected to the wider Avenize business graph rather than becoming a WhatsApp-only sales tool.
- Existing CRM primitives remain the source of truth for contacts, leads, deals, stages, owners and assignees.

## Operational model

Capture → qualify → understand → prioritize → prepare next action → human/approved execution → audit/learn.

The sales layer does not create a second CRM database or duplicate deal state.

## Deskcomm concepts deliberately adapted

Deskcomm's AI qualification, follow-up, stalled-conversation radar, AI/human handoff and agent-operated CRM concepts are represented through Avenize's existing CRM intelligence, Sarah, automations, permissions and business-context architecture.

Avenize intentionally keeps the wider relationship graph: CRM → meetings → finance → projects → support → people.

## Verification requirements

Before production promotion, verify:

1. `smart_call_list` returns only the active business's deals.
2. `forecast_integrity` returns evidence-backed discrepancies only.
3. Sarah action links open the CRM prompts correctly.
4. Staff/manager visibility continues to follow existing RLS and CRM permissions.
5. Production browser verification confirms the CRM Sales OS panel renders without console errors.
