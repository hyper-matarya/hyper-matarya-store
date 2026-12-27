-- Hyper Matarya staff extension. New isolated objects only; no change to store tables.
create schema hm_staff_private;
revoke all on schema hm_staff_private from public, anon, authenticated;
grant usage on schema hm_staff_private to authenticated;

create table public.hm_staff_profiles (
  user_id uuid primary key references auth.users(id),
  name text not null check(char_length(trim(name)) between 2 and 80),
  role text not null default 'employee' check(role in ('admin','manager','employee')),
  status text not null default 'pending' check(status in ('pending','active','inactive')),
  shift_start time not null default '09:00',
  grace_minutes integer not null default 10 check(grace_minutes between 0 and 120),
  created_at timestamptz not null default now()
);
-- Existing store administrator is the initial staff administrator; no credentials copied.
insert into public.hm_staff_profiles(user_id,name,role,status)
select user_id,'إدارة هايبر المطرية','admin','active' from public.store_admins;

create table public.hm_staff_attendance (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.hm_staff_profiles(user_id),
  work_date date not null,
  checked_in timestamptz not null default now(),
  checked_out timestamptz,
  scheduled_at timestamptz not null,
  late_minutes integer not null check(late_minutes>=0),
  grace_minutes integer not null check(grace_minutes between 0 and 120),
  unique(user_id,work_date),
  check(checked_out is null or checked_out >= checked_in)
);
create unique index hm_staff_one_open_shift on public.hm_staff_attendance(user_id) where checked_out is null;
create index hm_staff_attendance_date on public.hm_staff_attendance(work_date desc);

create table public.hm_staff_tasks (
  id uuid primary key default gen_random_uuid(),
  employee_id uuid not null references public.hm_staff_profiles(user_id),
  created_by uuid not null default auth.uid() references public.hm_staff_profiles(user_id),
  title text not null check(char_length(trim(title)) between 2 and 160),
  kind text not null default 'task' check(kind in ('task','clean')),
  due_date date not null,
  requires_photo boolean not null default true,
  status text not null default 'pending' check(status in ('pending','submitted','approved','rejected')),
  proof text check(proof is null or (char_length(proof)<=400000 and proof ~ '^data:image/jpeg;base64,[A-Za-z0-9+/=]+$')),
  employee_note text not null default '' check(char_length(employee_note)<=500),
  review_note text not null default '' check(char_length(review_note)<=500),
  submitted_at timestamptz,
  reviewed_at timestamptz,
  reviewed_by uuid references public.hm_staff_profiles(user_id),
  created_at timestamptz not null default now()
);
create index hm_staff_tasks_employee on public.hm_staff_tasks(employee_id,due_date desc);
create index hm_staff_tasks_review on public.hm_staff_tasks(status,due_date);

create table public.hm_staff_counts (
  id uuid primary key default gen_random_uuid(),
  author_id uuid not null default auth.uid() references public.hm_staff_profiles(user_id),
  product text not null check(char_length(trim(product)) between 2 and 150),
  barcode text not null default '' check(char_length(barcode)<=40),
  quantity numeric(12,3) not null check(quantity>=0),
  threshold numeric(12,3) not null check(threshold>=0),
  unit text not null default 'قطعة' check(unit in ('قطعة','كرتونة','كيلو','عبوة')),
  note text not null default '' check(char_length(note)<=300),
  created_at timestamptz not null default now()
);
create index hm_staff_counts_author on public.hm_staff_counts(author_id,created_at desc);
create index hm_staff_counts_date on public.hm_staff_counts(created_at desc);

create table public.hm_staff_ideas (
  id uuid primary key default gen_random_uuid(),
  author_id uuid not null default auth.uid() references public.hm_staff_profiles(user_id),
  title text not null check(char_length(trim(title)) between 2 and 500),
  status text not null default 'new' check(status in ('new','planned','done','closed')),
  created_at timestamptz not null default now()
);
create index hm_staff_ideas_author on public.hm_staff_ideas(author_id,created_at desc);

