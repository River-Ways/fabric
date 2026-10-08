# Avenize business graph primitives

Twenty's strongest architectural lesson is treating **objects, fields, relations and views as first-class metadata**. Avenize already has domain tables, RLS, activity timelines, saved searches and automations. This layer gives those systems a common structural contract without replacing authoritative domain tables.

## Adopted
- Object metadata with stable semantic keys.
- Field metadata with types, validation, visibility, filtering and sorting.
- Explicit directional relationships and inverse labels.
- Saved table, Kanban, calendar and list views.
- Side-panel vs full record-page behavior.

## Deliberate differences
- Avenize keeps domain tables authoritative rather than adopting a generic EAV record store.
- Everything is tenant-scoped by business_id.
- Finance, People, Projects, Inventory and other Business OS domains remain first-class.
- Sarah and automations can consume metadata through governed APIs later.
- RLS remains the security boundary.

## Integration status — 2026-10-08
The architectural follow-through is now closed as a platform contract:
- Core business objects are registered in `business_objects` against authoritative domain tables.
- Cross-module relationships are represented by `business_object_relations` and the existing context graph.
- Field/view metadata is represented by `business_object_fields` and `business_object_views`.
- Tenant-safe business search is exposed through `business_search` and the Command Palette.
- Activity/timeline infrastructure already exists and remains canonical.
- Sarah has governed business context/memory/action infrastructure to consume these layers without creating a parallel data model.
- `src/lib/businessPrimitiveRegistry.ts` now prevents new feature work from inventing parallel primitives.

The UI remains composition-first: domain pages may render specialized experiences, but they must consume the canonical object, relationship, activity, search and identity primitives.
