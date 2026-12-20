-- Feature interest: the signed-in "Coming to Avenize" directory must be able to
-- record that a person wants a capability, without turning an unreleased
-- feature into something that looks usable.
--
-- Writes go through a SECURITY DEFINER RPC, never a direct client insert:
--   * the caller's business is either the explicitly supplied active business
--     (verified against a real staff row) or their own staff row — never a
--     value the client can set without membership;
--   * interest is unique per (business, user, feature), so a double click or a
--     retry is idempotent rather than a duplicate row;
--   * a client that loses the migration sees an error, never a false success.
--
-- p_business_id exists because a user can belong to several businesses
-- (subsidiaries). Resolving "the caller's business" with LIMIT 1 would record
-- interest against an arbitrary tenant; the active business is a client-side
-- choice, so the client states it and the server verifies it.

create table if not exists public.feature_interest (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  feature_key text not null,
  note text,
  created_at timestamptz not null default now(),
  unique (business_id, user_id, feature_key)
);

create index if not exists idx_feature_interest_business
  on public.feature_interest (business_id, feature_key);

-- Bound the inputs. A feature key is a catalogue identifier, not free text;
-- the note is a short message, not a document. NOT VALID keeps the constraint
-- addable on a database that already holds rows, while still enforcing every
-- new write.
do $do$
begin
  if not exists (
    select 1 from pg_constraint
    where conrelid = 'public.feature_interest'::regclass
      and conname = 'feature_interest_key_len'
  ) then
    alter table public.feature_interest
      add constraint feature_interest_key_len
      check (length(feature_key) between 1 and 120) not valid;
  end if;

  if not exists (
    select 1 from pg_constraint
    where conrelid = 'public.feature_interest'::regclass
      and conname = 'feature_interest_note_len'
  ) then
    alter table public.feature_interest
      add constraint feature_interest_note_len
      check (note is null or length(note) <= 1000) not valid;
  end if;
end
$do$;

alter table public.feature_interest enable row level security;

-- A person may read their own interest rows. They may not write directly:
-- business_id and user_id must be derived by the RPC, not supplied by a client.
drop policy if exists feature_interest_read_own on public.feature_interest;
create policy feature_interest_read_own
  on public.feature_interest
  for select
  to authenticated
  using (user_id = auth.uid());

revoke all on public.feature_interest from public, anon, authenticated;
grant select on public.feature_interest to authenticated;

-- Signature changes must drop the prior overload: CREATE OR REPLACE cannot
-- replace across identity arguments, and two candidates would make a named
-- call ambiguous. Both prior signatures are removed explicitly.
drop function if exists public.register_feature_interest(text, text);
drop function if exists public.my_feature_interest();

create or replace function public.register_feature_interest(
  p_feature_key text,
  p_note text default null,
  p_business_id uuid default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_business_id uuid;
  v_memberships int;
  v_key text := nullif(btrim(coalesce(p_feature_key, '')), '');
  v_note text := nullif(btrim(coalesce(p_note, '')), '');
  v_row public.feature_interest%rowtype;
begin
  if auth.uid() is null then
    raise exception 'authentication_required' using errcode = '42501';
  end if;

  if v_key is null then
    raise exception 'feature_key_required' using errcode = '22023';
  end if;

  if length(v_key) > 120 then
    raise exception 'feature_key_too_long' using errcode = '22023';
  end if;

  if v_note is not null and length(v_note) > 1000 then
    raise exception 'note_too_long' using errcode = '22023';
  end if;

  if p_business_id is not null then
    if not exists (
      select 1 from public.staff s
      where s.user_id = auth.uid() and s.business_id = p_business_id
    ) then
      raise exception 'business_membership_required' using errcode = '42501';
    end if;
    v_business_id := p_business_id;
  else
    -- Omitting the business is only unambiguous for a single-business member.
    -- Picking the earliest staff row would file interest against whichever
    -- business the person joined first, not the one they are working in.
    select count(*) into v_memberships
    from public.staff s
    where s.user_id = auth.uid();

    if v_memberships = 0 then
      raise exception 'business_membership_required' using errcode = '42501';
    end if;

    if v_memberships > 1 then
      raise exception 'business_id_required' using errcode = '22023';
    end if;

    select s.business_id into v_business_id
    from public.staff s
    where s.user_id = auth.uid();
  end if;

  if v_business_id is null then
    raise exception 'business_membership_required' using errcode = '42501';
  end if;

  insert into public.feature_interest (business_id, user_id, feature_key, note)
  values (v_business_id, auth.uid(), v_key, v_note)
  on conflict (business_id, user_id, feature_key) do update
    set note = coalesce(excluded.note, public.feature_interest.note)
  returning * into v_row;

  return jsonb_build_object(
    'registered', true,
    'feature_key', v_row.feature_key,
    'business_id', v_row.business_id,
    'created_at', v_row.created_at
  );
end;
$fn$;

create or replace function public.my_feature_interest(
  p_business_id uuid default null
)
returns table (feature_key text, created_at timestamptz)
language plpgsql
stable
security definer
set search_path = public
as $fn$
declare
  v_business_id uuid;
  v_memberships int;
begin
  if auth.uid() is null then
    return;
  end if;

  if p_business_id is not null then
    if not exists (
      select 1 from public.staff s
      where s.user_id = auth.uid() and s.business_id = p_business_id
    ) then
      return;
    end if;
    v_business_id := p_business_id;
  else
    select count(*) into v_memberships
    from public.staff s
    where s.user_id = auth.uid();

    if v_memberships = 0 then
      return;
    end if;

    if v_memberships > 1 then
      raise exception 'business_id_required' using errcode = '22023';
    end if;

    select s.business_id into v_business_id
    from public.staff s
    where s.user_id = auth.uid();
  end if;

  if v_business_id is null then
    return;
  end if;

  return query
    select fi.feature_key, fi.created_at
    from public.feature_interest fi
    where fi.user_id = auth.uid()
      and fi.business_id = v_business_id
    order by fi.created_at desc;
end;
$fn$;

revoke all on function public.register_feature_interest(text, text, uuid) from public, anon;
revoke all on function public.my_feature_interest(uuid) from public, anon;
grant execute on function public.register_feature_interest(text, text, uuid) to authenticated;
grant execute on function public.my_feature_interest(uuid) to authenticated;
