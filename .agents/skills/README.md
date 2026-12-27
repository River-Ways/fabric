# Avenize agent skills

This directory uses Addy Osmani's Agent Skills as a selectively adopted workflow toolkit for this established codebase.

## Current rollout: brownfield Phase 1

- `context-engineering`: load verified project context and preserve task handoffs.
- `code-review-and-quality`: review every non-trivial change across correctness, readability, architecture, security and performance.
- `debugging-and-error-recovery`: reproduce, localize, reduce, fix and guard defects.
- `doubt-driven-development`: independently challenge important claims and risky changes before acceptance.

The rollout is incremental and verification-first. Add later skills only when the corresponding phase is ready; do not preload the entire upstream pack into every task.

## Avenize authority and safety overlay

The upstream skills are generic. Avenize's root `AGENTS.md`, `CLAUDE.md`, domain constitutions, security contracts and current owner decisions remain authoritative where project-specific details differ.

- Avenize's release sequence is **fix → verify → independently validate → certify → close**.
- A changed implementation is not verified, integrated or released merely because code exists or a build passes.
- Preserve tenant isolation, RLS, server-side payment truth, webhook verification and auditability.
- Vercel is the intended authoritative hosting/deployment platform; do not cut production traffic over or change DNS without explicit approval and verified readiness.
- Keep Vercel on Free/Hobby unless the owner explicitly approves a paid upgrade.
- Do not merge, deploy, apply production migrations, modify customer data, execute live payments or disclose secrets without the required authorization.
- A failed job before runner allocation or with zero executed steps is infrastructure-blocked, not a code failure and not a pass.

## Provenance

Upstream: https://github.com/addyosmani/agent-skills
Pinned upstream commit: 702dac3bb2282d8c88c003acb15070e21331cd08
License: MIT; see `ADDY-AGENT-SKILLS-LICENSE.txt`.
