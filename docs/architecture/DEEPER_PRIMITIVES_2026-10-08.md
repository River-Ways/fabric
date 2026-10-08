# Avenize Deeper Primitive Pass — 2026-10-08

This pass extends the canonical Business OS primitive contract without creating new domain silos.

## Newly enforced cross-module primitives

- **Ownership** — distinguishes canonical record ownership from task assignment; reusable for deals, records, projects, assets and approvals.
- **Attachment** — one platform concept for files attached to comments, records, meetings and capture flows, while existing domain metadata/storage remain authoritative.
- **Provenance** — preserves where a fact came from (user/system/AI/event/audit) so AI and executive intelligence can distinguish evidence from inference.

## Why these matter

The first depth closure established the core nouns of the Business OS. This pass closes three cross-cutting semantics that otherwise tend to be recreated differently by each module.

### Rule

Do not create a module-specific ownership, attachment or provenance model when the existing platform primitive can carry the relationship.

This is a contract-layer change only; it does not invent parallel database tables.
