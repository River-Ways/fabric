# LATER — Deferred from Customer One operational freeze

This file records work intentionally excluded from the frozen day-one path. Items are not deleted, abandoned or considered complete. Re-promote an item only when Customer One confirms a day-one dependency or evidence shows it blocks security, stability, legal compliance or the frozen journey.

## Deferred capabilities

- Payment collection, subscription checkout, provider callbacks, refunds and reconciliation.
- Advanced finance workflows beyond creating and viewing an invoice.
- Payroll, HR, leave, attendance and employee lifecycle beyond inviting one staff member and assigning a role.
- Projects, tasks, procurement, inventory, operations dashboards and advanced reporting.
- AI/Sarah, agents, intelligence dashboards, marketplace and optional integrations.
- SEO expansion, marketing redesign, Ads Gate and campaign optimization unrelated to the Ops Console lead handoff.
- Mobile packaging and nonessential UI polish.
- Advanced localization, multi-entity and enterprise administration.

## Deferred defects and cleanup

- Review all Supabase Security Advisor findings outside the frozen auth/staff/CRM/invoice surfaces; do not blanket-revoke SECURITY DEFINER functions without caller, ACL and business-purpose analysis.
- Reconcile the live Edge Function inventory with current source references and retire legacy extras only after a separate dependency review and explicit approval.
- Review all other route-level unfinished features and feature flags; hide only confirmed broken, out-of-scope surfaces with existing gating, without deleting data or weakening auth/RLS.
- Restore the complete Ads Gate and independent certification after the Customer One path and Ops Console lead handoff are proven.

## Rule

Every deferred item must retain a source reference, known impact and a reason it is not a Customer One blocker. Do not silently move a frozen-path defect here.
