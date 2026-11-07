-- Source/ledger sync for the production-applied security audit storage closure.
-- The schema_migrations version 20261107081320 is already present in the
-- production database. Keep this versioned source file byte-equivalent to the
-- applied migration so future Supabase CLI checks do not try to reapply it.
-- Production-only dependency closure for the security audit RPCs.
--
-- The canonical full migration chain creates this table in
-- zzz_auth_protocol_repair.sql, but the bounded production convergence set must
-- NOT replay that migration: it also replaces authentication and onboarding
-- functions. The live project lacks this table, while log_security_event exists
-- and the convergence set installs my_security_events (LANGUAGE SQL, compiled
-- against the table at CREATE time).
--
-- Keep this additive and idempotent. Never rewrite existing audit rows.
-- This definition intentionally matches the canonical full-chain table shape.
CREATE TABLE IF NOT EXISTS public.security_audit_log (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  event_type TEXT NOT NULL,
  user_id UUID,
  email TEXT,
  ip_address TEXT,
  user_agent TEXT,
  business_id UUID,
  metadata JSONB DEFAULT '{}'::jsonb,
  success BOOLEAN DEFAULT TRUE,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_security_audit_created
  ON public.security_audit_log (created_at DESC);

-- The table also contains pre-auth events. Do not grant client SELECT/INSERT:
-- access is through the scoped, audited SECURITY DEFINER RPCs only.
ALTER TABLE public.security_audit_log ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.security_audit_log FROM PUBLIC, anon, authenticated;

-- Deliberately no RLS SELECT policy and no data backfill. Caller-owned event
-- reads are via my_security_events(), which constrains user_id to auth.uid().
