-- accept_invite is dead on production: public.invites has no used_at column.
--
--   UPDATE public.invites SET used = true, used_at = now() WHERE ...
--   ERROR: column "used_at" of relation "invites" does not exist
--
-- Found by executing the invitation acceptance path, not by reading code. The
-- consequence is total: every invited employee fails to join, because the RPC
-- raises before inserting the staff row. Invitation email and acceptance are
-- separate failures and both were live.
--
-- Additive and idempotent. used_at is also the audit field the lifecycle needs.
alter table public.invites add column if not exists used_at timestamptz;

comment on column public.invites.used_at is
  'When the invitation was consumed by accept_invite. Required by the RPC.';
