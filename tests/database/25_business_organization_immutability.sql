-- Prove that a browser-authenticated business owner cannot transfer a
-- business from one organization to another, while ordinary row state remains.
\set ON_ERROR_STOP on
BEGIN;

DO $installed$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_trigger t
    WHERE t.tgrelid = 'public.businesses'::regclass
      AND t.tgname = 'businesses_organization_transfer_guard'
      AND NOT t.tgisinternal
      AND pg_get_triggerdef(t.oid) ILIKE '%UPDATE OF organization_id%'
  ) THEN
    RAISE EXCEPTION 'Business organization transfer guard is not installed';
  END IF;
END;
$installed$;

-- Two distinct organization identities model a transfer into an unrelated
-- tenant. The same production trigger function is exercised in isolation.
CREATE TEMP TABLE organization_transfer_probe (
  id integer PRIMARY KEY,
  organization_id uuid NOT NULL
);
CREATE TRIGGER organization_transfer_probe_guard
BEFORE UPDATE OF organization_id ON organization_transfer_probe
FOR EACH ROW
EXECUTE FUNCTION public.prevent_business_organization_transfer();

INSERT INTO organization_transfer_probe (id, organization_id)
VALUES (1, 'a2500000-0000-4000-8000-000000000001');

GRANT SELECT, UPDATE ON organization_transfer_probe TO authenticated;
CREATE OR REPLACE FUNCTION public.test_organization_transfer_definer()
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
BEGIN
  UPDATE pg_temp.organization_transfer_probe
     SET organization_id = 'b2500000-0000-4000-8000-000000000002'
   WHERE id = 1;
END;
$function$;
REVOKE ALL ON FUNCTION public.test_organization_transfer_definer() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.test_organization_transfer_definer() TO authenticated;
CREATE OR REPLACE FUNCTION public.test_organization_transfer_definer()
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
BEGIN
  UPDATE pg_temp.organization_transfer_probe
     SET organization_id = 'b2500000-0000-4000-8000-000000000002'
   WHERE id = 1;
END;
$function$;
REVOKE ALL ON FUNCTION public.test_organization_transfer_definer() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.test_organization_transfer_definer() TO authenticated;
SET LOCAL ROLE authenticated;
SELECT set_config(
  'request.jwt.claims',
  '{"sub":"a2500000-0000-4000-8000-000000000099","role":"authenticated"}',
  true
);

DO $behavior$
DECLARE
  v_rejected boolean := false;
  v_organization_id uuid;
BEGIN
  BEGIN
    UPDATE organization_transfer_probe
    SET organization_id = 'b2500000-0000-4000-8000-000000000002'
    WHERE id = 1;
  EXCEPTION WHEN insufficient_privilege THEN
    v_rejected := true;
  END;

  IF NOT v_rejected THEN
    RAISE EXCEPTION 'Authenticated business owner transferred business into an unrelated organization';
  END IF;

  SELECT organization_id INTO v_organization_id
  FROM organization_transfer_probe
  WHERE id = 1;

  IF v_organization_id <> 'a2500000-0000-4000-8000-000000000001' THEN
    RAISE EXCEPTION 'Business organization_id changed despite the transfer guard';
  END IF;

  v_rejected := false;
  BEGIN
    PERFORM public.test_organization_transfer_definer();
  EXCEPTION WHEN insufficient_privilege THEN
    v_rejected := true;
  END;
  IF NOT v_rejected THEN
    RAISE EXCEPTION 'SECURITY DEFINER function bypassed authenticated organization immutability';
  END IF;

  v_rejected := false;
  BEGIN
    PERFORM public.test_organization_transfer_definer();
  EXCEPTION WHEN insufficient_privilege THEN
    v_rejected := true;
  END;
  IF NOT v_rejected THEN
    RAISE EXCEPTION 'SECURITY DEFINER function bypassed authenticated organization immutability';
  END IF;

  RAISE NOTICE 'PASS: cross-organization transfer is denied for authenticated browser roles';
END;
$behavior$;

RESET ROLE;
DROP FUNCTION public.test_organization_transfer_definer();
ROLLBACK;
