-- Acquisition attribution needs to distinguish the source that first
-- discovered Avenize from the most recent campaign touch before signup.
-- Existing rows remain valid as last-touch records.

alter table public.discovery_referrals
  add column if not exists touch_type text not null default 'last';

alter table public.discovery_referrals
  drop constraint if exists discovery_referrals_touch_type_check;

alter table public.discovery_referrals
  add constraint discovery_referrals_touch_type_check
  check (touch_type in ('first', 'last'));

create index if not exists discovery_referrals_business_touch_idx
  on public.discovery_referrals (business_id, touch_type, created_at desc);

comment on column public.discovery_referrals.touch_type is
  'Attribution role: first = original discovery touch; last = most recent campaign/referrer touch before conversion.';
