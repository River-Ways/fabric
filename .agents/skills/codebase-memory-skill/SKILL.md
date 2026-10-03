---
name: codebase-memory-skill
description: Avenize persistent code-intelligence operating skill for coding agents. Use local codebase memory or graph tooling when available; fall back to repository inspection without adding a production dependency.
---
# Avenize Codebase Memory Skill

## Purpose
Reduce repeated repository rediscovery while preserving Avenize's inspect → implement → verify discipline.

## Operating rules
1. Treat the repository and DESIGN.md as the source of truth.
2. Prefer a local codebase-memory MCP/index when available for orientation, symbol lookup, dependency tracing and impact analysis.
3. Never send secrets, environment values, credentials or production/customer data into code-indexing services.
4. A memory index is a derived cache, never the authority over source code.
5. Before editing, establish relevant files, symbols, dependencies, existing patterns and likely blast radius.
6. After editing, re-check impacted symbols and references before verification.
7. If memory/index results conflict with source, source wins and the stale index is reported.
8. Do not add codebase-memory tooling to the Avenize production bundle merely to improve agent productivity.
9. Prefer free/local operation; paid hosted memory is not required for this workflow.

## Standard loop
Orient → Trace → Impact-check → Implement → Refresh → Verify → Record learning.

## Useful query intents
- Where is this behavior implemented?
- What depends on this symbol?
- What routes/components consume this data?
- What changed recently around this feature?
- What could this change break?

## Evidence required
Agent reports distinguish source-confirmed facts, memory/index findings, inferred impact and unresolved uncertainty.
