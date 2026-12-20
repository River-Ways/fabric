-- REFERENCE-ONLY TEMPLATE SEED.
-- Canonical CLI-generated migration: supabase/migrations/20261204210522_add_email_events_user_id.sql.
-- Do not execute this reference separately; the migration already includes these templates.
-- Existing templates are preserved; this only inserts missing keys or
-- re-activates existing keys without overwriting their copy.

begin;

insert into public.transactional_email_templates (key, subject, body_html, body_text, active)
values
(
  'welcome',
  'Your {{business_name}} workspace is ready',
  '<!doctype html><html lang="en"><body><main><h1>Welcome to Avenize, {{name}}</h1><p>Your workspace for <strong>{{business_name}}</strong> is ready.</p><p>Bring your customers, people, money and work together in one place. Start with the next useful step for your business.</p><p><a href="{{app_url}}">Open your Avenize workspace</a></p><p>— The Avenize team</p></main></body></html>',
  'Welcome to Avenize, {{name}}.\n\nYour workspace for {{business_name}} is ready. Bring your customers, people, money and work together in one place.\n\nOpen your workspace: {{app_url}}\n\n— The Avenize team',
  true
),
(
  'invite',
  '{{inviter_name}} invited you to {{business_name}} on Avenize',
  '<!doctype html><html lang="en"><body><main><h1>You have been invited</h1><p>{{inviter_name}} invited you to join <strong>{{business_name}}</strong> on Avenize.</p><p>Use the secure invitation link below to review and accept the invitation.</p><p><a href="{{invite_url}}">Review invitation</a></p><p>If you were not expecting this invitation, you can ignore this email.</p><p>— The Avenize team</p></main></body></html>',
  '{{inviter_name}} invited you to join {{business_name}} on Avenize.\n\nReview your invitation: {{invite_url}}\n\nIf you were not expecting this invitation, you can ignore this email.\n\n— The Avenize team',
  true
)
on conflict (key) do update
set active = true;

commit;

select key, active, subject, length(body_html) as html_chars, length(body_text) as text_chars
from public.transactional_email_templates
where key in ('welcome', 'invite')
order by key;
