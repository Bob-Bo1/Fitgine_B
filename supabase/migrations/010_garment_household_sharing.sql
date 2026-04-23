-- Household: same-household members can read/update/delete each other's garments.
-- Relies on public.auth_shares_household_with(uuid) from 007.
-- Path layout for garment-images unchanged: first folder = uploader/owner user_id.

-- ---------------------------------------------------------------------------
-- public.garments: replace single-owner policy
-- ---------------------------------------------------------------------------

drop policy if exists "garments_crud_own" on public.garments;
-- Idempotent: allow re-run if a previous attempt partially applied.
drop policy if exists "garments_select_household" on public.garments;
drop policy if exists "garments_insert_own" on public.garments;
drop policy if exists "garments_update_household" on public.garments;
drop policy if exists "garments_delete_household" on public.garments;

create policy "garments_select_household"
  on public.garments
  for select
  to authenticated
  using (
    user_id = auth.uid()
    or public.auth_shares_household_with(user_id)
  );

create policy "garments_insert_own"
  on public.garments
  for insert
  to authenticated
  with check (user_id = auth.uid());

create policy "garments_update_household"
  on public.garments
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

create policy "garments_delete_household"
  on public.garments
  for delete
  to authenticated
  using (
    user_id = auth.uid()
    or public.auth_shares_household_with(user_id)
  );

-- Prevent reassigning a garment to another user via UPDATE.
create or replace function public.garments_preserve_user_id()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if new.user_id is distinct from old.user_id then
    raise exception 'garments.user_id cannot be changed' using errcode = 'P0001';
  end if;
  return new;
end;
$$;

drop trigger if exists garments_preserve_user_id on public.garments;
create trigger garments_preserve_user_id
  before update of user_id
  on public.garments
  for each row
  execute function public.garments_preserve_user_id();

-- ---------------------------------------------------------------------------
-- storage.objects: garment-images, same family can access peers' object paths
-- ---------------------------------------------------------------------------

create or replace function public.garment_image_path_allows_access(p_name text)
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

revoke all on function public.garment_image_path_allows_access(text) from PUBLIC;
grant execute on function public.garment_image_path_allows_access(text) to authenticated;
grant execute on function public.garment_image_path_allows_access(text) to service_role;

drop policy if exists "garment_images_select_own" on storage.objects;
drop policy if exists "garment_images_insert_own" on storage.objects;
drop policy if exists "garment_images_update_own" on storage.objects;
drop policy if exists "garment_images_delete_own" on storage.objects;

create policy "garment_images_select_own"
  on storage.objects
  for select
  to authenticated
  using (
    bucket_id = 'garment-images'
    and public.garment_image_path_allows_access(name)
  );

create policy "garment_images_insert_own"
  on storage.objects
  for insert
  to authenticated
  with check (
    bucket_id = 'garment-images'
    and public.garment_image_path_allows_access(name)
  );

create policy "garment_images_update_own"
  on storage.objects
  for update
  to authenticated
  using (
    bucket_id = 'garment-images'
    and public.garment_image_path_allows_access(name)
  )
  with check (
    bucket_id = 'garment-images'
    and public.garment_image_path_allows_access(name)
  );

create policy "garment_images_delete_own"
  on storage.objects
  for delete
  to authenticated
  using (
    bucket_id = 'garment-images'
    and public.garment_image_path_allows_access(name)
  );
