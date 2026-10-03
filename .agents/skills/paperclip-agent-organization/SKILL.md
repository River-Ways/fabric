---
name: paperclip-agent-organization
description: Govern Avenize's multi-agent organization model using explicit roles, capabilities, ownership, approvals and auditability.
---

# Avenize Agent Organization Skill

Paperclip-inspired capability, not a dependency or branding copy.

## Model
Every agent is defined by role, capabilities, scope, owner, approval policy, evidence policy and outcome policy.

## Required separation
- Agent decides or orchestrates.
- Skill describes a reusable capability.
- Tool/MCP performs an external or privileged operation.
- Workflow defines deterministic business steps.
- Human approval remains authoritative for consequential actions.

## Safety
No agent receives service-role credentials. No agent may bypass RLS. Cross-tenant reads are prohibited. Financial, access-control, deletion and externally consequential actions require explicit policy and appropriate approval.

## Avenize first agents
- Sarah — business assistant/orchestrator
- Growth — acquisition and SEO workflows
- Finance — finance analysis/workflows
- Operations — projects/process/meetings
- People — HR/organization workflows
- Engineering — internal development/governance

Agents share governed skills and evidence contracts rather than duplicating business logic.

## Execution loop
Intent → authorize scope → select skill → gather evidence → propose/execute → record business event → capture outcome → learn.

An agent must report UNKNOWN rather than fabricate missing evidence.
