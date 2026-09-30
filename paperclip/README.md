# Avenize + Paperclip

This directory is a Paperclip Agent Company package for coordinating the remaining Avenize engineering and launch work.

## Import

From a Paperclip installation, import this package as a company:

```bash
npx paperclipai company import --from ./paperclip
```

Then configure runtime adapters for the agents in Paperclip. Keep provider keys and machine-specific paths out of this repository.

## Mission

Use Paperclip as the **control plane**, not as a replacement for Avenize. The Avenize repo remains the product source of truth. Paperclip coordinates agents, goals, work, approvals, budgets, and evidence.

## Initial org

CEO
- CTO / Engineering
  - Security & Compliance Lead
  - QA & Release Lead
- Product & UX Lead
- Growth & Launch Lead

## Primary project

**Avenize Production Closeout**

Workspace:
- Repository: `https://github.com/akinsify00511-cpu/fabric`
- Primary ref: `main`

The team should continuously reconcile repository state, automated tests, production checks, deployment state, payment verification, security posture, and launch readiness.

## Definition of done

A closeout item is complete only when:
- implementation exists in Git,
- relevant automated checks pass,
- production behavior is verified where applicable,
- security/data controls remain intact,
- deployment state is confirmed,
- evidence is recorded in the task/PR,
- and any remaining human action is explicitly separated from code completion.
