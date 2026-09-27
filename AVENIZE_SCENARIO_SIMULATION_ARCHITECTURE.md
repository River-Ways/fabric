# Avenize Scenario Simulation Architecture

Avenize already has deterministic business simulation at /app/simulation. This work extends that capability into a Scenario Rehearsal layer inspired by the useful architectural idea behind MiroFish: represent a situation as interacting actors, apply a scenario, observe the chain of effects, and return an auditable decision brief.

This is not a copy or embedded distribution of MiroFish. The upstream MiroFish repository is AGPL-3.0 and uses OASIS, LLMs and Zep Cloud. Avenize keeps its own production architecture and licensing boundary.

## Avenize position

Business intelligence: What is happening now?

Scenario rehearsal: If I change this, what could happen across the business?

Decision: The owner or authorized person decides.

The scenario layer is advisory. It never executes a business change and never presents a deterministic model as a prediction guarantee.

## First implementation

1. Build a baseline from supplied and verified business metrics.
2. Define the scenario shock.
3. Rehearse impacts across Customer, Sales, Finance, Operations and People.
4. Run a small fixed causal chain.
5. Return outcome estimates, actor impacts, causal chain, assumptions, evidence requirements and limitations.
6. Persist through the existing simulations approval lifecycle when the user requests approval.

No external AI API is required.

## Why this boundary matters

MiroFish documents that its current implementation should not be treated as a scientifically calibrated classical agent-based model and does not automatically provide calibrated prediction confidence or causal validity. Avenize therefore uses the concept as decision rehearsal, not as an autonomous prediction oracle.

## Future adapter

A future self-hosted simulation adapter may provide richer agent behavior behind the same Scenario Rehearsal contract. It must remain isolated from the core Avenize application and pass tenant isolation, data minimization, reproducibility, auditability, cost controls, failure isolation and licensing review.

The deterministic engine remains the fallback and the source of truth for factual business metrics.
