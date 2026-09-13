# Avenize Design Constitution v2 — Source Migration Record

Date: 2026-09-13

The design/brand enforcement branch completed a deterministic source migration across rendered pages and components. Legacy blue/indigo/violet/purple/semantic status utility colors were mapped to the approved Avenize token layer; numeric arbitrary layout values were promoted to CSS variables so geometry is preserved rather than approximated; inline literal styling values were moved to semantic variables where mechanically safe.

The migration runner was intentionally branch-scoped and one-time. It was removed from the workflow after execution so normal development does not mutate source automatically.

This record does not declare the release gate closed. CI remains authoritative for the remaining interaction, accessibility, native-dialog, anti-slop, build, migration, security and E2E checks.
