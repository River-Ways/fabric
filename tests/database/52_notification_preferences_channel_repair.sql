-- Regression: notification_preferences must contain the complete 036/040 contract.
-- Check both the original in-app/email/SMS vocabulary and later channel/category fields.
DO $$
DECLARE
  v_missing text[];
BEGIN
  SELECT array_agg(required.column_name ORDER BY required.column_name)
    INTO v_missing
  FROM unnest(ARRAY[
    'in_app_onboarding','in_app_tasks','in_app_payments','in_app_reminders',
    'in_app_marketing','in_app_social','in_app_system',
    'email_onboarding','email_tasks','email_payments','email_reminders',
    'email_marketing','email_weekly_digest','email_monthly_report',
    'email_feature_updates','email_tips_tricks','email_promotions',
    'sms_onboarding','sms_tasks','sms_payments','sms_reminders',
    'sms_marketing','sms_security',
    'whatsapp_enabled','invoice_notifications','leave_notifications',
    'marketing_notifications','mention_notifications','payment_notifications',
    'reminder_notifications','task_notifications','mentions','timezone'
  ]) AS required(column_name)
  WHERE NOT EXISTS (
    SELECT 1 FROM information_schema.columns c
    WHERE c.table_schema = 'public'
      AND c.table_name = 'notification_preferences'
      AND c.column_name = required.column_name
  );

  IF v_missing IS NOT NULL THEN
    RAISE EXCEPTION 'notification_preferences is missing required columns: %', array_to_string(v_missing, ', ');
  END IF;
END
$$;
