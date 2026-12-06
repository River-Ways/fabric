-- A user's goals and pins must remain independent across business scopes.
\set ON_ERROR_STOP on
BEGIN;

INSERT INTO auth.users (id, email)
VALUES ('c2770000-0000-4000-8000-000000000001', 'personal-scope@policy-test.invalid')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.organizations (id, name)
VALUES ('a2770000-0000-4000-8000-000000000001', 'Personal Scope Test Org')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.businesses (id, name, organization_id, base_currency)
VALUES
  ('b2770000-0000-4000-8000-000000000001', 'Personal Scope One', 'a2770000-0000-4000-8000-000000000001', 'NGN'),
  ('b2770000-0000-4000-8000-000000000002', 'Personal Scope Two', 'a2770000-0000-4000-8000-000000000001', 'NGN')
ON CONFLICT (id) DO NOTHING;

-- Same user and title in two businesses must produce two rows; repeating the
-- same scoped upsert updates only that business's row.
INSERT INTO public.user_goals (user_id, business_id, category, title, description)
VALUES
  ('c2770000-0000-4000-8000-000000000001', 'b2770000-0000-4000-8000-000000000001', 'general', 'Improve retention', 'Business one'),
  ('c2770000-0000-4000-8000-000000000001', 'b2770000-0000-4000-8000-000000000002', 'general', 'Improve retention', 'Business two')
ON CONFLICT (user_id, business_id, title)
DO UPDATE SET description = EXCLUDED.description;

INSERT INTO public.user_goals (user_id, business_id, category, title, description)
VALUES ('c2770000-0000-4000-8000-000000000001', 'b2770000-0000-4000-8000-000000000001', 'general', 'Improve retention', 'Business one updated')
ON CONFLICT (user_id, business_id, title)
DO UPDATE SET description = EXCLUDED.description;

INSERT INTO public.user_pinned_items (user_id, business_id, entity_type, entity_id, pin_label)
VALUES
  ('c2770000-0000-4000-8000-000000000001', 'b2770000-0000-4000-8000-000000000001', 'module', 'crm', 'CRM one'),
  ('c2770000-0000-4000-8000-000000000001', 'b2770000-0000-4000-8000-000000000002', 'module', 'crm', 'CRM two')
ON CONFLICT (user_id, business_id, entity_type, entity_id)
DO UPDATE SET pin_label = EXCLUDED.pin_label;

DO $assertions$
DECLARE
  v_goals integer;
  v_pins integer;
  v_one_description text;
BEGIN
  SELECT count(*) INTO v_goals
  FROM public.user_goals
  WHERE user_id = 'c2770000-0000-4000-8000-000000000001'
    AND title = 'Improve retention';

  SELECT count(*) INTO v_pins
  FROM public.user_pinned_items
  WHERE user_id = 'c2770000-0000-4000-8000-000000000001'
    AND entity_type = 'module'
    AND entity_id = 'crm';

  SELECT description INTO v_one_description
  FROM public.user_goals
  WHERE user_id = 'c2770000-0000-4000-8000-000000000001'
    AND business_id = 'b2770000-0000-4000-8000-000000000001'
    AND title = 'Improve retention';

  IF v_goals <> 2 OR v_pins <> 2 OR v_one_description <> 'Business one updated' THEN
    RAISE EXCEPTION 'Business-scoped personalization upserts failed: goals %, pins %, first description %', v_goals, v_pins, v_one_description;
  END IF;

  RAISE NOTICE 'PASS: personal goals and pins upsert independently in each business without tenant retagging';
END;
$assertions$;

ROLLBACK;
