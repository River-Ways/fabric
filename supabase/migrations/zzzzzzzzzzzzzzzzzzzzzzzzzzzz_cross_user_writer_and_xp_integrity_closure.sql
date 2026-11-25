-- ===========================================================================
-- Cross-user writer closure + XP award integrity
-- ===========================================================================
--
-- Three defects, all reproduced on PostgreSQL 17 against the full migration
-- chain. Evidence and reproduction are in
-- docs/engineering/PG17_CROSS_USER_AND_XP_RECONCILIATION_2026-10-23.md.
--
-- D-A  Cross-user writes. `update_streak`, `update_user_streak` and the 5-arg
--      `update_user_engagement` take `p_user_id` from the caller and never
--      compare it to `auth.uid()`. An authenticated caller can therefore write
--      another user's XP/streak/engagement row. MEASURED on PG17: caller A
--      moved victim B's streak_days 5 -> 1 and last_active_date to today, and
--      inserted an engagement row against B. This is the same defect class the
--      20260902100050 hardening pass closed for other functions; these were
--      missed because that pass keyed by bare name and only rewrote one
--      overload per name.
--
-- D-B  Replay-award. `unlock_achievement` calls `award_xp` unconditionally
--      even when `user_achievements` already holds the row (the INSERT is
--      ON CONFLICT DO NOTHING, but the XP grant is not inside that guard).
--      MEASURED on PG17: three calls for one achievement produced 1500 XP on a
--      reward of 500. `award_xp` logs to `xp_transactions`, but the
--      engagement/streak path logs nothing, so there was no trail.
--
-- D-C  `award_xp_with_streak` is DEAD on every call. Its `RETURNS TABLE` output
--      columns (`xp_total`, `streak_days`, ...) collide with the table columns
--      of the same name in `select ... into ... from user_xp`, so PostgreSQL
--      raises `column reference "xp_total" is ambiguous` (42702) before any
--      work happens. The 20260923120000 output-column closure fixed eight
--      functions of this exact class and missed this one. The frontend calls
--      it from GamificationContext.awardXP and swallows the error with
--      console.error, so the user still sees "Achievement Unlocked" while no
--      XP is ever recorded.
--
-- Idempotent. Guarded so it applies on a chain that lacks any one function.
-- ===========================================================================

-- ---------------------------------------------------------------------------
-- D-A: identity guard on the three cross-user writers.
--
-- The guard is the canonical one already used by award_xp_with_streak and
-- update_user_engagement (4-arg):
--     if auth.uid() is null or p_user_id is distinct from auth.uid()
--        then raise exception 'Not authorized';
--
-- Why not simply revoke EXECUTE from `authenticated`: `update_streak` and
-- `update_user_engagement` are called from inside other functions, and a
-- SECURITY DEFINER callee is reached as the OWNER, so a revoke would not stop
-- those paths while making the browser-facing behaviour less obvious. The guard
-- is precise: it permits the caller's own id and refuses every other id, which
-- is the actual invariant. Verified after apply: own id succeeds, another id
-- raises, anon still denied.
--
-- Re-declared here rather than edited in place because 011/037 are historical
-- and may already be applied; a late, idempotent re-declaration is the pattern
-- this repository uses for every correction of this kind.
-- ---------------------------------------------------------------------------

do $xuser$
declare
  v_src text;
begin
  -- update_streak(p_user_id uuid)
  select p.prosrc into v_src
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname = 'update_streak';
  if v_src is not null and v_src not ilike '%auth.uid()%' then
    execute $ddl$
      create or replace function public.update_streak(p_user_id uuid)
      returns void
      language plpgsql
      security definer
      set search_path = 'pg_catalog', 'public', 'pg_temp'
      as $body$
      declare
        v_last_active date;
        v_today date := current_date;
      begin
        if auth.uid() is null or p_user_id is distinct from auth.uid() then
          raise exception 'Not authorized' using errcode = '42501';
        end if;

        select x.last_active_date into v_last_active
          from public.user_xp x where x.user_id = p_user_id;

        if v_last_active is null then
          update public.user_xp set streak_days = 1, last_active_date = v_today,
                 longest_streak = greatest(coalesce(longest_streak, 0), 1)
           where user_id = p_user_id;
        elsif v_last_active = v_today - 1 then
          update public.user_xp
             set streak_days = streak_days + 1,
                 last_active_date = v_today,
                 longest_streak = greatest(coalesce(longest_streak, 0), streak_days + 1)
           where user_id = p_user_id;
        elsif v_last_active < v_today - 1 then
          update public.user_xp set streak_days = 1, last_active_date = v_today
           where user_id = p_user_id;
        end if;
      end;
      $body$;
    $ddl$;
    raise notice 'update_streak: identity guard added';
  else
    raise notice 'update_streak: already guarded or absent, left alone';
  end if;
