create or replace function public.verify_webhook_dispatch_secret(p_secret text)
returns boolean
language sql
security definer
set search_path = public, extensions, vault, pg_temp
as $$
  select exists (
    select 1 from vault.decrypted_secrets
    where name = 'webhook_dispatch_cron_secret'
      and decrypted_secret = p_secret
  );
$$;

revoke all on function public.verify_webhook_dispatch_secret(text) from public, anon, authenticated;
grant execute on function public.verify_webhook_dispatch_secret(text) to service_role;

create index if not exists idx_webhook_deliveries_pending
  on public.webhook_deliveries (status, next_retry_at, created_at)
  where status = 'pending';

select cron.schedule(
  'avenize-webhook-delivery-dispatch',
  '* * * * *',
  $job$
    select net.http_post(
      url := 'https://kgsgqvatyleetyquffya.supabase.co/functions/v1/dispatch-webhook-deliveries',
      headers := jsonb_build_object(
        'Content-Type', 'application/json',
        'x-internal-secret',
        (select decrypted_secret from vault.decrypted_secrets where name = 'webhook_dispatch_cron_secret' limit 1)
      ),
      body := jsonb_build_object('source','supabase-cron','scheduled_at',now()),
      timeout_milliseconds := 60000
    );
  $job$
);