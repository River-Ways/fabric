-- The vault extension is Supabase-managed and absent on a bare Postgres. A SQL
-- function resolves its body at CREATE time, so referencing vault.decrypted_secrets
-- unconditionally aborted the file. plpgsql defers resolution to first call, which
-- lets the function exist everywhere; on a DB without vault the guard below denies
-- (fail closed) instead of erroring.
create or replace function public.verify_webhook_dispatch_secret(p_secret text)
returns boolean
language plpgsql
security definer
set search_path = public, extensions, vault, pg_temp
as $$
begin
  if to_regclass('vault.decrypted_secrets') is null then
    return false;
  end if;
  return exists (
    select 1 from vault.decrypted_secrets
    where name = 'webhook_dispatch_cron_secret'
      and decrypted_secret = p_secret
  );
end;
$$;

revoke all on function public.verify_webhook_dispatch_secret(text) from public, anon, authenticated;
grant execute on function public.verify_webhook_dispatch_secret(text) to service_role;

create index if not exists idx_webhook_deliveries_pending
  on public.webhook_deliveries (status, next_retry_at, created_at)
  where status = 'pending';

-- Supabase-only scheduling: needs pg_cron, pg_net and the vault extension. On a
-- bare Postgres (CI) none of those exist, so the whole statement is guarded and
-- no-ops rather than aborting the migration. The scheduled call also runs in a
-- different session than the caller, so it must be schema-qualified.
do $$
begin
  if to_regclass('cron.job') is null
     or to_regclass('vault.decrypted_secrets') is null then
    return;
  end if;

  perform cron.schedule(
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
exception when others then null;
end $$;