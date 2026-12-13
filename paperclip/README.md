# Avenize + Paperclip

This directory is the optional Paperclip Agent Company package for coordinating Avenize engineering and launch work.

## Canonical source of truth

- Repository: https://github.com/River-Ways/fabric
- Primary ref: `main`
- Work queue: GitHub Issues
- Implementation and review record: GitHub Pull Requests

The former `akinsify00511-cpu/fabric` repository path is obsolete. Do not create work against it.

## Import

From an authorized Paperclip installation, import this package:

```bash
npx paperclipai company import --from ./paperclip
```

Then configure runtime adapters for the agents in Paperclip. Keep provider keys, tokens, machine-specific paths, and private runtime configuration out of this repository.

**Important:** this package is configuration, not a running agent pool. Importing it does not provision workers, model access, credentials, or a scheduler. Runtime activation must be separately authorized and verified.

## Mission

Use Paperclip as an optional **coordination control plane**, not as a replacement for Avenize. Avenize remains the product, code, business-data, authorization, and production source of truth. Paperclip may coordinate goals, agents, work, approvals, budgets, and evidence while linking back to canonical GitHub records.

Do not create a second task queue or duplicate agent role system.

## Initial org

CEO
- CTO / Engineering
  - Security & Compliance Lead
  - QA & Release Lead
- Product & UX Lead
- Growth & Launch Lead

Retain the existing Avenize role model. Activate specialists only when a task requires them.

## Primary project

**Avenize Production Closeout**

Workspace:
- Repository: `https://github.com/River-Ways/fabric`
- Primary ref: `main`

The team reconciles repository state, automated tests, production checks, deployment state, payment verification, security posture, and launch readiness.

## Operating contract

See [FACTORY_OPERATING_CONTRACT.md](./FACTORY_OPERATING_CONTRACT.md) for the work lifecycle, safety boundaries, evidence classes, runtime activation boundary, and initial milestone.

## Definition of done

A closeout item is complete only when:
- implementation exists in Git;
- relevant automated checks pass against the exact proposed SHA;
- independent validation is recorded;
- production behavior is verified where applicable;
- security/data controls remain intact;
- deployment state is confirmed where relevant;
- evidence is recorded in the issue/PR;
- remaining human actions are explicitly separated from code completion.