create table public.hm_staff_marketing (
  id uuid primary key default gen_random_uuid(),
  author_id uuid not null default auth.uid() references public.hm_staff_profiles(user_id),
  kind text not null check(kind in ('post','offer')),
  title text not null check(char_length(trim(title)) between 2 and 150),
  body text not null default '' check(char_length(body)<=4000),
  scheduled_date date not null,
  old_price numeric(12,2),
  new_price numeric(12,2),
  status text not null default 'draft' check(status in ('draft','published','archived')),
  created_at timestamptz not null default now(),
  check((kind='post' and old_price is null and new_price is null) or
        (kind='offer' and old_price is not null and new_price is not null and old_price>new_price and new_price>0))
);
create index hm_staff_marketing_date on public.hm_staff_marketing(scheduled_date desc);

-- All authorization comes from server-controlled profile and live auth session.
create function hm_staff_private.live() returns boolean language sql stable security definer set search_path = '' as $$
  select auth.uid() is not null and exists (
    select 1 from auth.sessions s where s.user_id=auth.uid() and s.id::text=auth.jwt()->>'session_id'
      and (s.not_after is null or s.not_after>now())
  )
$$;
create function hm_staff_private.active() returns boolean language sql stable security definer set search_path = '' as $$
  select hm_staff_private.live() and exists(select 1 from public.hm_staff_profiles p where p.user_id=auth.uid() and p.status='active')
$$;
create function hm_staff_private.manager() returns boolean language sql stable security definer set search_path = '' as $$
  select hm_staff_private.live() and exists(select 1 from public.hm_staff_profiles p where p.user_id=auth.uid() and p.status='active' and p.role in ('admin','manager'))
$$;
create function hm_staff_private.admin() returns boolean language sql stable security definer set search_path = '' as $$
  select hm_staff_private.live() and exists(select 1 from public.hm_staff_profiles p where p.user_id=auth.uid() and p.status='active' and p.role='admin')
$$;
revoke all on all functions in schema hm_staff_private from public, anon, authenticated;
grant execute on function hm_staff_private.live(),hm_staff_private.active(),hm_staff_private.manager(),hm_staff_private.admin() to authenticated;

alter table public.hm_staff_profiles enable row level security;
alter table public.hm_staff_attendance enable row level security;
alter table public.hm_staff_tasks enable row level security;
alter table public.hm_staff_counts enable row level security;
alter table public.hm_staff_ideas enable row level security;
alter table public.hm_staff_marketing enable row level security;
revoke all on public.hm_staff_profiles,public.hm_staff_attendance,public.hm_staff_tasks,public.hm_staff_counts,public.hm_staff_ideas,public.hm_staff_marketing from public,anon,authenticated;
grant select on public.hm_staff_profiles,public.hm_staff_attendance,public.hm_staff_tasks,public.hm_staff_counts,public.hm_staff_ideas,public.hm_staff_marketing to authenticated;
grant insert(user_id,name) on public.hm_staff_profiles to authenticated;
grant update(name,role,status,shift_start,grace_minutes) on public.hm_staff_profiles to authenticated;
grant insert(employee_id,title,kind,due_date,requires_photo) on public.hm_staff_tasks to authenticated;
grant insert(product,barcode,quantity,threshold,unit,note) on public.hm_staff_counts to authenticated;
grant insert(title),update(status) on public.hm_staff_ideas to authenticated;
grant insert(kind,title,body,scheduled_date,old_price,new_price),update(status,body,scheduled_date) on public.hm_staff_marketing to authenticated;

create policy staff_profiles_read on public.hm_staff_profiles for select to authenticated
  using ((select hm_staff_private.live()) and (user_id=(select auth.uid()) or (select hm_staff_private.manager())));
