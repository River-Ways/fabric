-- Persist personal appearance preferences on the signed-in user's own locale row.
-- The existing user_locale RLS policy remains authoritative; no workspace-wide
-- branding or tenant access is granted by this migration.

ALTER TABLE public.user_locale
  ADD COLUMN IF NOT EXISTS appearance_theme_mode text,
  ADD COLUMN IF NOT EXISTS appearance_accent_color text,
  ADD COLUMN IF NOT EXISTS appearance_border_radius text,
  ADD COLUMN IF NOT EXISTS appearance_density text,
  ADD COLUMN IF NOT EXISTS reduced_motion boolean;

ALTER TABLE public.user_locale
  ALTER COLUMN appearance_theme_mode SET DEFAULT 'workspace',
  ALTER COLUMN appearance_accent_color DROP NOT NULL,
  ALTER COLUMN appearance_accent_color SET DEFAULT NULL,
  ALTER COLUMN appearance_border_radius SET DEFAULT 'workspace',
  ALTER COLUMN appearance_density SET DEFAULT 'comfortable',
  ALTER COLUMN reduced_motion SET DEFAULT false;

UPDATE public.user_locale
SET appearance_theme_mode = COALESCE(appearance_theme_mode, 'workspace'),
    appearance_border_radius = COALESCE(appearance_border_radius, 'workspace'),
    appearance_density = COALESCE(appearance_density, 'comfortable'),
    reduced_motion = COALESCE(reduced_motion, false);

ALTER TABLE public.user_locale
  ALTER COLUMN appearance_theme_mode SET NOT NULL,
  ALTER COLUMN appearance_border_radius SET NOT NULL,
  ALTER COLUMN appearance_density SET NOT NULL,
  ALTER COLUMN reduced_motion SET NOT NULL;

ALTER TABLE public.user_locale
  DROP CONSTRAINT IF EXISTS user_locale_appearance_theme_mode_check,
  DROP CONSTRAINT IF EXISTS user_locale_appearance_accent_color_check,
  DROP CONSTRAINT IF EXISTS user_locale_appearance_border_radius_check,
  DROP CONSTRAINT IF EXISTS user_locale_appearance_density_check;

ALTER TABLE public.user_locale
  ADD CONSTRAINT user_locale_appearance_theme_mode_check
    CHECK (appearance_theme_mode IN ('workspace', 'light', 'dark', 'system')),
  ADD CONSTRAINT user_locale_appearance_accent_color_check
    CHECK (appearance_accent_color IS NULL OR appearance_accent_color ~ '^#[0-9A-Fa-f]{6}$'),
  ADD CONSTRAINT user_locale_appearance_border_radius_check
    CHECK (appearance_border_radius IN ('workspace', 'sm', 'md', 'lg', 'xl')),
  ADD CONSTRAINT user_locale_appearance_density_check
    CHECK (appearance_density IN ('comfortable', 'compact'));

COMMENT ON COLUMN public.user_locale.appearance_theme_mode IS
  'Per-user interface theme: workspace default, light, dark or system.';
COMMENT ON COLUMN public.user_locale.appearance_accent_color IS
  'Optional per-user six-digit hex accent; NULL inherits the active workspace accent.';
COMMENT ON COLUMN public.user_locale.appearance_border_radius IS
  'Per-user corner radius preference; workspace inherits the workspace design setting.';
COMMENT ON COLUMN public.user_locale.appearance_density IS
  'Per-user interface density preference.';
COMMENT ON COLUMN public.user_locale.reduced_motion IS
  'Per-user reduced-motion preference, independent of workspace branding.';
