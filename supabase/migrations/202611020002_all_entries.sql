begin;
create function public.daybook_all_history(
  p_start_date date default null, p_end_date date default null,
  p_account_ids uuid[] default null, p_type text default null,
  p_search text default '', p_sort text default 'newest',
  p_limit integer default 50, p_offset integer default 0
) returns jsonb language plpgsql stable security invoker set search_path = '' as $$
declare result jsonb;
begin
  if (p_start_date is null) <> (p_end_date is null) or p_end_date <= p_start_date then
    raise exception 'Choose a valid date range'; end if;
  if p_type is not null and p_type not in ('received','spent') then raise exception 'Invalid type'; end if;
  if p_sort is null or p_sort not in ('newest','oldest','highest','lowest','vehicle') then raise exception 'Invalid sort'; end if;
  if length(coalesce(p_search,'')) > 200 then raise exception 'Search is too long'; end if;
  if p_limit is null or p_limit not between 1 and 100 or p_offset is null or p_offset < 0 then raise exception 'Invalid pagination'; end if;
  with active as materialized (
    select a.* from public.accounts a where not a.is_archived
      and (p_account_ids is null or a.id=any(p_account_ids))
  ), filtered as materialized (
    select t.*,a.name as account_name from public.transactions t join active a on a.id=t.account_id
    where not t.is_deleted
      and (p_start_date is null or (t.transaction_date>=p_start_date and t.transaction_date<p_end_date))
      and (coalesce(btrim(p_search),'')='' or strpos(lower(t.name),lower(btrim(p_search)))>0
        or strpos(lower(a.name),lower(btrim(p_search)))>0
        or strpos((t.amount_paise::numeric/100)::text,btrim(p_search))>0
        or exists(select 1 from jsonb_array_elements(t.custom_details) d
          where strpos(lower(d->>'label'),lower(btrim(p_search)))>0
             or strpos(lower(d->>'value'),lower(btrim(p_search)))>0))
  ), listed as materialized (
    select * from filtered where p_type is null or type=p_type
  ), ordered as (
    select *, row_number() over(order by
      case when p_sort='oldest' then transaction_date end asc,
      case when p_sort='highest' then amount_paise end desc,
      case when p_sort='lowest' then amount_paise end asc,
      case when p_sort='vehicle' then lower(account_name) end asc,
      transaction_date desc,created_at desc,id desc) as row_order
    from listed
  ), page as (
    select * from ordered order by row_order limit p_limit offset p_offset
  ), totals as (
    select count(*) n,coalesce(sum(amount_paise) filter(where type='received'),0) r,
      coalesce(sum(amount_paise) filter(where type='spent'),0) s from listed
  ), vehicles as (
    select a.id,a.name,a.sort_position,
      coalesce(sum(f.amount_paise) filter(where f.type='received'),0) r,
      coalesce(sum(f.amount_paise) filter(where f.type='spent'),0) s
    from active a left join filtered f on f.account_id=a.id
    group by a.id,a.name,a.sort_position
  ) select jsonb_build_object(
    'entries',coalesce((select jsonb_agg(to_jsonb(page)-'row_order' order by row_order) from page),'[]'::jsonb),
    'count',totals.n,'received_paise',totals.r::text,'spent_paise',totals.s::text,'balance_paise',(totals.r-totals.s)::text,
    'vehicles',coalesce((select jsonb_agg(jsonb_build_object('id',id,'name',name,
      'received_paise',r::text,'spent_paise',s::text,'balance_paise',(r-s)::text) order by sort_position,name,id) from vehicles),'[]'::jsonb)
  ) into result from totals;
  return result;
end $$;
revoke all on function public.daybook_all_history(date,date,uuid[],text,text,text,integer,integer) from public,anon,authenticated;
grant execute on function public.daybook_all_history(date,date,uuid[],text,text,text,integer,integer) to service_role;
do $$ begin
  if has_table_privilege('anon','public.transactions','SELECT') then
    grant execute on function public.daybook_all_history(date,date,uuid[],text,text,text,integer,integer) to anon;
  end if;
end $$;
notify pgrst,'reload schema';
commit;
