begin;
-- Keep original documents intact, including links from revisions.
create table public.bill_deletions (
 bill_id uuid primary key references public.bills(id),
 deleted_at timestamptz not null default now()
);
alter table public.bill_deletions enable row level security;
create policy bill_deletions_read on public.bill_deletions for select to anon using(true);
create policy bill_deletions_add on public.bill_deletions for insert to anon with check(true);
create function public.daybook_delete_bill(p_id uuid,p_version integer)
returns void language plpgsql security invoker set search_path='' as $$
declare current_version integer;
begin
 perform pg_advisory_xact_lock(hashtextextended(p_id::text,0));
 if exists(select 1 from public.bill_deletions where bill_id=p_id) then return; end if;
 select version into current_version from public.bills where id=p_id;
 if current_version is null or p_version is distinct from current_version then
   raise exception 'This bill changed. Refresh before deleting.';
 end if;
 insert into public.bill_deletions(bill_id) values(p_id);
end $$;
revoke all on public.bill_deletions from public,anon,authenticated;
revoke all on function public.daybook_delete_bill(uuid,integer) from public,anon,authenticated;
grant all on public.bill_deletions to service_role;
grant execute on function public.daybook_delete_bill(uuid,integer) to service_role;
do $$ begin
 if has_table_privilege('anon','public.bills','INSERT') then
   grant select,insert on public.bill_deletions to anon;
   grant execute on function public.daybook_delete_bill(uuid,integer) to anon;
 end if;
end $$;
create or replace function public.daybook_save_bill(p_id uuid,p_data jsonb,p_version integer default 0,p_finalize boolean default false,p_source uuid default null)
returns jsonb language plpgsql security invoker set search_path='' as $$
declare b public.bills;
begin
 if p_id is null or p_version is null or p_finalize is null then raise exception 'Invalid save request'; end if;
 -- Serializes retries and concurrent editors, including first-time inserts.
 perform pg_advisory_xact_lock(hashtextextended(p_id::text,0));
 if exists(select 1 from public.bill_deletions where bill_id=p_id) then raise exception 'This bill has been deleted.'; end if;
 select * into b from public.bills where id=p_id;
 if found then
   if b.data=p_data and b.finalized=p_finalize and b.source_id is not distinct from p_source then return to_jsonb(b); end if;
   if b.version<>p_version then raise exception 'This bill changed on another device. Reopen it before editing.'; end if;
   update public.bills set data=p_data,finalized=p_finalize where id=p_id and version=p_version returning * into b;
   if not found then raise exception 'This bill changed. Reopen it before editing.'; end if;
 else
   if p_version<>0 then raise exception 'Bill not found'; end if;
   insert into public.bills(id,number,data,finalized,source_id) values(p_id,'pending',p_data,p_finalize,p_source) returning * into b;
 end if;
 return to_jsonb(b);
end $$;
create or replace function public.daybook_list_bills(p_search text default '',p_type text default null,p_from date default null,p_until date default null,p_offset integer default 0)
returns jsonb language plpgsql stable security invoker set search_path='' as $$
declare result jsonb;
begin
 if p_offset is null or p_offset<0 or length(p_search)>200 or (p_type is not null and p_type not in ('estimate','voucher')) then raise exception 'Invalid filters'; end if;
 select coalesce(jsonb_agg(to_jsonb(b) order by b.data->>'date' desc,b.created_at desc,b.id),'[]'::jsonb) into result from (
   select * from public.bills where not exists(select 1 from public.bill_deletions d where d.bill_id=bills.id) and (p_type is null or data->>'type'=p_type)
   and (p_from is null or (data->>'date')::date>=p_from) and (p_until is null or (data->>'date')::date<p_until)
   and (coalesce(btrim(p_search),'')='' or strpos(lower(number||' '||(data->>'customer')||' '||(data->>'purpose')),lower(btrim(p_search)))>0)
   order by data->>'date' desc,created_at desc,id limit 30 offset p_offset
 ) b;
 return result;
end $$;
notify pgrst,'reload schema';
commit;
