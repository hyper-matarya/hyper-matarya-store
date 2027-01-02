create or replace function hm_staff_private.presence_board()
returns jsonb language plpgsql stable security definer set search_path to '' as $$
declare g hm_staff_private.geo_settings%rowtype;
begin
  if not hm_staff_private.manager() then raise exception 'Manager permission required' using errcode='42501'; end if;
  select * into g from hm_staff_private.geo_settings where singleton;
  return jsonb_build_object('server_time',now(),'geo_enabled',coalesce(g.enabled,false),'geo_configured',g.latitude is not null and g.longitude is not null,'rows',
   coalesce((
    select jsonb_agg(jsonb_build_object('employee_id',p.user_id,'name',p.name,'role',p.role,'checked_in',a.checked_in,'last_seen_at',s.last_seen_at,'left_at',t.left_at,
      'state',case
        when a.id is null then 'off'
        when (now()>=coalesce(greatest(a.checked_in,ps.end_at)+interval '15 minutes',a.checked_in+interval '24 hours') and ps.end_at is not null) or now()>=a.checked_in+interval '24 hours' then 'review'
        when p.role<>'employee' or not coalesce(g.enabled,false) then 'unverified'
        when t.left_at is not null then 'away'
        when s.valid_until>now() then 'on'
        else 'unverified' end) order by p.name,p.user_id)
    from public.hm_staff_profiles p
    left join lateral (select id,checked_in,work_date,scheduled_at from public.hm_staff_attendance where user_id=p.user_id and checked_out is null order by checked_in desc limit 1) a on true
    left join lateral (select end_at from hm_staff_private.planned_shifts(a.work_date) where employee_id=p.user_id and start_at=a.scheduled_at limit 1) ps on a.id is not null
    left join lateral (select gs.last_seen_at,gs.valid_until from hm_staff_private.geo_sessions gs
       join auth.sessions au on au.id::text=gs.session_id and au.user_id=gs.employee_id and (au.not_after is null or au.not_after>now())
       where gs.employee_id=p.user_id and gs.revision=g.revision order by (gs.valid_until>now()) desc nulls last,gs.last_seen_at desc limit 1) s on true
    left join lateral (select left_at from hm_staff_private.geo_trips where employee_id=p.user_id and attendance_id=a.id and ended_at is null order by left_at desc limit 1) t on true
    where p.status='active' and p.role in ('employee','manager')
   ),'[]'::jsonb));
end $$;
revoke all on function hm_staff_private.presence_board() from public,anon,authenticated;
grant execute on function hm_staff_private.presence_board() to authenticated;

create or replace function public.hm_staff_presence_board() returns jsonb language sql stable security invoker set search_path to ''
as $$ select hm_staff_private.presence_board() $$;
revoke all on function public.hm_staff_presence_board() from public,anon,authenticated;
grant execute on function public.hm_staff_presence_board() to authenticated;
