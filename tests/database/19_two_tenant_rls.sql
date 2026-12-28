-- Adversarial two-tenant RLS check using an authenticated owner from tenant A.
\set ON_ERROR_STOP on

BEGIN;

INSERT INTO public.organizations (id, name)
VALUES ('aa000000-0000-4000-8000-000000000019', 'RLS Isolation Org')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.businesses (id, name, organization_id)
VALUES
  ('bb000000-0000-4000-8000-000000000019', 'RLS Tenant A', 'aa000000-0000-4000-8000-000000000019'),
  ('bb000000-0000-4000-8000-000000000029', 'RLS Tenant B', 'aa000000-0000-4000-8000-000000000019')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.staff (id, business_id, user_id, name, email, role, active)
VALUES (
  'dd000000-0000-4000-8000-000000000019',
  'bb000000-0000-4000-8000-000000000019',
  'cc000000-0000-4000-8000-000000000019',
  'RLS Test Owner',
  'rls-owner@journey.test',
  'owner',
  true
)
ON CONFLICT (id) DO NOTHING;

SET LOCAL ROLE authenticated;
SELECT set_config(
  'request.jwt.claims',
  '{"sub":"cc000000-0000-4000-8000-000000000019","role":"authenticated"}',
  true
);
SELECT set_config('request.jwt.claim.role', 'authenticated', true);
SELECT set_config('request.jwt.claim.sub', 'cc000000-0000-4000-8000-000000000019', true);

DO $$
DECLARE
  v_own_visible integer;
  v_other_visible integer;
  v_rows integer;
BEGIN
  SELECT count(*) INTO v_own_visible
  FROM public.businesses
  WHERE id = 'bb000000-0000-4000-8000-000000000019';

  SELECT count(*) INTO v_other_visible
  FROM public.businesses
  WHERE id = 'bb000000-0000-4000-8000-000000000029';

  IF v_own_visible <> 1 THEN
    RAISE EXCEPTION 'tenant A owner cannot read own business through RLS';
  END IF;
  IF v_other_visible <> 0 THEN
    RAISE EXCEPTION 'tenant A owner can read tenant B business through RLS';
  END IF;

  UPDATE public.businesses
  SET name = 'RLS Tenant B Tampered'
  WHERE id = 'bb000000-0000-4000-8000-000000000029';
  GET DIAGNOSTICS v_rows = ROW_COUNT;
  IF v_rows <> 0 THEN
    RAISE EXCEPTION 'tenant A owner modified tenant B business through RLS';
  END IF;

  UPDATE public.businesses
  SET name = 'RLS Tenant A Verified'
  WHERE id = 'bb000000-0000-4000-8000-000000000019';
  GET DIAGNOSTICS v_rows = ROW_COUNT;
  IF v_rows <> 1 THEN
    RAISE EXCEPTION 'tenant A owner cannot update own business through RLS';
  END IF;
END;
$$;

RESET ROLE;
ROLLBACK;

SELECT 'two-tenant business RLS assertions passed' AS result;
