-- Regression for late table creators shadowing earlier CREATE TABLE IF NOT EXISTS repairs.
DO $$
DECLARE
  missing text[];
BEGIN
  SELECT array_agg(expected.column_name ORDER BY expected.column_name)
    INTO missing
  FROM (VALUES
    ('notification_preferences','in_app_onboarding'),
    ('notification_preferences','in_app_tasks'),
    ('notification_preferences','in_app_payments'),
    ('notification_preferences','in_app_reminders'),
    ('notification_preferences','in_app_marketing'),
    ('notification_preferences','in_app_social'),
    ('notification_preferences','in_app_system'),
    ('notification_preferences','email_onboarding'),
    ('notification_preferences','email_tasks'),
    ('notification_preferences','email_payments'),
    ('notification_preferences','email_reminders'),
    ('notification_preferences','email_marketing'),
    ('notification_preferences','email_weekly_digest'),
    ('notification_preferences','email_monthly_report'),
    ('notification_preferences','email_feature_updates'),
    ('notification_preferences','email_tips_tricks'),
    ('notification_preferences','email_promotions'),
    ('notification_preferences','sms_onboarding'),
    ('notification_preferences','sms_tasks'),
    ('notification_preferences','sms_payments'),
    ('notification_preferences','sms_reminders'),
    ('notification_preferences','sms_marketing'),
    ('notification_preferences','sms_security'),
    ('notification_preferences','whatsapp_enabled'),
    ('notification_preferences','invoice_notifications'),
    ('notification_preferences','leave_notifications'),
    ('notification_preferences','marketing_notifications'),
    ('notification_preferences','mention_notifications'),
    ('notification_preferences','payment_notifications'),
    ('notification_preferences','reminder_notifications'),
    ('notification_preferences','task_notifications'),
    ('notification_preferences','mentions'),
    ('notification_preferences','timezone'),
    ('inventory_categories','color'),
    ('inventory_categories','description'),
    ('inventory_categories','icon')
  ) AS expected(table_name, column_name)
  WHERE NOT EXISTS (
    SELECT 1
    FROM information_schema.columns actual
    WHERE actual.table_schema = 'public'
      AND actual.table_name = expected.table_name
      AND actual.column_name = expected.column_name
  );

  IF missing IS NOT NULL THEN
    RAISE EXCEPTION 'shadowed-column repair incomplete; missing columns: %', missing;
  END IF;
END;
$$;
