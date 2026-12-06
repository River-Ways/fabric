-- Personal workspace records are user-owned but also business-scoped.
-- Their conflict keys must include business_id so the same user can maintain
-- the same goal title or pin in multiple businesses without retagging an
-- existing row (which the tenant-immutability trigger correctly rejects).
ALTER TABLE public.user_goals
  DROP CONSTRAINT IF EXISTS user_goals_unique;

ALTER TABLE public.user_goals
  ADD CONSTRAINT user_goals_user_business_title_key
  UNIQUE (user_id, business_id, title);

ALTER TABLE public.user_pinned_items
  DROP CONSTRAINT IF EXISTS user_pinned_items_unique;

ALTER TABLE public.user_pinned_items
  ADD CONSTRAINT user_pinned_items_user_business_entity_key
  UNIQUE (user_id, business_id, entity_type, entity_id);
