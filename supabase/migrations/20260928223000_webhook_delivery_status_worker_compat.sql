-- Keep webhook delivery state machine aligned with the live dispatcher.
-- The worker claims rows as processing and marks successful deliveries as delivered.
alter table public.webhook_deliveries
  drop constraint if exists webhook_deliveries_status_check;

alter table public.webhook_deliveries
  add constraint webhook_deliveries_status_check
  check (status = any (array[
    'pending',
    'processing',
    'success',
    'delivered',
    'failed',
    'retrying'
  ]));