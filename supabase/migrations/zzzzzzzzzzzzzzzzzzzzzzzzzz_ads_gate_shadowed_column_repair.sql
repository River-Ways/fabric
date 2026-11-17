-- Ads Gate: final-order repair for shadowed CREATE TABLE IF NOT EXISTS columns.
--
-- The generated 20261008200500 repair can execute before its table creator
-- (998_create_all_missing_tables.sql) and return early. This final migration
-- deliberately sorts after the existing z-prefixed closure migrations so
-- these columns exist after a clean replay as well as on an already-built DB.
-- ADD COLUMN IF NOT EXISTS makes the repair safe to re-apply.

-- notification_preferences: canonical preference fields from the 036/040
-- declarations. Preserve the defaults used by those declarations.
ALTER TABLE public.notification_preferences
  ADD COLUMN IF NOT EXISTS in_app_onboarding BOOLEAN DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS in_app_tasks BOOLEAN DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS in_app_payments BOOLEAN DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS in_app_reminders BOOLEAN DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS in_app_marketing BOOLEAN DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS in_app_social BOOLEAN DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS in_app_system BOOLEAN DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS email_onboarding BOOLEAN DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS email_tasks BOOLEAN DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS email_payments BOOLEAN DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS email_reminders BOOLEAN DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS email_marketing BOOLEAN DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS email_weekly_digest BOOLEAN DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS email_monthly_report BOOLEAN DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS email_feature_updates BOOLEAN DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS email_tips_tricks BOOLEAN DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS email_promotions BOOLEAN DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS sms_onboarding BOOLEAN DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS sms_tasks BOOLEAN DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS sms_payments BOOLEAN DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS sms_reminders BOOLEAN DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS sms_marketing BOOLEAN DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS sms_security BOOLEAN DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS whatsapp_enabled BOOLEAN DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS invoice_notifications BOOLEAN DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS leave_notifications BOOLEAN DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS marketing_notifications BOOLEAN DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS mention_notifications BOOLEAN DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS payment_notifications BOOLEAN DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS reminder_notifications BOOLEAN DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS task_notifications BOOLEAN DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS mentions BOOLEAN DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS timezone TEXT DEFAULT 'UTC';

-- inventory_categories is created in the late 998 migration. The earlier
-- generated repair runs before that creator and therefore cannot repair it
-- on a clean apply. Put the same additive repair after the creator.
ALTER TABLE public.inventory_categories
  ADD COLUMN IF NOT EXISTS color TEXT,
  ADD COLUMN IF NOT EXISTS description TEXT,
  ADD COLUMN IF NOT EXISTS icon TEXT;

NOTIFY pgrst, 'reload';
