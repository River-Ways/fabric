-- Reconcile the shadowed sso_providers shape.
--
-- Migration 014 created a GLOBAL provider catalog with `name`/`provider_type`
-- NOT NULL and seeded six demo rows. Migration 053 declares the canonical
-- PER-BUSINESS shape (`provider`/`label`/`enabled` + business_id) with
-- `CREATE TABLE IF NOT EXISTS` — a silent no-op, because the table already
-- existed. So the canonical columns landed only via the shadowed-column repair,
-- while 014's NOT NULL `name`/`provider_type` still block every per-business
-- row that get_enabled_sso_providers reads:
--
--   INSERT INTO sso_providers (business_id, provider, label, enabled, ...)
--     -> ERROR: null value in column "name" violates not-null constraint
--
-- Net effect: a tenant could never enable an SSO provider, so the public
-- lookup always returned '[]'. Drop the 014 catalog-only NOT NULLs (keeping the
-- columns for any legacy reference), backfill them from the canonical columns,
-- and add the UNIQUE(business_id, provider) key 053 declared. Idempotent.
DO $sso_reconcile$
BEGIN
  IF to_regclass('public.sso_providers') IS NULL THEN
    RETURN;
  END IF;

  -- Backfill the catalog-shaped columns from the canonical ones so existing
  -- rows (including any legacy 014 seed) stay coherent before the NOT NULLs go.
  IF EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'sso_providers' AND column_name = 'provider'
  ) THEN
    UPDATE public.sso_providers
    SET name = COALESCE(NULLIF(name, ''), label, provider)
    WHERE name IS NULL OR name = '';

    UPDATE public.sso_providers
    SET provider_type = CASE
      WHEN provider IN ('saml') THEN 'saml'
      ELSE 'oidc'
    END
    WHERE provider_type IS NULL AND provider IS NOT NULL;
  END IF;

  -- The per-business canonical shape does not carry name/provider_type.
  ALTER TABLE public.sso_providers ALTER COLUMN name DROP NOT NULL;
  ALTER TABLE public.sso_providers ALTER COLUMN provider_type DROP NOT NULL;

  -- 053 declared UNIQUE(business_id, provider); the 014 table never received it.
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid = 'public.sso_providers'::regclass AND conname = 'sso_providers_business_provider_key'
  ) THEN
    BEGIN
      ALTER TABLE public.sso_providers
        ADD CONSTRAINT sso_providers_business_provider_key UNIQUE (business_id, provider);
    EXCEPTION WHEN duplicate_table OR duplicate_object THEN
      NULL;
    END;
  END IF;
END
$sso_reconcile$;

-- Regression: a per-business row must be insertable with the canonical shape
-- only, and the public lookup must return it for its slug.
DO $sso_verify$
DECLARE
  v_org uuid := gen_random_uuid();
  v_business uuid := gen_random_uuid();
  v_slug text := 'sso-reconcile-' || replace(gen_random_uuid()::text, '-', '');
  v_result jsonb;
BEGIN
  IF to_regclass('public.sso_providers') IS NULL THEN
    RETURN;
  END IF;

  INSERT INTO public.organizations (id, name)
  VALUES (v_org, 'SSO reconcile regression');

  INSERT INTO public.businesses (id, name, organization_id, slug)
  VALUES (v_business, 'SSO reconcile regression', v_org, v_slug);

  INSERT INTO public.sso_providers (business_id, provider, label, enabled)
  VALUES (v_business, 'google', 'Google Workspace', TRUE);

  v_result := public.get_enabled_sso_providers(v_slug);
  IF v_result IS DISTINCT FROM jsonb_build_array(
    jsonb_build_object('provider', 'google', 'label', 'Google Workspace')
  ) THEN
    RAISE EXCEPTION 'canonical per-business provider must be discoverable, got %', v_result;
  END IF;

  DELETE FROM public.sso_providers WHERE business_id = v_business;
  DELETE FROM public.businesses WHERE id = v_business;
  DELETE FROM public.organizations WHERE id = v_org;
END
$sso_verify$;
