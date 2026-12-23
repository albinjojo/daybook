begin;
alter table public.accounts add column sort_position bigint not null default 2147483647;
with ranked as (
  select id, row_number() over(order by name,id) as position from public.accounts
) update public.accounts a set sort_position = r.position from ranked r where a.id=r.id;

create function public.daybook_overview(
  p_start_date date default null, p_end_date date default null,
  p_account_ids uuid[] default null
) returns jsonb language plpgsql stable security invoker set search_path = '' as $$
declare result jsonb;
begin
  if (p_start_date is null) <> (p_end_date is null)
     or p_end_date <= p_start_date then raise exception 'Choose a valid date range'; end if;
  select jsonb_build_object('received_paise',r::text,'spent_paise',s::text,
    'balance_paise',(r-s)::text) into result from (
    select coalesce(sum(t.amount_paise) filter(where t.type='received'),0) r,
           coalesce(sum(t.amount_paise) filter(where t.type='spent'),0) s
    from public.transactions t join public.accounts a on a.id=t.account_id
    where not a.is_archived and not t.is_deleted
      and (p_start_date is null or (t.transaction_date >= p_start_date and t.transaction_date < p_end_date))
      and (p_account_ids is null or a.id=any(p_account_ids))
  ) totals;
  return result;
end $$;

-- One atomic save. Stale lists fail without partially reordering accounts.
create function public.daybook_reorder_accounts(p_accounts jsonb)
returns void language plpgsql security invoker set search_path = '' as $$
declare item jsonb; position bigint := 0;
begin
  if jsonb_typeof(p_accounts) is distinct from 'array' then raise exception 'Invalid account order'; end if;
  perform id from public.accounts where not is_archived order by id for update;
  if jsonb_array_length(p_accounts) <> (select count(*) from public.accounts where not is_archived)
     or (select count(distinct value->>'id') from jsonb_array_elements(p_accounts)) <> jsonb_array_length(p_accounts)
     or exists (
       select 1 from jsonb_array_elements(p_accounts) j
       left join public.accounts a on a.id=(j->>'id')::uuid and not a.is_archived
       where a.id is null or a.version is distinct from (j->>'version')::integer
     ) then raise exception 'Accounts changed. Refresh and reorder again.'; end if;
  for item in select value from jsonb_array_elements(p_accounts) loop
    position := position + 1;
    update public.accounts set sort_position=position where id=(item->>'id')::uuid;
  end loop;
end $$;

revoke all on function public.daybook_overview(date,date,uuid[]) from public,anon,authenticated;
revoke all on function public.daybook_reorder_accounts(jsonb) from public,anon,authenticated;
grant execute on function public.daybook_overview(date,date,uuid[]),public.daybook_reorder_accounts(jsonb) to service_role;
do $$ begin
  if has_table_privilege('anon','public.accounts','SELECT') then
    grant execute on function public.daybook_overview(date,date,uuid[]) to anon;
  end if;
  if has_column_privilege('anon','public.accounts','name','UPDATE') then
    grant update(sort_position) on public.accounts to anon;
    grant execute on function public.daybook_reorder_accounts(jsonb) to anon;
  end if;
end $$;
notify pgrst, 'reload schema';
commit;
