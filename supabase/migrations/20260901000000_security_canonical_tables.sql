-- Canonical early definition of the two security-infrastructure tables.
--
-- `auth_rate_limits` and `security_audit_log` were only ever created by
-- 999_security_fixes.sql and zzz_auth_protocol_repair.sql. Both of those sort
-- AFTER every `2026…`-timestamped migration, because '9' > '2' in a lexical
-- filename sort. Six earlier migrations assert these contracts and aborted on a
-- fresh replay:
--   20260914165608, 20260914165822, 20260914165845 (contract markers)
--   20260916190000, 20260924225836             (REVOKE on a missing relation)
-- so their policy hardening never applied.
--
-- Defined here so the contract exists before anything reads it. Both later files
-- use CREATE TABLE IF NOT EXISTS, so they remain no-ops and zzz_auth_protocol_repair
-- keeps its deliberate "apply last, definitions win" position for the FUNCTIONS.
--
-- Column shapes below match zzz_auth_protocol_repair.sql exactly; keep in sync.

CREATE TABLE IF NOT EXISTS public.auth_rate_limits (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  identifier TEXT NOT NULL,
  action TEXT NOT NULL,
  attempts INTEGER DEFAULT 1,
  last_attempted_at TIMESTAMPTZ DEFAULT NOW(),
  locked_until TIMESTAMPTZ,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  UNIQUE(identifier, action)
);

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

CREATE INDEX IF NOT EXISTS idx_auth_rate_limits_lookup ON public.auth_rate_limits(identifier, action);
CREATE INDEX IF NOT EXISTS idx_auth_rate_limits_expired ON public.auth_rate_limits(locked_until) WHERE locked_until IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_security_audit_created ON public.security_audit_log(created_at DESC);

-- Both tables are written only through SECURITY DEFINER functions; clients get no
-- direct access. RLS is enabled here and the explicit deny policies are added by
-- 20260924225836_close_rls_policyless_tables.sql once the relation exists.
ALTER TABLE public.auth_rate_limits ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.security_audit_log ENABLE ROW LEVEL SECURITY;