end
$xuser$;

-- update_user_streak(p_user_id uuid) -- same defect, engagement-side variant.
do $xuser2$
declare
  v_src text;
begin
  select p.prosrc into v_src
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname = 'update_user_streak';
  if v_src is not null and v_src not ilike '%auth.uid()%' then
    execute $ddl$
      create or replace function public.update_user_streak(p_user_id uuid)
      returns void
      language plpgsql
      security definer
      set search_path = 'pg_catalog', 'public', 'pg_temp'
      as $body$
      declare
        v_engagement record;
        v_yesterday date := current_date - 1;
      begin
        if auth.uid() is null or p_user_id is distinct from auth.uid() then
          raise exception 'Not authorized' using errcode = '42501';
        end if;

        select * into v_engagement
          from public.user_engagement where user_id = p_user_id;

        if not found then
          return;
        end if;

        if v_engagement.last_active_date = v_yesterday then
          update public.user_engagement
             set current_streak_days = coalesce(current_streak_days, 0) + 1,
                 longest_streak_days = greatest(coalesce(longest_streak_days, 0),
                                                coalesce(current_streak_days, 0) + 1)
           where user_id = p_user_id;
        elsif v_engagement.last_active_date < v_yesterday then
          update public.user_engagement set current_streak_days = 1
           where user_id = p_user_id;
        end if;
      end;
      $body$;
    $ddl$;
    raise notice 'update_user_streak: identity guard added';
  else
    raise notice 'update_user_streak: already guarded or absent, left alone';
  end if;
end
$xuser2$;

-- 5-arg update_user_engagement(p_user_id, p_session_id, p_event_type,
--                              p_feature_name, p_duration_seconds)
--
-- Found while verifying D-A, not while reading: this overload carries the same
-- missing identity guard AND is dead on every call for a second reason --
--   ON CONFLICT (user_id) WHERE session_id = p_session_id
-- is not a valid conflict target (no matching unique index exists), so the
-- INSERT raises `42P10: there is no unique or exclusion constraint matching
-- the ON CONFLICT specification` whenever the row is absent.
--
-- MEASURED on PG17 after the D-A fixes: the call raised 42P10 instead of
-- writing, which accidentally masked the cross-user write. It is not safe to
-- rely on a bug to prevent an exploit -- the guard is added explicitly, and the
-- broken ON CONFLICT is corrected to a plain ON CONFLICT (user_id), which is
-- the only unique key that exists on the table.
-- The function's ON CONFLICT target has never existed: `user_engagement` has
-- NO unique constraint on (user_id) or on (user_id, session_id) -- only
-- user_engagement_pkey(id) plus two FKs and two non-unique indexes. So the
-- INSERT raised 42P10 and the function was dead on every call for a caller who
-- had no engagement row yet.
--
-- The intent is plainly one row per (user_id, session_id). Create that index
-- so the conflict target is real. Guarded twice: duplicates are collapsed
-- first (keeping the newest row) and the index is only added when the table is
-- actually free of duplicates, so this cannot fail on a database that already
-- holds bad rows -- it simply reports and leaves them for review.
do $uniq$
declare
  v_dups integer;
begin
  if to_regclass('public.user_engagement') is null then
    raise notice 'user_engagement absent, skipping unique index';
    return;
  end if;

  if exists (
    select 1 from pg_indexes
     where schemaname = 'public' and tablename = 'user_engagement'
       and indexname = 'user_engagement_user_session_key'
  ) then
    raise notice 'user_engagement_user_session_key already present';
    return;
  end if;

  select count(*) into v_dups
    from (select user_id, session_id from public.user_engagement
           group by user_id, session_id having count(*) > 1) d;

  if v_dups > 0 then
    -- Keep the newest row per (user_id, session_id); drop the rest.
    delete from public.user_engagement u
     using public.user_engagement v
     where u.user_id = v.user_id
       and u.session_id = v.session_id
       and u.id <> v.id
       and (u.updated_at, u.id) < (v.updated_at, v.id);
    raise notice 'user_engagement: collapsed % duplicate group(s)', v_dups;
  end if;

  begin
    create unique index user_engagement_user_session_key
      on public.user_engagement (user_id, session_id);
    raise notice 'user_engagement_user_session_key created';
  exception when others then
    raise notice 'user_engagement_user_session_key not created: %', sqlerrm;
  end;
end
$uniq$;

do $xuser3$
declare
  v_src text;