create policy staff_profiles_request on public.hm_staff_profiles for insert to authenticated
  with check ((select hm_staff_private.live()) and user_id=(select auth.uid()) and role='employee' and status='pending');
create policy staff_profiles_manage on public.hm_staff_profiles for update to authenticated
  using ((select hm_staff_private.admin()) and user_id<>(select auth.uid()) and role<>'admin')
  with check ((select hm_staff_private.admin()) and user_id<>(select auth.uid()) and role<>'admin');
create policy staff_attendance_read on public.hm_staff_attendance for select to authenticated
  using ((select hm_staff_private.active()) and (user_id=(select auth.uid()) or (select hm_staff_private.manager())));
create policy staff_tasks_read on public.hm_staff_tasks for select to authenticated
  using ((select hm_staff_private.active()) and (employee_id=(select auth.uid()) or (select hm_staff_private.manager())));
create policy staff_tasks_create on public.hm_staff_tasks for insert to authenticated
  with check ((select hm_staff_private.manager()) and created_by=(select auth.uid()) and status='pending' and
    exists(select 1 from public.hm_staff_profiles p where p.user_id=employee_id and p.status='active'));
create policy staff_counts_read on public.hm_staff_counts for select to authenticated
  using ((select hm_staff_private.active()) and (author_id=(select auth.uid()) or (select hm_staff_private.manager())));
create policy staff_counts_create on public.hm_staff_counts for insert to authenticated
  with check ((select hm_staff_private.active()) and author_id=(select auth.uid()));
create policy staff_ideas_read on public.hm_staff_ideas for select to authenticated
  using ((select hm_staff_private.active()) and (author_id=(select auth.uid()) or (select hm_staff_private.manager())));
create policy staff_ideas_create on public.hm_staff_ideas for insert to authenticated
  with check ((select hm_staff_private.active()) and author_id=(select auth.uid()) and status='new');
create policy staff_ideas_manage on public.hm_staff_ideas for update to authenticated
  using ((select hm_staff_private.manager())) with check ((select hm_staff_private.manager()));
create policy staff_marketing_read on public.hm_staff_marketing for select to authenticated using ((select hm_staff_private.manager()));
create policy staff_marketing_create on public.hm_staff_marketing for insert to authenticated
  with check ((select hm_staff_private.manager()) and author_id=(select auth.uid()) and status='draft');
create policy staff_marketing_update on public.hm_staff_marketing for update to authenticated
  using ((select hm_staff_private.manager())) with check ((select hm_staff_private.manager()));

-- A server-timestamped punch; one open shift, one shift per scheduled work date.
create function hm_staff_private.punch(p_action text) returns text language plpgsql security definer set search_path = '' as $$
declare
  p public.hm_staff_profiles%rowtype;
  opened public.hm_staff_attendance%rowtype;
  ts timestamptz := clock_timestamp();
  local_ts timestamp := ts at time zone 'Africa/Cairo';
  shift_ts timestamp;
  scheduled timestamptz;
  workday date;
begin
  if not hm_staff_private.active() then raise exception 'Account is not active'; end if;
  select * into p from public.hm_staff_profiles where user_id=auth.uid() for update;
  if p.status <> 'active' then raise exception 'Account is not active'; end if;
  select * into opened from public.hm_staff_attendance where user_id=p.user_id and checked_out is null for update;
  if p_action='out' then
    if opened.id is null then raise exception 'No open shift'; end if;
    update public.hm_staff_attendance set checked_out=ts where id=opened.id;
    return 'checked_out';
  elsif p_action='in' then
    if opened.id is not null then raise exception 'A shift is already open'; end if;
    shift_ts:=local_ts::date + p.shift_start;
    if p.shift_start >= time '18:00' and local_ts::time < time '08:00' then shift_ts:=shift_ts-interval '1 day'; end if;
    workday:=shift_ts::date;
    scheduled:=shift_ts at time zone 'Africa/Cairo';
    if exists(select 1 from public.hm_staff_attendance where user_id=p.user_id and work_date=workday) then
      raise exception 'Attendance already recorded for this shift';
    end if;
    insert into public.hm_staff_attendance(user_id,work_date,checked_in,scheduled_at,late_minutes,grace_minutes)
    values(p.user_id,workday,ts,scheduled,greatest(0,floor(extract(epoch from (ts-scheduled))/60)::integer),p.grace_minutes);
    return 'checked_in';
  else raise exception 'Invalid attendance action'; end if;
