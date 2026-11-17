-- Repair notification preference columns omitted by historical CREATE TABLE IF NOT EXISTS.
-- Migration 013 creates the table first; later 036/040 declarations then become no-ops.
-- Keep this additive and replay-safe so every historical preference contract exists.
ALTER TABLE public.notification_preferences
  ADD COLUMN IF NOT EXISTS in_app_onboarding boolean DEFAULT true,
  ADD COLUMN IF NOT EXISTS in_app_tasks boolean DEFAULT true,
  ADD COLUMN IF NOT EXISTS in_app_payments boolean DEFAULT true,
  ADD COLUMN IF NOT EXISTS in_app_reminders boolean DEFAULT true,
  ADD COLUMN IF NOT EXISTS in_app_marketing boolean DEFAULT false,
  ADD COLUMN IF NOT EXISTS in_app_social boolean DEFAULT true,
  ADD COLUMN IF NOT EXISTS in_app_system boolean DEFAULT true,
  ADD COLUMN IF NOT EXISTS email_onboarding boolean DEFAULT true,
  ADD COLUMN IF NOT EXISTS email_tasks boolean DEFAULT true,
  ADD COLUMN IF NOT EXISTS email_payments boolean DEFAULT true,
  ADD COLUMN IF NOT EXISTS email_reminders boolean DEFAULT true,
  ADD COLUMN IF NOT EXISTS email_marketing boolean DEFAULT false,
  ADD COLUMN IF NOT EXISTS email_weekly_digest boolean DEFAULT true,
  ADD COLUMN IF NOT EXISTS email_monthly_report boolean DEFAULT true,
  ADD COLUMN IF NOT EXISTS email_feature_updates boolean DEFAULT false,
  ADD COLUMN IF NOT EXISTS email_tips_tricks boolean DEFAULT true,
  ADD COLUMN IF NOT EXISTS email_promotions boolean DEFAULT false,
  ADD COLUMN IF NOT EXISTS whatsapp_enabled boolean DEFAULT false,
  ADD COLUMN IF NOT EXISTS invoice_notifications boolean DEFAULT true,
  ADD COLUMN IF NOT EXISTS payment_notifications boolean DEFAULT true,
  ADD COLUMN IF NOT EXISTS leave_notifications boolean DEFAULT true,
  ADD COLUMN IF NOT EXISTS task_notifications boolean DEFAULT true,
  ADD COLUMN IF NOT EXISTS mention_notifications boolean DEFAULT true,
  ADD COLUMN IF NOT EXISTS reminder_notifications boolean DEFAULT true,
  ADD COLUMN IF NOT EXISTS marketing_notifications boolean DEFAULT false;
