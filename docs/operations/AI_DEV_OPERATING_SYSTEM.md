# Avenize Multi-Agent Development Operating System

## Purpose

This repository can be worked on by multiple AI development tools, including Cursor, Lovable, Claude Code, Codex, Copilot, OpenHands, and browser/test agents. They are interchangeable workers around one source of truth: the Git repository plus the Avenize constitutions and evidence gates.

## How the tools complement each other

- Lovable: rapid UI concepts and interaction experiments; changes must be reconciled into the canonical application rather than becoming a parallel product.
- Cursor/Claude Code/Codex/OpenHands: repository-scale implementation, debugging, refactoring, and test work.
- Browser agents: actual interaction verification, including navigation, forms, mobile viewport behavior, loading/error states, and console errors.
- Supabase tooling: schema, RLS, migrations, Edge Functions, and data-contract verification.
- Vercel/Cloudflare tooling: deployment, revision, logs, routing, and production evidence.

No tool is authoritative by itself.

Authority and escalation are defined in
[`DEVELOPMENT_AUTHORITY_PROTOCOL.md`](./DEVELOPMENT_AUTHORITY_PROTOCOL.md):
delegated execution, controlled escalation, and the gates that stay with
the owner.

## Work packet

Every substantial task should be expressible as:

1. Goal
2. User journey affected
3. Current evidence
4. Authoritative implementation
5. Smallest safe change
6. Regression tests
7. Required gates
8. Production verification
9. Remaining blockers

## Operational gates

### Source
- Relevant constitution read
- Current implementation inspected
- No competing legacy authority introduced

### Code
- Typecheck passes
- Unit/integration tests pass
- Build passes
- Lint/contract checks applicable to the change pass

### UX
- Loading/success/error/empty states exist where applicable
- Desktop and mobile behavior checked
- Browser console/runtime errors checked
- Primary journey completes rather than merely rendering

### Data/security
- RLS and authorization remain intact
- Canonical state transitions remain authoritative
- Migrations are coherent and reversible where practical
- Secrets are not committed

### Release
- Deployment succeeds
- Correct production host is verified
- Deployed revision is identified
- Production journey is exercised where reachable
- External blockers are explicitly classified

## Continuous closure loop

When a gate fails, the next action is determined from the evidence. Do not return to the user merely to ask what to do next when the repository and acceptance criteria already define the next safe step.

`inspect -> classify -> fix -> test -> verify -> release -> re-scan`

The loop ends only when all required gates for the stated operational goal are either verified or explicitly blocked by an external condition that requires owner/platform action.

## Evidence language

Use these labels consistently:

- `VERIFIED`: directly observed by an executed check.
- `LOCAL`: verified only in a local environment.
- `PREVIEW`: verified only on a preview deployment.
- `PRODUCTION`: verified on the intended production host/revision.
- `BLOCKED_EXTERNAL`: the check could not execute because of an external constraint.
- `OWNER_DECISION`: a product/business choice is required.

Never convert LOCAL, PREVIEW, or an unexecuted check into PRODUCTION evidence.
