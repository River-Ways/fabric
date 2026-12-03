-- Personal appearance belongs to the authenticated user, never to a workspace.
-- Extending the existing user_locale record preserves the one-source-per-concept
-- personal settings model and its auth.uid()-scoped RLS policy.

ALTER TABLE public.user_locale
  ADD COLUMN IF NOT EXISTS appearance_theme_mode TEXT NOT NULL DEFAULT 'system'
    CHECK (appearance_theme_mode IN ('light', 'dark', 'system')),
  ADD COLUMN IF NOT EXISTS appearance_accent_color TEXT NOT NULL DEFAULT '#C9FA00'
    CHECK (appearance_accent_color ~ '^#[0-9A-Fa-f]{6}$'),
  ADD COLUMN IF NOT EXISTS appearance_border_radius TEXT NOT NULL DEFAULT 'lg'
    CHECK (appearance_border_radius IN ('none', 'sm', 'md', 'lg', 'xl', '2xl')),
  ADD COLUMN IF NOT EXISTS reduced_motion BOOLEAN NOT NULL DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS appearance_density TEXT NOT NULL DEFAULT 'comfortable'
    CHECK (appearance_density IN ('comfortable', 'compact'));

COMMENT ON COLUMN public.user_locale.appearance_theme_mode IS
  'Personal light/dark/system preference; independent of business_branding.';
COMMENT ON COLUMN public.user_locale.appearance_accent_color IS
  'Personal UI accent colour; independent of workspace brand colours.';
COMMENT ON COLUMN public.user_locale.appearance_border_radius IS
  'Personal component corner preference.';
COMMENT ON COLUMN public.user_locale.reduced_motion IS
  'User preference to suppress non-essential interface motion.';

-- Keep appearance fields behind the existing user-owned locale row.
ALTER TABLE public.user_locale ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Locale own" ON public.user_locale;
CREATE POLICY "Locale own"
  ON public.user_locale FOR ALL
  USING (user_id = auth.uid())
  WITH CHECK (user_id = auth.uid());

COMMENT ON COLUMN public.user_locale.appearance_density IS
  'Personal interface density preference; independent of workspace branding.';
