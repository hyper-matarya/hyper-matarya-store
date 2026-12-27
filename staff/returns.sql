-- Returns basket: shared pending queue, permanent history, manager-only completion.
create table public.hm_staff_return_companies (
 id uuid primary key default gen_random_uuid(),
 name text not null check (name = btrim(name) and char_length(name) between 1 and 80),
 created_by uuid not null default auth.uid(),
 created_at timestamptz not null default now()
);
create unique index hm_staff_return_companies_name_uq on public.hm_staff_return_companies (lower(name));
create table public.hm_staff_returns (
 id uuid primary key default gen_random_uuid(),
 company_id uuid not null references public.hm_staff_return_companies(id) on delete restrict,
 product text not null check (product = btrim(product) and char_length(product) between 1 and 150),
 quantity integer not null check (quantity > 0),
 reason text not null check (reason in ('تالف','منتهي الصلاحية (اكسباير)','مبيعاته قليلة','سبب آخر')),
 expiry_date date,
 note text not null default '' check (char_length(note) <= 300 and (reason <> 'سبب آخر' or length(btrim(note)) > 0)),
 author_id uuid not null default auth.uid(),
 created_at timestamptz not null default now(),
 returned_at timestamptz,
 returned_by uuid,
 check ((returned_at is null) = (returned_by is null))
);
create index hm_staff_returns_company_idx on public.hm_staff_returns(company_id);
create index hm_staff_returns_author_idx on public.hm_staff_returns(author_id);
create index hm_staff_returns_pending_idx on public.hm_staff_returns(created_at desc) where returned_at is null;
alter table public.hm_staff_return_companies enable row level security;
alter table public.hm_staff_returns enable row level security;
revoke all on public.hm_staff_return_companies,public.hm_staff_returns from public,anon,authenticated;
grant select on public.hm_staff_return_companies,public.hm_staff_returns to authenticated;
grant insert(name) on public.hm_staff_return_companies to authenticated;
grant insert(company_id,product,quantity,reason,expiry_date,note) on public.hm_staff_returns to authenticated;
grant update(returned_at) on public.hm_staff_returns to authenticated;
create policy hm_staff_return_companies_read on public.hm_staff_return_companies for select to authenticated using ((select hm_staff_private.active()));
create policy hm_staff_return_companies_add on public.hm_staff_return_companies for insert to authenticated with check ((select hm_staff_private.manager()) and created_by=(select auth.uid()));
create policy hm_staff_returns_read on public.hm_staff_returns for select to authenticated using ((select hm_staff_private.active()) and (returned_at is null or author_id=(select auth.uid()) or (select hm_staff_private.manager())));
create policy hm_staff_returns_add on public.hm_staff_returns for insert to authenticated with check ((select hm_staff_private.active()) and author_id=(select auth.uid()) and returned_at is null and returned_by is null);
create policy hm_staff_returns_complete on public.hm_staff_returns for update to authenticated using ((select hm_staff_private.manager()) and returned_at is null) with check ((select hm_staff_private.manager()) and returned_at is not null and returned_by=(select auth.uid()));
create function hm_staff_private.stamp_return_completion()
returns trigger language plpgsql security invoker set search_path = '' as $fn$
begin
 if old.returned_at is not null then raise exception 'Already returned'; end if;
 if not hm_staff_private.manager() then raise exception 'Manager permission required'; end if;
 new.returned_at := now();
 new.returned_by := auth.uid();
 return new;
end
$fn$;
revoke all on function hm_staff_private.stamp_return_completion() from public,anon,authenticated;
create trigger hm_staff_return_completion before update on public.hm_staff_returns for each row execute function hm_staff_private.stamp_return_completion();
