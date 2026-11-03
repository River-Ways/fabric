# Avenize Decision Intelligence — adoption and rollout

**Implementation branch:** `feat/avenize-decision-intelligence-prototype`  
**Base:** `1fb8f88c7fe75e3e50b7be00b1b111ed6c2954d0`  
**Status:** isolated prototype with CRM second-opinion UI wiring; not deployed; not production-enabled.

## What this adds

- `supabase/functions/decision-intelligence/index.ts`: authenticated, tenant-bound, typed inference gateway.
- `src/lib/decisionIntelligence.ts`: typed frontend client wrapper.
- `src/components/CRMIntelligenceSurface.tsx`: opt-in lead-priority second opinion using minimal deal context; existing CRM call score remains authoritative.
- Four server-owned decision contracts: CRM lead intent, lead priority, business-event priority, and action risk.
- Optional Laya self-hosted adapter and Jev hosted API adapter.
- Shared metadata-only usage accounting through `platform_activity_events`; no second event bus or prompt store.
- No migrations, no model weights in the repository, no automatic business writes, and no execution authority.

This is deliberately a gateway foundation, not a claim that either model is already running. Avenize must not enable the UI until provider hosting, credentials, evaluation, and integration tests are complete.

## Verified source projects

- [Laya upstream](https://github.com/NandhaKishorM/laya): Apache-2.0 open-weight typed-decision model; supports Python and a TypeScript ONNX runtime.
- [Laya TypeScript runtime](https://github.com/NandhaKishorM/laya/tree/main/laya-ts): Node CPU/CUDA and browser WebGPU/WASM. This is not a drop-in Cloudflare Worker runtime; the model bundle and ONNX runtime need a separately tested host.
- [Jev](https://typesafe.ai/): hosted, commercial typed-decision API. Credentials and external data processing must be handled server-side and explicitly authorised.
- [Independent Laya/Jev lab](https://github.com/yibie/laya-jev-lab): useful exploratory evidence, not an Avenize acceptance benchmark. Its 40-case support-ticket sample found 57% Laya vs 78% Jev accuracy and documented confident-but-wrong Laya outputs. Do not copy its 0.60 cascade threshold as a production threshold.

## Runtime configuration

Configure only as encrypted Supabase Edge Function secrets after the isolated service has passed review:

| Secret / variable | Purpose |
|---|---|
| `LAYA_DECISION_URL` | Private HTTPS endpoint running the Laya TypeScript/Python adapter |
| `LAYA_DECISION_TOKEN` | Bearer token for that private adapter |
| `TYPESAFE_API_KEY` | Jev API key; never expose to the browser |
| `TYPESAFE_MODEL` | Optional model identifier; defaults to `jev-latest` |

The Laya adapter endpoint must accept the upstream typed-decision request envelope and return an object containing `answers.decision.choice`, `answers.decision.confidence`, and optional `answers.decision.probabilities`. This is an Avenize adapter contract, not a claim that upstream Laya itself exposes this exact HTTP endpoint.

Do not provision a new paid host or add paid spend without owner approval. Until a Laya endpoint is available, Laya is unavailable. Until a Jev key is configured and the caller opts into external processing for that request, Jev is not called.

## Safety and data handling

1. Caller JWT is validated; the requested business must match a `staff` membership for that user.
2. Decision type and criteria are server-owned allowlists. Callers cannot supply arbitrary model instructions or categories.
3. Input is capped at 4,000 characters. Common email addresses and phone-number patterns are redacted before model forwarding. This is not complete anonymisation; do not send sensitive employee, payroll, health, authentication, or payment data.
4. Jev is a third-party service. The caller must explicitly set `externalProcessingConsent: true` for that request before Jev can receive the context.
5. Usage is counted from `platform_activity_events` metadata under the existing 100-request daily per-business cap. Prompt and answer contents are not stored.
6. Every result is advisory. `executionAllowed` is always false. Sensitive action/event categories always require human review. No model output can grant permissions, approve payments, post journals, alter payroll, send external messages, or execute irreversible changes.
7. Model confidence is not proof. The gateway treats low confidence, small probability margin, multi-intent messages, and risk-sensitive questions conservatively. High-confidence errors remain possible; only Avenize's deterministic rules and human review can authorise consequential actions.
8. Provider failures return no decision or a review-required candidate; they do not fail open into execution.

## Rollout sequence

### DI-01 — gateway contract and CRM pilot affordance (this branch)
- Review the edge function, TypeScript wrapper, and CRM second-opinion interaction.
- Add unit/contract tests for membership denial, unknown decision key, malformed provider payload, timeout, missing credentials, multi-intent escalation, external-consent denial, risk-sensitive review, and usage cap.
- Verify TypeScript/Deno compatibility against the repository's pinned runtime and function configuration.
- Keep the function undeployed until those checks pass.

### DI-02 — Laya service
- Select a supported host only after comparing CPU/GPU requirements, memory, model download size, cold start, throughput, and cost.
- Build a private authenticated adapter using upstream `laya-ts` ONNX runtime or Python runtime.
- Pin exact upstream commit, package version, checkpoint revision, model checksum, and license.
- Prove the adapter's typed response contract with golden tests. Never rely on MLX-only Apple Silicon measurements for Cloudflare production estimates.

### DI-03 — Jev service
- Confirm current API contract, commercial terms, retention/data-processing terms, and key management.
- Add secret only after owner approval and a clear external-processing disclosure.
- Verify timeout, rate-limit, 4xx/5xx, malformed response, and cost accounting.

### DI-04 — Avenize evaluation
- Build tenant-safe golden datasets from synthetic or explicitly approved, de-identified examples.
- Include single-intent, multi-intent, boundary, adversarial, Nigerian English, and representative multilingual cases.
- Measure per-class precision/recall, confusion matrix, calibration, selective risk, false-negative rate, p50/p95 latency, provider escalation rate, and cost per 1,000 decisions.
- Compare deterministic baseline, Laya, Jev, and cascade on identical fixtures.
- Do not accept one global confidence threshold without per-domain calibration and a minimum sample size.
- Require no cross-tenant access, no PII leakage, and no model-triggered business mutation.

### DI-05 — product activation
- Expand CRM lead intent/priority beyond the current opt-in lead-priority second opinion only after provider tests pass.
- Use existing `smart_call_list`, `forecast_integrity`, `claims`, and `business_events` as evidence sources; do not create duplicate scoring tables or event systems.
- Add operational event triage only after event provenance and entity ownership are verified.
- Connect Sarah only through existing approval/action protocols. A typed decision may propose or route work; Sarah's existing deterministic authorisation and human-approval checks remain authoritative.
- Roll out behind a disabled-by-default feature flag, then a small internal pilot. No auto-execution.

## Release acceptance

This branch is not complete for production until the provider adapters are actually runnable, tests are passing on the exact commit, usage limits are proven, PII handling is reviewed, model quality meets pre-agreed per-task thresholds, and an independent reviewer checks the exact candidate SHA. Do not merge, deploy, migrate, or add paid infrastructure as part of this prototype.
