# Avenize Open-Source Capability Constitution

**Status:** Adopted
**Scope:** AI workforce, memory, skills, browser execution, durable automation, voice, meetings, creative intelligence and communication quality.

## Rule 1 — Learn before importing
Open-source repositories are reference implementations first. Avenize must not add a dependency merely because a repository demonstrates a useful feature.

## Rule 2 — Avenize remains the system of record
External projects may provide patterns or replaceable adapters. They must not become a second business-logic layer, authorization boundary, payment ledger, tenant boundary or source of truth.

## Rule 3 — Capability map
The initial capability map is:
- Paperclip patterns → AI workforce and bounded delegation.
- Mem0 / Graphiti patterns → tenant-scoped memory and temporal business relationships.
- Anthropic Skills / Superpowers patterns → reusable specialist skills and disciplined execution.
- Browser Use / Playwright MCP patterns → controlled computer-use execution.
- Trigger.dev / n8n patterns → durable, retryable, idempotent workflows.
- Pipecat / LiveKit Agents patterns → realtime voice and multimodal interaction.
- Loqui patterns → meeting evidence, transcription and structured follow-up.
- LogoSkill patterns → brand/creative assistance.
- Humanizer patterns → communication-quality pass without changing factual meaning.

## Rule 4 — Safety
Every autonomous action remains subject to the existing Avenize authority ladder, approval boundary, tenant RLS, audit trail, verification and circuit-breaker controls.

## Rule 5 — Memory
Memory must be:
- business-scoped;
- purpose-scoped;
- attributable to a source;
- confidence-aware;
- optionally time-bounded;
- deletable;
- never used to override authoritative records.

## Rule 6 — Skills
A skill is a bounded capability contract, not a free-form prompt. It declares objective, inputs, allowed tools, risk class, output evidence and verification requirements.

## Rule 7 — Computer use
Browser/computer-use actions are treated as external side effects. They require explicit evidence, idempotency where possible and approval when the action is consequential.

## Rule 8 — Voice and meetings
Recording/transcription must respect consent and existing meeting policies. Meeting intelligence produces evidence and proposed actions; it does not silently mutate business records.

## Rule 9 — Closeout
A capability is not considered implemented until code, tests, security/tenant boundaries and the real user journey are verified.
