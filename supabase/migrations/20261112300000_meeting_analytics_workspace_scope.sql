-- Meeting analytics must use the active workspace; compatibility overloads
-- are allowed only when exactly one active business membership exists.
create or replace function public.meeting_analytics(p_business_id uuid)
returns jsonb
language plpgsql stable security definer
set search_path = public, extensions, auth, storage, pg_temp
as $$
declare
  v_total bigint;
  v_completed bigint;
  v_upcoming bigint;
  v_cancelled bigint;
  v_overdue bigint;
  v_by_status jsonb;
  v_by_staff jsonb;
  v_daily jsonb;
begin
  IF p_business_id IS NULL OR NOT EXISTS(
    SELECT 1 FROM public.staff s WHERE s.user_id=auth.uid() AND s.business_id=p_business_id
      AND s.is_active IS TRUE AND s.active IS TRUE
  ) THEN RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501'; END IF;
  select count(*) into v_total from public.meetings where business_id = p_business_id;
  select count(*) into v_completed from public.meetings where business_id = p_business_id and lower(status) in ('completed','complete','done');
  select count(*) into v_upcoming from public.meetings where business_id = p_business_id and date >= current_date and lower(status) not in ('cancelled','canceled','completed','complete','done');
  select count(*) into v_cancelled from public.meetings where business_id = p_business_id and lower(status) in ('cancelled','canceled');
  select count(*) into v_overdue from public.meetings where business_id = p_business_id and (date + start_time) < now() and lower(status) not in ('cancelled','canceled','completed','complete','done');
  select coalesce(jsonb_agg(jsonb_build_object('status',status,'count',cnt) order by status),'[]'::jsonb) into v_by_status from (select coalesce(nullif(status,''),'unknown') status,count(*) cnt from public.meetings where business_id=p_business_id group by status) s;
  select coalesce(jsonb_agg(jsonb_build_object('staff_id',staff_id,'count',cnt) order by cnt desc),'[]'::jsonb) into v_by_staff from (select staff_id,count(*) cnt from public.meetings where business_id=p_business_id group by staff_id) s;
  select coalesce(jsonb_agg(jsonb_build_object('date',meeting_date,'count',cnt) order by meeting_date),'[]'::jsonb) into v_daily from (select date meeting_date,count(*) cnt from public.meetings where business_id=p_business_id and date >= current_date - 30 group by date) d;
  return jsonb_build_object('total_meetings',v_total,'completed_meetings',v_completed,'upcoming_meetings',v_upcoming,'cancelled_meetings',v_cancelled,'overdue_meetings',v_overdue,'by_status',v_by_status,'by_staff',v_by_staff,'daily',v_daily,'generated_at',now());
end;
$$;

create or replace function public.meeting_analytics(p_business_id uuid)
returns jsonb
language plpgsql stable security definer
set search_path = public, extensions, auth, storage, pg_temp
as $$
declare
  v_total bigint;
  v_completed bigint;
  v_upcoming bigint;
  v_cancelled bigint;
  v_overdue bigint;
  v_by_status jsonb;
  v_by_staff jsonb;
  v_daily jsonb;
begin
  perform public.assert_business_access(p_business_id);
  select count(*) into v_total from public.meetings where business_id = p_business_id;
  select count(*) into v_completed from public.meetings where business_id = p_business_id and lower(status) in ('completed','complete','done');
  select count(*) into v_upcoming from public.meetings where business_id = p_business_id and date >= current_date and lower(status) not in ('cancelled','canceled','completed','complete','done');
  select count(*) into v_cancelled from public.meetings where business_id = p_business_id and lower(status) in ('cancelled','canceled');
  select count(*) into v_overdue from public.meetings where business_id = p_business_id and (date + start_time) < now() and lower(status) not in ('cancelled','canceled','completed','complete','done');
  select coalesce(jsonb_agg(jsonb_build_object('status',status,'count',cnt) order by status),'[]'::jsonb) into v_by_status from (select coalesce(nullif(status,''),'unknown') status,count(*) cnt from public.meetings where business_id=p_business_id group by status) s;
  select coalesce(jsonb_agg(jsonb_build_object('staff_id',staff_id,'count',cnt) order by cnt desc),'[]'::jsonb) into v_by_staff from (select staff_id,count(*) cnt from public.meetings where business_id=p_business_id group by staff_id) s;
  select coalesce(jsonb_agg(jsonb_build_object('date',meeting_date,'count',cnt) order by meeting_date),'[]'::jsonb) into v_daily from (select date meeting_date,count(*) cnt from public.meetings where business_id=p_business_id and date >= current_date - 30 group by date) d;
  return jsonb_build_object('total_meetings',v_total,'completed_meetings',v_completed,'upcoming_meetings',v_upcoming,'cancelled_meetings',v_cancelled,'overdue_meetings',v_overdue,'by_status',v_by_status,'by_staff',v_by_staff,'daily',v_daily,'generated_at',now());
