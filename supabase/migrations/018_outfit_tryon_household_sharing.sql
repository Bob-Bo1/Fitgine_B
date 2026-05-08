-- outfit-tryon 存储桶家庭共享：同家庭成员可查看、编辑彼此的试穿图
-- 要求先执行 007_household_rls_no_recursion.sql（auth_shares_household_with 函数）

-- 复用 garment_image_path_allows_access 的逻辑，适配 outfit-tryon
create or replace function public.outfit_tryon_path_allows_access(p_name text)
returns boolean
language plpgsql
stable
security invoker
set search_path = public, storage
as $$
declare
  first text;
  owner_id uuid;
begin
  first := (storage.foldername(p_name))[1];
  if first is null or first = '' then
    return false;
  end if;
  if first = auth.uid()::text then
    return true;
  end if;
  begin
    owner_id := first::uuid;
  exception
    when invalid_text_representation then
      return false;
  end;
  return public.auth_shares_household_with(owner_id);
end;
$$;

revoke all on function public.outfit_tryon_path_allows_access(text) from PUBLIC;
grant execute on function public.outfit_tryon_path_allows_access(text) to authenticated;
grant execute on function public.outfit_tryon_path_allows_access(text) to service_role;

drop policy if exists "outfit_tryon_select_own" on storage.objects;
drop policy if exists "outfit_tryon_insert_own" on storage.objects;
drop policy if exists "outfit_tryon_update_own" on storage.objects;
drop policy if exists "outfit_tryon_delete_own" on storage.objects;
drop policy if exists "outfit_tryon_select_household" on storage.objects;
drop policy if exists "outfit_tryon_update_household" on storage.objects;
drop policy if exists "outfit_tryon_delete_household" on storage.objects;

create policy "outfit_tryon_select_household"
  on storage.objects
  for select
  to authenticated
  using (
    bucket_id = 'outfit-tryon'
    and public.outfit_tryon_path_allows_access(name)
  );

create policy "outfit_tryon_insert_own"
  on storage.objects
  for insert
  to authenticated
  with check (
    bucket_id = 'outfit-tryon'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

create policy "outfit_tryon_update_household"
  on storage.objects
  for update
  to authenticated
  using (
    bucket_id = 'outfit-tryon'
    and public.outfit_tryon_path_allows_access(name)
  )
  with check (
    bucket_id = 'outfit-tryon'
    and public.outfit_tryon_path_allows_access(name)
  );

create policy "outfit_tryon_delete_household"
  on storage.objects
  for delete
  to authenticated
  using (
    bucket_id = 'outfit-tryon'
    and public.outfit_tryon_path_allows_access(name)
  );
