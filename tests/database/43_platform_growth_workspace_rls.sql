-- RLS regression contract for the Avenize corporate Growth OS.
-- Runs after the full migration chain in the PostgreSQL 15 CI migration job.
-- Uses a platform admin and an ordinary authenticated user; no production rows.
BEGIN;

-- The lightweight CI auth shim does not reproduce Supabase's default auth
-- schema grants. Mirror the minimum client grants inside this rolled-back test.
GRANT USAGE ON SCHEMA auth TO authenticated;
GRANT EXECUTE ON FUNCTION auth.uid() TO authenticated;

DO $privileges$
BEGIN
  IF has_table_privilege('anon', 'public.platform_growth_campaigns', 'SELECT')
     OR has_table_privilege('anon', 'public.platform_growth_campaigns', 'INSERT')
     OR has_table_privilege('anon', 'public.platform_growth_assets', 'SELECT')
     OR has_table_privilege('anon', 'public.platform_growth_assets', 'INSERT') THEN
    RAISE EXCEPTION 'FAIL: anon has corporate Growth OS table privileges';
  END IF;
  IF has_function_privilege('anon', 'public.platform_growth_workspace_access()', 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: anon can call the corporate Growth OS access RPC';
  END IF;
  IF NOT has_function_privilege('authenticated', 'public.platform_growth_workspace_access()', 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: authenticated cannot call the corporate Growth OS access RPC';
  END IF;
  IF NOT (SELECT relrowsecurity FROM pg_class WHERE oid = 'public.platform_growth_campaigns'::regclass)
     OR NOT (SELECT relrowsecurity FROM pg_class WHERE oid = 'public.platform_growth_assets'::regclass) THEN
    RAISE EXCEPTION 'FAIL: corporate Growth OS RLS is not enabled on both tables';
  END IF;
END;
$privileges$;

INSERT INTO auth.users (id, email) VALUES
  ('c0110000-0000-4000-8000-000000000001', 'growth-admin@avenize.test'),
  ('c0110000-0000-4000-8000-000000000002', 'ordinary-owner@avenize.test')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.platform_admins (email, label)
VALUES ('growth-admin@avenize.test', 'Growth OS RLS test')
ON CONFLICT (email) DO NOTHING;

SET LOCAL ROLE authenticated;
SELECT set_config(
  'request.jwt.claims',
  '{"sub":"c0110000-0000-4000-8000-000000000002","role":"authenticated"}',
  true
);

DO $non_admin$
BEGIN
  IF public.platform_growth_workspace_access() IS DISTINCT FROM FALSE THEN
    RAISE EXCEPTION 'FAIL: ordinary authenticated user passed the platform Growth OS access check';
  END IF;
  IF (SELECT count(*) FROM public.platform_growth_campaigns) <> 0
     OR (SELECT count(*) FROM public.platform_growth_assets) <> 0 THEN
    RAISE EXCEPTION 'FAIL: ordinary authenticated user can read corporate Growth OS records';
  END IF;

  BEGIN
    INSERT INTO public.platform_growth_campaigns (name, objective, created_by)
    VALUES ('Unauthorized test campaign', 'Must be rejected by platform-admin RLS', auth.uid());
    RAISE EXCEPTION 'FAIL: ordinary authenticated user inserted a corporate campaign';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: ordinary authenticated campaign insert denied';
  END;
END;
$non_admin$;

SELECT set_config(
  'request.jwt.claims',
  '{"sub":"c0110000-0000-4000-8000-000000000001","role":"authenticated"}',
  true
);

DO $platform_admin$
DECLARE
  v_campaign_id uuid;
  v_creator uuid;
  v_updated_by uuid;
BEGIN
  IF public.platform_growth_workspace_access() IS DISTINCT FROM TRUE THEN
    RAISE EXCEPTION 'FAIL: allowlisted platform admin was denied Growth OS access';
  END IF;

  INSERT INTO public.platform_growth_campaigns (name, objective, audience, geography, created_by)
  VALUES (
    'RLS test campaign',
    'Verify platform-admin-only corporate campaign persistence',
    'Synthetic test audience',
    'Global',
    auth.uid()
  )
  RETURNING id INTO v_campaign_id;

  INSERT INTO public.platform_growth_assets (
    campaign_id, channel, asset_type, title, body, destination_url, status, created_by
  )
  VALUES (
    v_campaign_id, 'linkedin', 'social_post', 'RLS test asset',
    'Synthetic draft content; no publication occurs.', 'https://app.avenize.com/growth', 'draft', auth.uid()
  );

  UPDATE public.platform_growth_campaigns
     SET status = 'planned'
   WHERE id = v_campaign_id;

  -- Explicit HTTPS default port is equivalent to the implicit standard port.
  INSERT INTO public.platform_growth_assets (
    campaign_id, channel, asset_type, title, body, destination_url, status, created_by
  )
  VALUES (
    v_campaign_id, 'website', 'landing_page', 'Explicit HTTPS default-port positive control',
    'This standard-port destination is valid.', 'https://app.avenize.com:443/growth', 'draft', auth.uid()
  );

  SELECT created_by, updated_by
    INTO v_creator, v_updated_by
    FROM public.platform_growth_campaigns
   WHERE id = v_campaign_id;

  IF v_creator IS DISTINCT FROM auth.uid() THEN
    RAISE EXCEPTION 'FAIL: campaign creator identity was not preserved';
  END IF;
  IF v_updated_by IS DISTINCT FROM auth.uid() THEN
    RAISE EXCEPTION 'FAIL: update actor was not derived from auth.uid()';
  END IF;
  IF (SELECT count(*) FROM public.platform_growth_assets WHERE campaign_id = v_campaign_id) <> 2 THEN
    RAISE EXCEPTION 'FAIL: platform admin could not persist/read campaign assets';
  END IF;

  BEGIN
    INSERT INTO public.platform_growth_assets (
      campaign_id, channel, asset_type, title, body, destination_url, created_by
    )
    VALUES (
      v_campaign_id, 'website', 'landing_page', 'External destination negative control',
      'This record must be rejected.', 'https://example.org/landing', auth.uid()
    );
    RAISE EXCEPTION 'FAIL: external asset destination was accepted';
  EXCEPTION WHEN check_violation THEN
    RAISE NOTICE 'PASS: external asset destination rejected';
  END;

  BEGIN
    INSERT INTO public.platform_growth_assets (
      campaign_id, channel, asset_type, title, body, destination_url, created_by
    )
    VALUES (
      v_campaign_id, 'website', 'landing_page', 'Nonstandard port negative control',
      'This record must be rejected.', 'https://avenize.com:8443/landing', auth.uid()
    );
    RAISE EXCEPTION 'FAIL: nonstandard destination port was accepted';
  EXCEPTION WHEN check_violation THEN
    RAISE NOTICE 'PASS: nonstandard destination port rejected';
  END;

  BEGIN
    UPDATE public.platform_growth_campaigns
       SET created_by = 'c0110000-0000-4000-8000-000000000002'
     WHERE id = v_campaign_id;
    RAISE EXCEPTION 'FAIL: campaign creator identity was mutable';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: campaign creator identity is immutable';
  END;
END;
$platform_admin$;

ROLLBACK;
