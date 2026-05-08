-- 穿搭库家庭共享：同家庭成员可查看、编辑彼此的穿搭记录
-- 参照 010_garment_household_sharing.sql 的模式
-- 要求先执行 007_household_rls_no_recursion.sql（auth_shares_household_with 函数）

drop policy if exists "outfit_history_crud_own" on public.outfit_history;
drop policy if exists "outfit_history_select_household" on public.outfit_history;
drop policy if exists "outfit_history_insert_own" on public.outfit_history;
drop policy if exists "outfit_history_update_household" on public.outfit_history;
drop policy if exists "outfit_history_delete_household" on public.outfit_history;

create policy "outfit_history_select_household"
  on public.outfit_history
  for select
  to authenticated
  using (
    user_id = auth.uid()
    or public.auth_shares_household_with(user_id)
  );

create policy "outfit_history_insert_own"
  on public.outfit_history
  for insert
  to authenticated
  with check (user_id = auth.uid());

create policy "outfit_history_update_household"
  on public.outfit_history
  for update
  to authenticated
  using (
    user_id = auth.uid()
    or public.auth_shares_household_with(user_id)
  )
  with check (
    user_id = auth.uid()
    or public.auth_shares_household_with(user_id)
  );

create policy "outfit_history_delete_household"
  on public.outfit_history
  for delete
  to authenticated
  using (
    user_id = auth.uid()
    or public.auth_shares_household_with(user_id)
  );
