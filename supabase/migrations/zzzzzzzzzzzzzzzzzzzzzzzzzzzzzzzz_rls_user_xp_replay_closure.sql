-- Forward security closure for the legacy migration replay regression.
-- Migration 041 reintroduces a world-open user_xp policy. Migration 074 is
-- intended to remove it, but its replay can stop before reaching user_xp.
-- Keep this additive, last-sorting closure instead of rewriting old migrations.

BEGIN;

ALTER TABLE public.user_xp ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Allow all on user_xp" ON public.user_xp;
DROP POLICY IF EXISTS "XP own" ON public.user_xp;
DROP POLICY IF EXISTS "Users can view their own XP" ON public.user_xp;
DROP POLICY IF EXISTS "Users can update their own XP" ON public.user_xp;
DROP POLICY IF EXISTS "Users can insert their own XP" ON public.user_xp;
DROP POLICY IF EXISTS "Users can view own XP" ON public.user_xp;
DROP POLICY IF EXISTS "Users can update own XP" ON public.user_xp;
DROP POLICY IF EXISTS "Users can insert own XP" ON public.user_xp;
DROP POLICY IF EXISTS "user_xp_own_select" ON public.user_xp;
DROP POLICY IF EXISTS "user_xp_own_insert" ON public.user_xp;
DROP POLICY IF EXISTS "user_xp_own_update" ON public.user_xp;
DROP POLICY IF EXISTS "user_xp_own_delete" ON public.user_xp;

CREATE POLICY "user_xp_own_select"
  ON public.user_xp FOR SELECT
  USING (user_id = auth.uid());

CREATE POLICY "user_xp_own_insert"
  ON public.user_xp FOR INSERT
  WITH CHECK (user_id = auth.uid());

CREATE POLICY "user_xp_own_update"
  ON public.user_xp FOR UPDATE
  USING (user_id = auth.uid())
  WITH CHECK (user_id = auth.uid());

CREATE POLICY "user_xp_own_delete"
  ON public.user_xp FOR DELETE
  USING (user_id = auth.uid());

COMMIT;
