-- Revoke demo access without deleting records.
begin;
drop policy if exists daybook_demo_read on public.accounts;
drop policy if exists daybook_demo_add on public.accounts;
drop policy if exists daybook_demo_edit on public.accounts;
drop policy if exists daybook_demo_read on public.transactions;
drop policy if exists daybook_demo_add on public.transactions;
drop policy if exists daybook_demo_edit on public.transactions;
revoke all on public.accounts, public.transactions from anon;
revoke insert (id,name,icon,is_archived), update (name,icon,is_archived) on public.accounts from anon;
revoke insert (id,account_id,type,amount_paise,name,transaction_date,custom_details),
  update (type,amount_paise,name,transaction_date,custom_details,is_deleted) on public.transactions from anon;
revoke all on function public.daybook_valid_details(jsonb),
  public.daybook_filtered_transactions(uuid,date,date,text,text),
  public.daybook_history(uuid,date,date,text,text,integer,integer) from anon;
notify pgrst, 'reload schema';
revoke update(sort_position) on public.accounts from anon;
revoke execute on function public.daybook_overview(date,date,uuid[]), public.daybook_reorder_accounts(jsonb) from anon;
revoke execute on function public.daybook_all_history(date,date,uuid[],text,text,text,integer,integer) from anon;
do $$ begin
 if to_regclass('public.bills') is not null then
   revoke all on public.bills from anon;
   revoke all on sequence public.daybook_bill_numbers from anon;
   revoke execute on function public.daybook_save_bill(uuid,jsonb,integer,boolean,uuid),public.daybook_list_bills(text,text,date,date,integer) from anon;
   drop policy if exists bills_read on public.bills;
   drop policy if exists bills_insert on public.bills;
   drop policy if exists bills_update on public.bills;
 end if;
end $$;
do $$ begin
 if to_regclass('public.bill_deletions') is not null then
 revoke all on public.bill_deletions from anon;
 revoke execute on function public.daybook_delete_bill(uuid,integer) from anon;
 end if;
end $$;
commit;
