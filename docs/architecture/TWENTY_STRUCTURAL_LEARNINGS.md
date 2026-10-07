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

## Next integration
1. Register core CRM objects and fields.
2. Register cross-module objects.
3. Build a reusable metadata-driven record/view renderer.
4. Add user-facing custom fields.
5. Add relation-aware record pages and unified timeline.
6. Let Sarah resolve object/field/relation metadata before actions.
