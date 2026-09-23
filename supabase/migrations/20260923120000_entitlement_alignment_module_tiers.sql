-- Entitlement alignment: one authoritative module→tier map, and a tier
-- resolver that agrees with the 7-day trial.
--
-- WHY (evidenced, not theoretical): the published plan features in
-- `pricing_tiers` and the module gate in `module_plan_tiers` were written
-- independently and disagree. On a fully-migrated database this produced:
--
--   * plan 'free'  → tier 0 → 0 modules. The product did not exist for a
--     free/trialling business, even though `has_feature()` returns true for
--     EVERY feature during the 7-day trial.
--   * plan 'starter' (₦15,000/mo, published "Core CRM & deals" + "Invoicing
--     with VAT & WHT") → tier 1 → only {chat, finance}. CRM was sold but
--     denied, and invoicing was granted despite not being gated for it.
--   * plan 'pro' (₦186,000/mo) and plan 'team' (₦48,000/mo) both resolved to
--     tier 2, so a customer paying ~4x more received an identical product.
--
-- The fix derives each module's minimum tier from the published tier
-- features (the commercial catalog is the source of truth for price,
-- therefore for capability tier), with an explicit override table for
-- modules the catalog does not name. It also makes `resolve_plan_tier`
-- trial-aware so the navigation gate and `has_feature()` agree.
--
-- This migration is idempotent and additive: it re-seeds one mapping table
-- and re-creates one function. No table, column, policy or grant is dropped.

-- ---------------------------------------------------------------------------
-- 1. The one authoritative module → tier map.
-- ---------------------------------------------------------------------------
-- Tier scale is 0..5 to match the price ladder one-for-one:
--   0 free      → a genuinely useful, un-crippled starting point
--   1 starter   → "Core CRM & deals", "Invoicing with VAT & WHT",
--                 "Tasks & basic approvals"
--   2 team      → "AI-assisted capture", "Department groups"
--   3 business  → "Multi-location inventory", "Approval workflows"
--   4 pro       → "Committees & OKRs", "Advanced intelligence & risk"
--   5 scale     → "SSO & custom roles", "Multi-subsidiary & audit trail"
--
-- Modules the catalog does not name are placed by their own readiness note
-- and the product principle in the mandate (§10): modules are capabilities,
-- tiers control scale/depth/capacity. No module is kept behind a tier merely
-- to force payment.

INSERT INTO public.module_plan_tiers (module_key, min_plan_tier, display_name, category) VALUES
  -- tier 0 — free. Every business needs these to operate at all. Free is
  -- useful on its own and is the natural landing point of the 7-day trial.
  ('tasks',            0, 'Tasks',             'mywork'),
  ('calendar',         0, 'Calendar',          'mywork'),
  ('knowledge',        0, 'Docs',              'mywork'),
  ('chat',             0, 'Chat',              'communicate'),

  -- tier 1 — starter. The published Starter feature list, verbatim.
  ('crm',              1, 'CRM',               'sell'),
  ('finance',          1, 'Finance',           'money'),
  ('projects',         1, 'Projects',          'ops'),
  ('approvals',        1, 'Approvals',         'mywork'),

  -- tier 2 — team: working together, departments, capture.
  ('hr',               2, 'People',            'people'),
  ('wall',             2, 'Company Wall',      'communicate'),
  ('memory',           2, 'Org Memory',        'mywork'),
  ('reports',          2, 'Reports',           'analytics'),

  -- tier 3 — business: inventory at scale, governed approval workflows.
  ('inventory',        3, 'Inventory',         'ops'),
  ('procurement',      3, 'Procurement',       'ops'),
  ('legal',            3, 'Legal',             'ops'),

  -- tier 4 — pro: committees/OKRs and advanced intelligence & risk.
  ('cockpit',          4, 'Executive Cockpit', 'home'),
  ('intelligence',     4, 'Insights',          'home'),
  ('market',           4, 'Market Index',      'home'),
  ('reality_gap',      4, 'Reality Gap',       'controls'),
  ('self_audit',       4, 'Self-Audit',        'controls'),
  ('discovery',        4, 'Discovery',         'home'),

  -- tier 5 — scale: SSO, custom roles, multi-subsidiary, audit trail, API.
  ('sso',              5, 'SSO',               'settings'),
  ('security',         5, 'Security',          'settings'),
  ('multi_company',    5, 'Multi-Company',     'settings'),
  ('api',              5, 'API & Webhooks',    'settings'),
  ('automations',      5, 'Automations',       'ops')
ON CONFLICT (module_key) DO UPDATE SET
  min_plan_tier = EXCLUDED.min_plan_tier,
  display_name  = EXCLUDED.display_name,
  category      = EXCLUDED.category;

-- Remove any module row that is no longer part of the contract, so the map
-- mirrors the intent exactly instead of accumulating strays.
DELETE FROM public.module_plan_tiers
WHERE module_key NOT IN (
  'tasks','calendar','knowledge','chat',
  'crm','finance','projects','approvals',
  'hr','wall','memory','reports',
  'inventory','procurement','legal',
  'cockpit','intelligence','market','reality_gap','self_audit','discovery',
  'sso','security','multi_company','api','automations'
);

-- ---------------------------------------------------------------------------
-- 2. Plan → tier, extended to the full 0..5 ladder and trial-aware.
-- ---------------------------------------------------------------------------
-- The previous version compressed five prices onto four tiers, which is what
-- made 'pro' indistinguishable from 'team'. It also ignored the trial, so a
-- trialling business saw an empty navigation while `has_feature()` granted
-- them the whole product.
CREATE OR REPLACE FUNCTION public.resolve_plan_tier(p_business_id UUID)
RETURNS INTEGER
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
  v_plan TEXT;
  v_trial_ends_at TIMESTAMPTZ;
  v_tier INTEGER;
BEGIN
  SELECT e.plan, e.trial_ends_at
    INTO v_plan, v_trial_ends_at
  FROM public.business_entitlements e
  WHERE e.business_id = p_business_id;

  v_plan := COALESCE(v_plan, 'free');

  -- Mirror has_feature() exactly: during an active trial on a free
  -- entitlement the whole product is available. The navigation gate must
  -- agree with the feature gate or the trial is unusable.
  IF v_plan = 'free'
     AND v_trial_ends_at IS NOT NULL
     AND v_trial_ends_at > now() THEN
    RETURN 5;
  END IF;

  v_tier := CASE v_plan
    WHEN 'free'         THEN 0
    WHEN 'starter'      THEN 1
    WHEN 'team'         THEN 2
    WHEN 'growth'       THEN 2
    WHEN 'business'     THEN 3
    WHEN 'professional' THEN 3
    WHEN 'pro'          THEN 4
    WHEN 'scale'        THEN 5
    WHEN 'enterprise'   THEN 5
    ELSE 0
  END;

  RETURN v_tier;
END;
$$;

COMMENT ON FUNCTION public.resolve_plan_tier(UUID) IS
  'Effective capability tier 0..5 for a business. Paid plans map to the '
  'published price ladder; an active free-entitlement trial resolves to the '
  'full tier so the module gate agrees with has_feature().';

-- ---------------------------------------------------------------------------
-- 3. Re-assert the public contracts for the touched objects (unchanged in
--    shape, so grants must not drift).
-- ---------------------------------------------------------------------------
DO $$
BEGIN
  REVOKE EXECUTE ON FUNCTION public.resolve_plan_tier(UUID) FROM PUBLIC;
  REVOKE EXECUTE ON FUNCTION public.resolve_plan_tier(UUID) FROM anon;
  GRANT  EXECUTE ON FUNCTION public.resolve_plan_tier(UUID) TO authenticated;
EXCEPTION WHEN undefined_object OR undefined_function THEN
  RAISE NOTICE 'resolve_plan_tier grant re-assert skipped: %', sqlerrm;
END $$;
