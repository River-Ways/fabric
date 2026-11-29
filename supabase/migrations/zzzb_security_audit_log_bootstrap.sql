-- Bootstrap `security_audit_log` on a database that does not have it, together
-- with the lockdown that must accompany it.
--
-- WHY THIS FILE EXISTS
--
-- Production `kgsgqvatyleetyquffya` has `log_security_event` (and
-- `record_auth_failure`) but NOT the table they write to. Confirmed by direct
-- read-only metadata inspection and by an independent REST probe:
--
--   GET /rest/v1/security_audit_log -> 404   (absent from the schema cache)
--   GET /rest/v1/staff               -> 401   (present, RLS-denied)
--
-- The table has three creators in the chain (`999_security_fixes.sql`,
-- `zzz_auth_protocol_repair.sql`, `20260901000000_security_canonical_tables.sql`)
-- and NONE of them is in the reviewed convergence set, so applying that set to
-- a database shaped like production cannot create it.
--
-- Two consequences, both verified rather than reasoned about:
--
-- 1. THE APPLY WOULD FAIL. `zzzc_my_security_events.sql` (in the reviewed set)
--    declares a SQL-language function whose body reads the table. Postgres
--    validates a SQL function body at CREATE time, so the file aborts with
--    `relation "public.security_audit_log" does not exist`. Reproduced on
--    postgres:17 (production reports 17.6; the earlier rehearsal used 15).
--    `zzzc_my_security_events.sql` documents the ordering assumption in its own
--    header — "this file is named zzzc_ so it sorts AFTER zzz_auth_protocol_repair
--    (which creates security_audit_log)" — and that assumption does not hold
--    for this apply set.
--
-- 2. THE SECURITY TRAIL IS SILENTLY DROPPED TODAY. `log_security_event` inserts
--    with no exception guard, and `Login.tsx` / `Signup.tsx` call it
--    fire-and-forget. With the table absent every call raises and every failure
--    is swallowed by the caller, so no security event is recorded and nothing
--    surfaces the loss.
--
-- WHY THE TABLE AND THE LOCKDOWN ARE IN THE SAME FILE
--
-- The table holds PRE-AUTH events: failed logins for addresses that may belong
-- to nobody. `zzzb_security_tables_lockdown.sql` revokes ALL from anon and
-- authenticated and relies on an empty policy set to deny clients. Creating the
-- table without that revoke would be a REGRESSION, not a repair: migration 998
-- blanket-grants SELECT/INSERT/UPDATE/DELETE on all tables to authenticated, so
-- a freshly created table would be readable by any authenticated user —
-- including the failed-login addresses. The two must land together, and this
-- file is idempotent so it is safe whether or not the lockdown has already run.
--
-- ACCESS PATH: SECURITY DEFINER only. `my_security_events` pins its predicate to
-- auth.uid(), which is the correct scoping for "my own security activity". No
-- client SELECT policy is added here, and none should be — a policy cannot scope
-- a pre-auth event to an owner who is not yet known.

CREATE TABLE IF NOT EXISTS public.security_audit_log (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  event_type TEXT NOT NULL,
  user_id UUID,
  email TEXT,
  ip_address TEXT,
  user_agent TEXT,
  business_id UUID,
  metadata JSONB DEFAULT '{}',
  success BOOLEAN DEFAULT TRUE,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

-- The shape must match what the writers and the reader expect. Additive, so a
-- database that already has the table under a different shape is widened rather
-- than rejected. Mirrors zzz_auth_protocol_repair / 999.
ALTER TABLE public.security_audit_log ADD COLUMN IF NOT EXISTS event_type TEXT;
ALTER TABLE public.security_audit_log ADD COLUMN IF NOT EXISTS user_id UUID;
ALTER TABLE public.security_audit_log ADD COLUMN IF NOT EXISTS email TEXT;
ALTER TABLE public.security_audit_log ADD COLUMN IF NOT EXISTS ip_address TEXT;
ALTER TABLE public.security_audit_log ADD COLUMN IF NOT EXISTS user_agent TEXT;
ALTER TABLE public.security_audit_log ADD COLUMN IF NOT EXISTS business_id UUID;
ALTER TABLE public.security_audit_log ADD COLUMN IF NOT EXISTS metadata JSONB DEFAULT '{}';
ALTER TABLE public.security_audit_log ADD COLUMN IF NOT EXISTS success BOOLEAN DEFAULT TRUE;
ALTER TABLE public.security_audit_log ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ DEFAULT NOW();

CREATE INDEX IF NOT EXISTS idx_security_audit_created ON public.security_audit_log(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_security_audit_user ON public.security_audit_log(user_id);
CREATE INDEX IF NOT EXISTS idx_security_audit_type ON public.security_audit_log(event_type);

-- The lockdown, applied in the same transaction as the creation.
ALTER TABLE public.security_audit_log ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.security_audit_log FROM anon, authenticated;

-- No policy is created. With RLS enabled and no policy, every client role is
-- denied; the SECURITY DEFINER functions run as the owner and bypass RLS.

notify pgrst, 'reload schema';