end $$;
-- Explicit transition functions prevent employees approving their own work.
create function hm_staff_private.submit_task(p_id uuid,p_proof text,p_note text) returns text language plpgsql security definer set search_path = '' as $$
declare t public.hm_staff_tasks%rowtype;
begin
  if not hm_staff_private.active() then raise exception 'Account is not active'; end if;
  select * into t from public.hm_staff_tasks where id=p_id and employee_id=auth.uid() for update;
  if t.id is null or t.status not in ('pending','rejected') then raise exception 'Task cannot be submitted'; end if;
  if t.requires_photo and p_proof is null then raise exception 'Photo required'; end if;
  update public.hm_staff_tasks set status='submitted',proof=p_proof,employee_note=coalesce(p_note,''),submitted_at=now(),review_note='',reviewed_at=null,reviewed_by=null where id=t.id;
  return 'submitted';
end $$;
create function hm_staff_private.review_task(p_id uuid,p_approve boolean,p_note text) returns text language plpgsql security definer set search_path = '' as $$
declare t public.hm_staff_tasks%rowtype;
begin
  if not hm_staff_private.manager() then raise exception 'Manager permission required'; end if;
  select * into t from public.hm_staff_tasks where id=p_id for update;
  if t.id is null or t.status<>'submitted' then raise exception 'Task not awaiting review'; end if;
  if t.employee_id=auth.uid() then raise exception 'Self-review is not allowed'; end if;
  if p_approve is null then raise exception 'Invalid review'; end if;
  if not p_approve and length(trim(coalesce(p_note,'')))=0 then raise exception 'Rejection reason required'; end if;
  update public.hm_staff_tasks set status=case when p_approve then 'approved' else 'rejected' end,review_note=coalesce(p_note,''),reviewed_at=now(),reviewed_by=auth.uid() where id=t.id;
  return case when p_approve then 'approved' else 'rejected' end;
end $$;
revoke all on function hm_staff_private.punch(text),hm_staff_private.submit_task(uuid,text,text),hm_staff_private.review_task(uuid,boolean,text) from public,anon,authenticated;
grant execute on function hm_staff_private.punch(text),hm_staff_private.submit_task(uuid,text,text),hm_staff_private.review_task(uuid,boolean,text) to authenticated;

-- PostgREST entry points are invoker wrappers; privileged checks live in unexposed schema.
create function public.hm_staff_punch(p_action text) returns text language sql security invoker set search_path='' as $$ select hm_staff_private.punch(p_action) $$;
create function public.hm_staff_submit_task(p_id uuid,p_proof text,p_note text) returns text language sql security invoker set search_path='' as $$ select hm_staff_private.submit_task(p_id,p_proof,p_note) $$;
create function public.hm_staff_review_task(p_id uuid,p_approve boolean,p_note text) returns text language sql security invoker set search_path='' as $$ select hm_staff_private.review_task(p_id,p_approve,p_note) $$;
revoke execute on function public.hm_staff_punch(text),public.hm_staff_submit_task(uuid,text,text),public.hm_staff_review_task(uuid,boolean,text) from public,anon,authenticated;
grant execute on function public.hm_staff_punch(text),public.hm_staff_submit_task(uuid,text,text),public.hm_staff_review_task(uuid,boolean,text) to authenticated;
notify pgrst,'reload schema';