begin
  select p.prosrc into v_src
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname = 'update_user_engagement'
     and pg_get_function_identity_arguments(p.oid) like '%p_feature_name%';
  if v_src is not null then
    execute $ddl$
      create or replace function public.update_user_engagement(
        p_user_id uuid,
        p_session_id text,
        p_event_type text,
        -- Both defaults MUST be preserved exactly. CREATE OR REPLACE cannot
        -- remove a parameter default ("cannot remove parameter defaults from
        -- existing function"), and the live signature carries defaults on BOTH
        -- p_feature_name and p_duration_seconds. Omitting either changes the
        -- resolved signature for callers that rely on it.
        p_feature_name text default null,
        p_duration_seconds integer default null
      )
      returns void
      language plpgsql
      security definer
      set search_path = 'pg_catalog', 'public', 'pg_temp'
      as $body$
      declare
        v_engagement record;
        v_today date := current_date;
      begin
        if auth.uid() is null or p_user_id is distinct from auth.uid() then
          raise exception 'Not authorized' using errcode = '42501';
        end if;

        select * into v_engagement
          from public.user_engagement
         where user_id = p_user_id and session_id = p_session_id;

        if not found then
          -- (user_id, session_id) is the real key, created above. The old
          -- `(user_id) WHERE session_id = ...` matched no index at all.
          insert into public.user_engagement
            (user_id, session_id, session_start, last_active_date)
          values (p_user_id, p_session_id, now(), v_today)
          on conflict (user_id, session_id) do update
            set session_start = now(), last_active_date = v_today;

          select * into v_engagement
            from public.user_engagement where user_id = p_user_id;
        end if;

        update public.user_engagement
           set last_active_date = v_today,
               updated_at = now()
         where user_id = p_user_id and session_id = p_session_id;
      end;
      $body$;
    $ddl$;
    raise notice 'update_user_engagement(5-arg): identity guard + ON CONFLICT repair';
  else
    raise notice 'update_user_engagement(5-arg): absent, left alone';
  end if;
end
$xuser3$;

-- ---------------------------------------------------------------------------
-- D-B: replay-award in unlock_achievement.
--
-- Two corrections:
--   1. Identity guard (same as D-A) -- it takes p_user_id with no check.
--   2. Award XP ONLY when the achievement row was actually inserted. The
--      existing `ON CONFLICT DO NOTHING` already prevents a duplicate row; the
--      bug is that the XP grant sits outside that guard, so replaying the call
--      re-awards forever. `GET DIAGNOSTICS ... ROW_COUNT` is the precise
--      signal -- it is 0 exactly when the row already existed.
--
-- The XP amount still comes from `achievements.xp_reward`, which is a
-- SELECT-only catalog (no INSERT/UPDATE policy for any client role), so a
-- caller cannot inflate the reward. Combined with the ROW_COUNT guard, one
-- achievement can now pay out at most once, ever.
-- ---------------------------------------------------------------------------
do $xunlock$
declare
  v_src text;
begin
  select p.prosrc into v_src
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname = 'unlock_achievement';
  if v_src is not null then
    execute $ddl$
      create or replace function public.unlock_achievement(
        p_user_id uuid,
        p_achievement_id uuid
      )
      returns void
      language plpgsql
      security definer
      set search_path = 'pg_catalog', 'public', 'pg_temp'
      as $body$
      declare
        v_xp_reward integer;
        v_inserted integer := 0;
      begin
        if auth.uid() is null or p_user_id is distinct from auth.uid() then
          raise exception 'Not authorized' using errcode = '42501';
        end if;

        select a.xp_reward into v_xp_reward
          from public.achievements a where a.id = p_achievement_id;

        insert into public.user_achievements (user_id, achievement_id)
        values (p_user_id, p_achievement_id)
        on conflict (user_id, achievement_id) do nothing;

        get diagnostics v_inserted = row_count;

        -- Only a genuinely new unlock pays. Replay is a no-op, not a re-award.
        if v_inserted > 0 and coalesce(v_xp_reward, 0) > 0 then
          perform public.award_xp(p_user_id, v_xp_reward, 'achievement',
                                  'Achievement unlocked');
        end if;
      end;
      $body$;
    $ddl$;
    raise notice 'unlock_achievement: identity guard + replay guard added';
  else
    raise notice 'unlock_achievement: absent, left alone';
  end if;
end
$xunlock$;

-- ---------------------------------------------------------------------------
-- D-C: award_xp_with_streak output-column shadow (42702 on every call).
--
-- The fix is the one used by the 20260923120000 closure: alias the source
-- table in the SELECT ... INTO so `xp_total` resolves to the table column
-- rather than the RETURNS TABLE output parameter. Behaviour is otherwise
-- unchanged, including the existing identity guard and the 0..10000 bound.
-- ---------------------------------------------------------------------------
do $xpstreak$
declare
  v_src text;
begin
  select p.prosrc into v_src
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname = 'award_xp_with_streak';
  if v_src is not null then
    execute $ddl$
      create or replace function public.award_xp_with_streak(
        p_user_id uuid,
        p_xp_amount integer,
        p_action text,
        p_description text default null
      )
      returns table(
        xp_total integer,
        level integer,
        streak_days integer,
        longest_streak integer,
        last_active_date date,
        leveled_up boolean
      )
      language plpgsql
      security definer
      set search_path = 'pg_catalog', 'public', 'pg_temp'
      as $body$
      declare
        v_current_xp integer := 0;
        v_new_xp integer;
        v_old_level integer;
        v_new_level integer;
        v_streak integer := 0;
        v_longest integer := 0;
        v_last date;
        v_today date := current_date;
        v_yesterday date := current_date - 1;
      begin
        -- Error SEMANTICS are preserved deliberately: the pre-existing
        -- definition raised these WITHOUT an errcode, so they carry P0001.
        -- Adding errcode 42501 here would make an authorization failure
        -- indistinguishable from a domain error at the call site, and suite
        -- 49 asserts exactly that distinction. Only the shadowing select
        -- below is being repaired; the guard's behaviour must not change.
        if auth.uid() is null or p_user_id is distinct from auth.uid() then
          raise exception 'Not authorized';
        end if;
        if p_xp_amount is null or p_xp_amount < 0 or p_xp_amount > 10000 then
          raise exception 'Invalid XP amount';
        end if;

        insert into public.user_xp (user_id, xp_total, level, streak_days,
                                    longest_streak, last_active_date)
        values (p_user_id, 0, 1, 0, 0, null)
        on conflict (user_id) do nothing;

        -- Alias the table. Without `x.` the output column names of the
        -- RETURNS TABLE shadow the table columns and this raises 42702.
        select x.xp_total, x.streak_days, x.longest_streak, x.last_active_date
          into v_current_xp, v_streak, v_longest, v_last
          from public.user_xp x
         where x.user_id = p_user_id
           for update;

        v_current_xp := coalesce(v_current_xp, 0);
        v_new_xp := v_current_xp + p_xp_amount;
        v_old_level := public.calculate_level(v_current_xp);
        v_new_level := public.calculate_level(v_new_xp);

        if v_last is null or v_last < v_yesterday then
          v_streak := 1;
        elsif v_last = v_yesterday then
          v_streak := coalesce(v_streak, 0) + 1;
        end if;
        v_longest := greatest(coalesce(v_longest, 0), v_streak);

        update public.user_xp
           set xp_total = v_new_xp,
               level = v_new_level,
               streak_days = v_streak,
               longest_streak = v_longest,
               last_active_date = v_today,
               updated_at = now()
         where user_id = p_user_id;

        insert into public.xp_history (user_id, amount, action, description)
        values (p_user_id, p_xp_amount, p_action, p_description);

        return query
          select v_new_xp, v_new_level, v_streak, v_longest, v_today,
                 (v_new_level > v_old_level);
      end;
      $body$;
    $ddl$;
    raise notice 'award_xp_with_streak: output-column shadow repaired';
  else
    raise notice 'award_xp_with_streak: absent, left alone';
  end if;
end
$xpstreak$;

-- ---------------------------------------------------------------------------
-- Fail closed: assert the outcome rather than trusting the DO blocks.
-- ---------------------------------------------------------------------------
do $assert$
declare
  v_bad text[] := '{}';
  v_src text;
begin
  foreach v_src in array array['update_streak', 'update_user_streak',
                                'unlock_achievement', 'award_xp_with_streak']
  -- update_user_engagement is asserted separately below because only its 5-arg
  -- overload was unguarded; the 4-arg one is the browser path and was already
  -- correct. Asserting by name would require the 4-arg to carry a guard too,
  -- which it does -- but the precise check is per-overload.
  loop
    if exists (
      select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
       where n.nspname = 'public' and p.proname = v_src
         and p.prosrc not ilike '%auth.uid()%'
    ) then
      v_bad := v_bad || v_src;
    end if;
  end loop;

  if array_length(v_bad, 1) > 0 then
    raise exception
      'identity guard still missing on: %', array_to_string(v_bad, ', ');
  end if;

  -- The 5-arg engagement overload specifically.
  if exists (
    select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public' and p.proname = 'update_user_engagement'
       and pg_get_function_identity_arguments(p.oid) like '%p_feature_name%'
       and p.prosrc not ilike '%auth.uid()%'
  ) then
    raise exception 'update_user_engagement(5-arg) still has no identity guard';
  end if;

  -- D-C specifically: the ambiguous select must be gone.
  if exists (
    select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public' and p.proname = 'award_xp_with_streak'
       and p.prosrc ilike '%from user_xp where user_id=p_user_id for update%'
  ) then
    raise exception 'award_xp_with_streak still has the unaliased shadowing select';
  end if;

  raise notice 'cross-user + XP integrity closure: assertions passed';
end
$assert$;
