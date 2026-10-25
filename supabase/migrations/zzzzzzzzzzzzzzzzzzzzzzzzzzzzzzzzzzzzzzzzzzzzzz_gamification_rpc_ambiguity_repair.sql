-- ============================================================================
-- Gamification RPC ambiguity repair
-- ============================================================================
-- Two `RETURNS TABLE` functions declare OUT parameters whose names collide with
-- columns they select, and neither carries a `#variable_conflict` directive, so
-- PL/pgSQL resolves the bare name as the variable and aborts with
--
--     ERROR: column reference "xp_total" is ambiguous
--
-- The functions have app callers, so both paths fail at runtime:
--
--   award_xp_with_streak   src/lib/GamificationContext.tsx:270  (awardXP)
--   check_achievements     reached through awardXP -> achievement unlock
--
-- `award_xp_with_streak` is the atomic replacement for a client-side
-- read-modify-write that lost XP under concurrency, so this is not a cosmetic
-- break: every XP award and every achievement unlock fails.
--
-- THE FIX is the idiom already used elsewhere in this schema. Two functions
-- (`refresh_business_metrics`, `run_integrity_scan`) carry
-- `#variable_conflict use_column`, which resolves a bare name to the column.
-- That is the correct direction here: the intent in both functions is the table
-- column (`user_xp.xp_total`, `user_achievements.achievement_id`), and the OUT
-- parameters are only assigned in the final `RETURN QUERY`, where they are
-- written as the `v_`-prefixed locals.
--
-- Why this migration sorts last: both functions are created and replaced by
-- several earlier migrations, so a fix placed earlier would be overwritten. It
-- must come after `20260902100050_harden_remaining_cross_tenant_rpcs.sql`, which
-- is the last definition of `award_xp_with_streak`.
--
-- Verified by tests/database/54_gamification_rpc_ambiguity.sql.
-- ============================================================================

-- ---------------------------------------------------------------------------
-- award_xp_with_streak
-- ---------------------------------------------------------------------------
-- Body is byte-identical to the definition in
-- 20260902100050_harden_remaining_cross_tenant_rpcs.sql apart from the added
-- directive, so the tenant check and the atomic upsert are unchanged.
create or replace function public.award_xp_with_streak(p_user_id uuid,p_xp_amount integer,p_action text,p_description text default null)
returns table(xp_total integer,level integer,streak_days integer,longest_streak integer,last_active_date date,leveled_up boolean)
language plpgsql security definer set search_path='pg_catalog','public','pg_temp' as $$
#variable_conflict use_column
declare v_current_xp integer:=0; v_new_xp integer; v_old_level integer; v_new_level integer; v_streak integer:=0; v_longest integer:=0; v_last date; v_today date:=current_date; v_yesterday date:=current_date-1;
begin
  if auth.uid() is null or p_user_id is distinct from auth.uid() then raise exception 'Not authorized'; end if;
  if p_xp_amount is null or p_xp_amount<0 or p_xp_amount>10000 then raise exception 'Invalid XP amount'; end if;
  insert into public.user_xp(user_id,xp_total,level,streak_days,longest_streak,last_active_date) values(p_user_id,0,1,0,0,null) on conflict(user_id) do nothing;
  select xp_total,streak_days,longest_streak,last_active_date into v_current_xp,v_streak,v_longest,v_last from public.user_xp where user_id=p_user_id for update;
  v_current_xp:=coalesce(v_current_xp,0); v_new_xp:=v_current_xp+p_xp_amount; v_old_level:=public.calculate_level(v_current_xp); v_new_level:=public.calculate_level(v_new_xp);
  if v_last is null or v_last<v_yesterday then v_streak:=1; elsif v_last=v_yesterday then v_streak:=v_streak+1; end if;
  v_longest:=greatest(coalesce(v_longest,0),v_streak);
  update public.user_xp set xp_total=v_new_xp,level=v_new_level,streak_days=v_streak,longest_streak=v_longest,last_active_date=v_today,updated_at=now() where user_id=p_user_id;
  insert into public.xp_history(user_id,amount,action,description) values(p_user_id,p_xp_amount,p_action,p_description);
  return query select v_new_xp,v_new_level,v_streak,v_longest,v_today,(v_new_level>v_old_level);
end; $$;

-- ---------------------------------------------------------------------------
-- check_achievements
-- ---------------------------------------------------------------------------
-- The colliding name is `achievement_id`, which appears inside a subquery over
-- `user_achievements`. `#variable_conflict use_column` resolves it to the
-- column, which is the intent: the subquery must list achievements the user has
-- already unlocked.
create or replace function public.check_achievements(p_user_id uuid)
returns table(achievement_id uuid,key text,name text,xp_reward integer)
language plpgsql security definer set search_path='pg_catalog','public','pg_temp' as $$
#variable_conflict use_column
declare v_user_xp record; v_ach record;
begin
  if auth.uid() is null or p_user_id is distinct from auth.uid() then raise exception 'Not authorized'; end if;
  select * into v_user_xp from public.user_xp where user_id=p_user_id;
  if v_user_xp.user_id is null then return; end if;
  for v_ach in select a.* from public.achievements a where a.id not in (select achievement_id from public.user_achievements where user_id=p_user_id) loop
    if v_ach.key='streak_3' and v_user_xp.streak_days >= 3 then
      perform public.unlock_achievement(p_user_id,v_ach.id);
      return query select v_ach.id,v_ach.key,v_ach.name,v_ach.xp_reward;
    end if;
  end loop;
end; $$;

-- ---------------------------------------------------------------------------
-- Privileges — preserved from the definitions being replaced
-- ---------------------------------------------------------------------------
revoke execute on function public.award_xp_with_streak(uuid,integer,text,text) from public, anon;
revoke execute on function public.check_achievements(uuid) from public, anon;
grant execute on function public.award_xp_with_streak(uuid,integer,text,text) to authenticated;
grant execute on function public.check_achievements(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- Assertion: neither function may be left without the directive
-- ---------------------------------------------------------------------------
do $assert$
declare v_bad text;
begin
  select string_agg(p.proname, ', ') into v_bad
  from pg_proc p
  where p.pronamespace = 'public'::regnamespace
    and p.proname in ('award_xp_with_streak', 'check_achievements')
    and p.prosrc not like '%#variable_conflict%';

  if v_bad is not null then
    raise exception 'gamification ambiguity repair incomplete: % lacks #variable_conflict', v_bad;
  end if;

  raise notice 'gamification_rpc_ambiguity_repair: award_xp_with_streak and check_achievements repaired';
end
$assert$;
