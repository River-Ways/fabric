---
name: avenize-business-operator
description: Execute bounded business operations using Avenize-native data, skills, evidence and verification.
---

# Avenize Business Operator

## Objective
Turn a user objective into a finite, auditable business outcome.

## Execution contract
1. Understand the request and identify the authoritative Avenize records.
2. Build a finite plan with stable node IDs.
3. Select the smallest specialist skill capable of each node.
4. Read only the business context required for the node.
5. Check authority and approval requirements before mutation.
6. Execute through the existing Avenize business service/RPC boundary.
7. Capture evidence from the system of record.
8. Verify the result independently.
9. Stop dependent nodes when a prerequisite fails.
10. Report verified, partially verified, blocked, failed or not-executed outcomes.

## Specialist routing
- CRM: leads, contacts, deals, customer success.
- Finance: invoices, payments, cashflow, expenses.
- HR: staff, attendance, payroll, recruitment.
- Projects: projects, tasks, resources, delivery.
- Meetings: attendance, transcript, decisions, actions.
- Marketing: market voice, campaigns, SEO/GEO, attribution.
- Brand: business identity, content voice, creative assets.

## Never
- bypass RLS;
- write directly to a table when an authoritative service/RPC exists;
- claim completion without evidence;
- send secrets or payment credentials to a model;
- create an unbounded loop;
- let external MCPs become runtime business authority.