end;
$$;

create or replace function public.meeting_analytics(p_business_id uuid,p_period_days integer default 30)
returns jsonb
language plpgsql stable security definer
set search_path = public, extensions, auth, storage, pg_temp
as $$
declare
  v_business_id uuid;
  v_start_date date := current_date - greatest(coalesce(p_period_days,30),1) + 1;
  v_total bigint;
  v_hours numeric;
  v_transcripts bigint;
  v_decisions bigint;
  v_actions bigint;
  v_wasted jsonb;
  v_staff jsonb;
  v_completed_actions bigint := 0;
  v_action_items bigint := 0;
begin
  v_business_id := p_business_id;
  if v_business_id is null or not exists(
    select 1 from public.staff s where s.user_id=auth.uid() and s.business_id=v_business_id
      and s.is_active IS TRUE and s.active IS TRUE
  ) then raise exception 'Not authorized' using errcode='42501'; end if;

  select count(*), coalesce(sum(extract(epoch from ((date + end_time) - (date + start_time)))/3600),0)
    into v_total,v_hours
  from public.meetings
  where business_id=v_business_id and date >= v_start_date and date <= current_date + 1;

  select count(*) into v_transcripts from public.meeting_captures
  where business_id=v_business_id and created_at::date >= v_start_date
    and lower(capture_type) in ('transcript','transcription','meeting_transcript');
  select count(*) into v_decisions from public.meeting_captures
  where business_id=v_business_id and created_at::date >= v_start_date
    and lower(capture_type) in ('decision','decisions');
  select count(*) into v_actions from public.meeting_captures
  where business_id=v_business_id and created_at::date >= v_start_date
    and lower(capture_type) in ('action','actions','action_item','action_items');

  select coalesce(jsonb_agg(jsonb_build_object('meeting_id',m.id,'title',m.title,'date',m.date,'duration_hours',case when m.start_time is not null and m.end_time is not null then round((extract(epoch from ((m.date+m.end_time)-(m.date+m.start_time)))/3600)::numeric,2) else null end) order by m.date desc),'[]'::jsonb)
  into v_wasted from public.meetings m
  where m.business_id=v_business_id and m.date >= v_start_date and m.date <= current_date
    and coalesce(nullif(trim(m.notes),''),'')='' and coalesce(nullif(trim(m.agenda),''),'')=''
    and not exists (select 1 from public.meeting_captures c where c.meeting_id=m.id);

  select coalesce(jsonb_agg(jsonb_build_object('staff_id',s.id,'staff_name',coalesce(nullif(s.full_name,''),s.name,s.email),'meetings_created',(select count(*) from public.meetings m where m.business_id=v_business_id and m.staff_id=s.id and m.date >= v_start_date),'meetings_attended',(select count(*) from public.meetings m where m.business_id=v_business_id and m.date >= v_start_date and m.attendees is not null and m.attendees::text like '%'||s.id::text||'%')) order by coalesce(nullif(s.full_name,''),s.name,s.email)),'[]'::jsonb)
  into v_staff from public.staff s where s.business_id=v_business_id and s.is_active=true;

  return jsonb_build_object(
    'period_days',greatest(coalesce(p_period_days,30),1),
    'totals',jsonb_build_object('total_meetings',v_total,'total_hours',round(v_hours,2),'meetings_with_transcripts',v_transcripts,'total_decisions',v_decisions,'total_actions',v_actions),
    'action_completion_pct',case when v_action_items=0 then null else round((v_completed_actions::numeric/v_action_items::numeric)*100,2) end,
    'wasted_meetings',v_wasted,'wasted_meetings_count',jsonb_array_length(v_wasted),'per_staff',v_staff
  );
end;
$$;

CREATE OR REPLACE FUNCTION public.meeting_analytics(p_period_days integer DEFAULT 30)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $$
DECLARE v_business_id uuid;
BEGIN
 SELECT min(s.business_id) INTO v_business_id FROM public.staff s
 WHERE s.user_id=auth.uid() AND s.is_active IS TRUE AND s.active IS TRUE
 HAVING count(DISTINCT s.business_id)=1;
 IF v_business_id IS NULL THEN RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501'; END IF;
 RETURN public.meeting_analytics(v_business_id,p_period_days);
END;
$$;

REVOKE ALL ON FUNCTION public.meeting_analytics(uuid) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.meeting_analytics() FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.meeting_analytics(integer) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.meeting_analytics(uuid,integer) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.meeting_analytics(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.meeting_analytics() TO authenticated;
GRANT EXECUTE ON FUNCTION public.meeting_analytics(integer) TO authenticated;
GRANT EXECUTE ON FUNCTION public.meeting_analytics(uuid,integer) TO authenticated;
NOTIFY pgrst,'reload schema';
