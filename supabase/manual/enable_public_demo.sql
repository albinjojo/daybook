-- OPTIONAL: deliberately public, unauthenticated DEMO access.
-- Anyone with the project URL + publishable key can read, add and edit ALL data.
-- This is not private local storage. Use only disposable test records.
-- Do not run this against real financial records.
begin;
grant usage on schema public to anon;
grant select on public.accounts, public.transactions to anon;
grant insert (id,name,icon,is_archived) on public.accounts to anon;
grant update (name,icon,is_archived) on public.accounts to anon;
grant insert (id,account_id,type,amount_paise,name,transaction_date,custom_details)
  on public.transactions to anon;
grant update (type,amount_paise,name,transaction_date,custom_details,is_deleted)
  on public.transactions to anon;
create policy daybook_demo_read on public.accounts for select to anon using (true);
create policy daybook_demo_add on public.accounts for insert to anon with check (true);
create policy daybook_demo_edit on public.accounts for update to anon using (true) with check (true);
create policy daybook_demo_read on public.transactions for select to anon using (true);
create policy daybook_demo_add on public.transactions for insert to anon with check (true);
create policy daybook_demo_edit on public.transactions for update to anon using (true) with check (true);
grant execute on function public.daybook_valid_details(jsonb),
  public.daybook_filtered_transactions(uuid,date,date,text,text),
  public.daybook_history(uuid,date,date,text,text,integer,integer) to anon;
notify pgrst, 'reload schema';
grant update(sort_position) on public.accounts to anon;
grant execute on function public.daybook_overview(date,date,uuid[]), public.daybook_reorder_accounts(jsonb) to anon;
grant execute on function public.daybook_all_history(date,date,uuid[],text,text,text,integer,integer) to anon;
do $$ begin
 if to_regclass('public.bills') is not null then
   grant select,insert,update on public.bills to anon;
   grant usage on sequence public.daybook_bill_numbers to anon;
   grant execute on function public.daybook_save_bill(uuid,jsonb,integer,boolean,uuid),public.daybook_list_bills(text,text,date,date,integer) to anon;
   drop policy if exists bills_read on public.bills;
   drop policy if exists bills_insert on public.bills;
   drop policy if exists bills_update on public.bills;
   create policy bills_read on public.bills for select to anon using(true);
   create policy bills_insert on public.bills for insert to anon with check(true);
   create policy bills_update on public.bills for update to anon using(not finalized) with check(true);
 end if;
end $$;
do $$ begin
 if to_regclass('public.bill_deletions') is not null then
 grant select,insert on public.bill_deletions to anon;
 grant execute on function public.daybook_delete_bill(uuid,integer) to anon;
 end if;
end $$;
commit;
