begin;
create sequence public.daybook_bill_numbers;
create table public.bills (
 id uuid primary key,
 number text not null unique,
 data jsonb not null,
 finalized boolean not null default false,
 source_id uuid references public.bills(id),
 version integer not null default 1,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
alter table public.bills enable row level security;

create function public.daybook_validate_bill() returns trigger language plpgsql set search_path='' as $$
declare i jsonb; total numeric:=0; k text;
begin
 if tg_op='UPDATE' then
   if old.finalized then raise exception 'Finalized bills cannot change. Create a revision instead.'; end if;
   if new.id<>old.id or new.number<>old.number or new.source_id is distinct from old.source_id or new.data->>'type'<>old.data->>'type' then raise exception 'Bill identity cannot change'; end if;
   new.version:=old.version+1; new.created_at:=old.created_at;
 else
   new.number:=(case when new.data->>'type'='voucher' then 'PV-' else 'EST-' end)||lpad(nextval('public.daybook_bill_numbers')::text,6,'0');
   new.version:=1; new.created_at:=now();
 end if;
 new.updated_at:=now();
 if jsonb_typeof(new.data)<>'object' or octet_length(new.data::text)>2000000 then raise exception 'Bill is too large or invalid'; end if;
 if not(new.data ?& array['type','date','customer','phone','address','purpose','notes','advance','paid','payment_mode','reference','items','brand','proprietor','brand_phone','template']) then raise exception 'Bill fields are missing'; end if;
 if new.data->>'type' not in ('estimate','voucher') or new.data->>'template'<>'1' then raise exception 'Invalid bill type or template'; end if;
 foreach k in array array['date','customer','phone','address','purpose','notes','payment_mode','reference','brand','proprietor','brand_phone'] loop
   if jsonb_typeof(new.data->k)<>'string' then raise exception 'Invalid bill text'; end if;
 end loop;
 if (new.data->>'date') !~ '^\d{4}-\d{2}-\d{2}$' or to_char((new.data->>'date')::date,'YYYY-MM-DD')<>new.data->>'date' then raise exception 'Invalid date'; end if;
 if length(new.data->>'customer')>160 or length(new.data->>'phone')>80 or length(new.data->>'address')>800 or length(new.data->>'purpose')>300 or length(new.data->>'notes')>2000 or length(new.data->>'reference')>160 or length(new.data->>'brand')>100 or length(new.data->>'brand_phone')>100 or length(new.data->>'proprietor')>100 then raise exception 'Bill text is too long'; end if;
 if new.data->>'payment_mode' not in ('Cash','UPI','Bank Transfer','Cheque') then raise exception 'Invalid payment mode'; end if;
 if jsonb_typeof(new.data->'items')<>'array' then raise exception 'Invalid items'; end if;
 for i in select value from jsonb_array_elements(new.data->'items') loop
   if not (i ?& array['description','amount','balance']) or jsonb_typeof(i->'description')<>'string' or length(btrim(i->>'description')) not between 1 and 2000 then raise exception 'Check item descriptions'; end if;
   foreach k in array array['amount','balance'] loop
     if jsonb_typeof(i->k)<>'number' or (i->>k)!~ '^\d+$' or (i->>k)::numeric>99999999999 then raise exception 'Invalid item amount'; end if;
   end loop;
   total:=total+(i->>'amount')::numeric;
   if (i->>'balance')::numeric <> (case when new.data->>'type'='estimate' then total else 0 end) then raise exception 'Invalid running balance'; end if;
 end loop;
 foreach k in array array['advance','paid'] loop
   if jsonb_typeof(new.data->k)<>'number' or (new.data->>k)!~ '^\d+$' then raise exception 'Invalid payment amount'; end if;
 end loop;
 if total>999999999999 or (new.data->>'advance')::numeric+(new.data->>'paid')::numeric>total then raise exception 'Advance and amount paid cannot exceed the total'; end if;
 if (new.data->>'paid')::numeric <> (case when new.data->>'type'='voucher' then total-(new.data->>'advance')::numeric else 0 end) then raise exception 'Invalid remaining payment'; end if;
 if new.finalized and (length(btrim(new.data->>'customer'))=0 or length(btrim(new.data->>'purpose'))=0 or total<=0) then raise exception 'Add a name, purpose and at least one item with an amount'; end if;
 return new;
end $$;
create trigger bills_validate before insert or update on public.bills for each row execute function public.daybook_validate_bill();
create index bills_date_idx on public.bills ((data->>'date') desc,created_at desc,id);

create function public.daybook_save_bill(p_id uuid,p_data jsonb,p_version integer default 0,p_finalize boolean default false,p_source uuid default null)
returns jsonb language plpgsql security invoker set search_path='' as $$
declare b public.bills;
begin
 if p_id is null or p_version is null or p_finalize is null then raise exception 'Invalid save request'; end if;
 -- Serializes retries and concurrent editors, including first-time inserts.
 perform pg_advisory_xact_lock(hashtextextended(p_id::text,0));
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
create function public.daybook_list_bills(p_search text default '',p_type text default null,p_from date default null,p_until date default null,p_offset integer default 0)
returns jsonb language plpgsql stable security invoker set search_path='' as $$
declare result jsonb;
begin
 if p_offset is null or p_offset<0 or length(p_search)>200 or (p_type is not null and p_type not in ('estimate','voucher')) then raise exception 'Invalid filters'; end if;
 select coalesce(jsonb_agg(to_jsonb(b) order by b.data->>'date' desc,b.created_at desc,b.id),'[]'::jsonb) into result from (
   select * from public.bills where (p_type is null or data->>'type'=p_type)
   and (p_from is null or (data->>'date')::date>=p_from) and (p_until is null or (data->>'date')::date<p_until)
   and (coalesce(btrim(p_search),'')='' or strpos(lower(number||' '||(data->>'customer')||' '||(data->>'purpose')),lower(btrim(p_search)))>0)
   order by data->>'date' desc,created_at desc,id limit 30 offset p_offset
 ) b;
 return result;
end $$;
revoke all on public.bills from anon,authenticated;
revoke all on sequence public.daybook_bill_numbers from anon,authenticated;
revoke all on function public.daybook_save_bill(uuid,jsonb,integer,boolean,uuid),public.daybook_list_bills(text,text,date,date,integer) from public,anon,authenticated;
grant all on public.bills to service_role;
grant usage,select on sequence public.daybook_bill_numbers to service_role;
grant execute on function public.daybook_save_bill(uuid,jsonb,integer,boolean,uuid),public.daybook_list_bills(text,text,date,date,integer) to service_role;
-- Retain the existing explicitly requested no-login access model.
do $$ begin
 if has_column_privilege('anon','public.transactions','name','INSERT') then
   grant select,insert,update on public.bills to anon;
   grant usage on sequence public.daybook_bill_numbers to anon;
   grant execute on function public.daybook_save_bill(uuid,jsonb,integer,boolean,uuid),public.daybook_list_bills(text,text,date,date,integer) to anon;
   create policy bills_read on public.bills for select to anon using(true);
   create policy bills_insert on public.bills for insert to anon with check(true);
   create policy bills_update on public.bills for update to anon using(not finalized) with check(true);
 end if;
end $$;
notify pgrst,'reload schema';
commit;
