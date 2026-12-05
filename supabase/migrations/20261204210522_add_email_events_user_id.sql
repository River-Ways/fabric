-- Reconcile the live email ledger with the canonical queue_email contract.
-- The function already inserts email_events.user_id, but the live table was
-- missing that column; without it every queued welcome/invitation event fails.
ALTER TABLE public.email_events
  ADD COLUMN IF NOT EXISTS user_id uuid;

CREATE INDEX IF NOT EXISTS email_events_user_rate_limit_idx
  ON public.email_events (business_id, user_id, template, created_at DESC)
  WHERE user_id IS NOT NULL;

-- Seed only the two onboarding templates. Preserve any existing customized copy.
INSERT INTO public.transactional_email_templates (key, subject, body_html, body_text, active)
VALUES
(
  'welcome',
  'Your {{business_name}} workspace is ready',
  '<!doctype html><html lang="en"><body><main><h1>Welcome to Avenize, {{name}}</h1><p>Your workspace for <strong>{{business_name}}</strong> is ready.</p><p>Bring your customers, people, money and work together in one place. Start with the next useful step for your business.</p><p><a href="{{app_url}}">Open your Avenize workspace</a></p><p>— The Avenize team</p></main></body></html>',
  E'Welcome to Avenize, {{name}}.\n\nYour workspace for {{business_name}} is ready. Bring your customers, people, money and work together in one place.\n\nOpen your workspace: {{app_url}}\n\n— The Avenize team',
  true
),
(
  'invite',
  '{{inviter_name}} invited you to {{business_name}} on Avenize',
  '<!doctype html><html lang="en"><body><main><h1>You have been invited</h1><p>{{inviter_name}} invited you to join <strong>{{business_name}}</strong> on Avenize.</p><p>Use the secure invitation link below to review and accept the invitation.</p><p><a href="{{invite_url}}">Review invitation</a></p><p>If you were not expecting this invitation, you can ignore this email.</p><p>— The Avenize team</p></main></body></html>',
  E'{{inviter_name}} invited you to join {{business_name}} on Avenize.\n\nReview your invitation: {{invite_url}}\n\nIf you were not expecting this invitation, you can ignore this email.\n\n— The Avenize team',
  true
)
ON CONFLICT (key) DO UPDATE
SET active = true;

COMMENT ON COLUMN public.email_events.user_id IS
  'Authenticated actor that queued the transactional email; nullable for system-generated messages.';

-- The RPC is an internal service boundary. PostgreSQL grants EXECUTE to
-- PUBLIC by default unless explicitly revoked; revoke inherited access too.
REVOKE ALL ON FUNCTION public.queue_email(uuid, text, text, jsonb, uuid)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.queue_email(uuid, text, text, jsonb, uuid)
  TO service_role;
