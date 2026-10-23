-- Creates and secures `security_audit_log`, the storage behind the security
-- event trail.
--
-- WHY THIS FILE EXISTS
--
-- Production carries `log_security_event` but not the table it writes to. The
-- table was only ever created by 20260901000000_security_canonical_tables.sql,
-- 999_security_fixes.sql and zzz_auth_protocol_repair.sql — none of which is in
-- the production migration record. `log_security_event` is plpgsql, and Postgres
-- resolves relation names inside a plpgsql body at first CALL, not at CREATE, so
-- the function was accepted and then fails at runtime with
-- `relation "public.security_audit_log" does not exist`. Security event logging
-- is therefore broken in production, silently, at every call site
-- (`log_security_event`, `riverways_security_center`).
--
-- The convergence set had the same hole from the other side: it creates
-- `my_security_events` (zzzc_my_security_events.sql), which is a SQL-language
-- function, so its body IS validated at CREATE — it aborts with the same missing
-- relation. Rehearsing against a fully-migrated database hid this, because the
-- full chain creates the table long before the convergence set runs.
--
-- ORDERING. This file sorts after zzz_auth_protocol_repair.sql and zzzaaa_* and
-- BEFORE zzzb_security_tables_lockdown.sql, which ALTERs and REVOKEs the table
-- and would itself abort if it were absent. Do not rename it to a `zzzz…` prefix:
-- those sort after zzzc_my_security_events.sql, which is too late.
--
-- IDEMPOTENT and narrowly scoped: `security_audit_log` only. `auth_rate_limits`
-- is present in production and is left alone.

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

-- Column shape matches 20260901000000_security_canonical_tables.sql and
-- zzz_auth_protocol_repair.sql exactly. Keep in sync: all three use
-- CREATE TABLE IF NOT EXISTS, so whichever runs first wins and the others are
-- no-ops. A shape divergence here would be invisible on a fresh replay.

CREATE INDEX IF NOT EXISTS idx_security_audit_created ON public.security_audit_log(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_security_audit_user ON public.security_audit_log(user_id);
CREATE INDEX IF NOT EXISTS idx_security_audit_type ON public.security_audit_log(event_type);

-- No client access path. The table holds pre-auth events — failed logins for
-- addresses that may belong to nobody — which no client RLS policy can scope
-- safely, so the only legitimate read is a SECURITY DEFINER function that pins
-- its predicate to auth.uid(). zzzb_security_tables_lockdown.sql repeats the
-- REVOKE; doing it here too keeps this file correct on its own.
ALTER TABLE public.security_audit_log ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.security_audit_log FROM anon, authenticated;

NOTIFY pgrst, 'reload schema';
