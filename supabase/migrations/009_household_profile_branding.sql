-- 家庭级：household 展示名 + 头像路径（Storage: household-media）
-- 个人级：profiles 扩展 身高/体重/编辑偏好/emoji/头像路径（Storage: profile-avatars）

-- ---------------------------------------------------------------------------
-- 1) Columns
-- ---------------------------------------------------------------------------
alter table public.household
  add column if not exists display_name text,
  add column if not exists avatar_path text;

comment on column public.household.display_name is '家庭展示名称（与 code 独立）';
comment on column public.household.avatar_path is 'bucket household-media 内对象路径，如 {household_id}/avatar.jpg';

alter table public.profiles
  add column if not exists height_cm text,
  add column if not exists weight_kg text,
  add column if not exists edit_permission text,
  add column if not exists avatar_emoji text,
  add column if not exists avatar_path text;

comment on column public.profiles.avatar_path is 'bucket profile-avatars 内对象路径，如 {user_id}/avatar.jpg';

-- ---------------------------------------------------------------------------
-- 2) Storage buckets
-- ---------------------------------------------------------------------------
insert into storage.buckets (id, name, public)
values ('household-media', 'household-media', false)
on conflict (id) do update set public = excluded.public;

insert into storage.buckets (id, name, public)
values ('profile-avatars', 'profile-avatars', false)
on conflict (id) do update set public = excluded.public;

-- profile-avatars: 首段 = auth.uid()
drop policy if exists "profile_avatars_select_own" on storage.objects;
drop policy if exists "profile_avatars_insert_own" on storage.objects;
drop policy if exists "profile_avatars_update_own" on storage.objects;
drop policy if exists "profile_avatars_delete_own" on storage.objects;

create policy "profile_avatars_select_own"
  on storage.objects for select
  to authenticated
  using (
    bucket_id = 'profile-avatars'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

create policy "profile_avatars_insert_own"
  on storage.objects for insert
  to authenticated
  with check (
    bucket_id = 'profile-avatars'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

create policy "profile_avatars_update_own"
  on storage.objects for update
  to authenticated
  using (
    bucket_id = 'profile-avatars'
    and (storage.foldername(name))[1] = auth.uid()::text
  )
  with check (
    bucket_id = 'profile-avatars'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

create policy "profile_avatars_delete_own"
  on storage.objects for delete
  to authenticated
  using (
    bucket_id = 'profile-avatars'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

-- household-media: 路径 {household_id}/filename
drop policy if exists "household_media_select_member" on storage.objects;
drop policy if exists "household_media_insert_admin" on storage.objects;
drop policy if exists "household_media_update_admin" on storage.objects;
drop policy if exists "household_media_delete_admin" on storage.objects;

create policy "household_media_select_member"
  on storage.objects for select
  to authenticated
  using (
    bucket_id = 'household-media'
    and exists (
      select 1
      from public.household_member hm
      where hm.household_id::text = (storage.foldername(name))[1]
        and hm.user_id = auth.uid()
    )
  );

create policy "household_media_insert_admin"
  on storage.objects for insert
  to authenticated
  with check (
    bucket_id = 'household-media'
    and exists (
      select 1
      from public.household_member hm
      where hm.household_id::text = (storage.foldername(name))[1]
        and hm.user_id = auth.uid()
        and hm.role = 'admin'
    )
  );

create policy "household_media_update_admin"
  on storage.objects for update
  to authenticated
  using (
    bucket_id = 'household-media'
    and exists (
      select 1
      from public.household_member hm
      where hm.household_id::text = (storage.foldername(name))[1]
        and hm.user_id = auth.uid()
        and hm.role = 'admin'
    )
  )
  with check (
    bucket_id = 'household-media'
    and exists (
      select 1
      from public.household_member hm
      where hm.household_id::text = (storage.foldername(name))[1]
        and hm.user_id = auth.uid()
        and hm.role = 'admin'
    )
  );

create policy "household_media_delete_admin"
  on storage.objects for delete
  to authenticated
  using (
    bucket_id = 'household-media'
    and exists (
      select 1
      from public.household_member hm
      where hm.household_id::text = (storage.foldername(name))[1]
        and hm.user_id = auth.uid()
        and hm.role = 'admin'
    )
  );

-- ---------------------------------------------------------------------------
-- 3) RPC：仅家庭管理员可更新展示名/头像路径
--     p_set_avatar: false 时只改 [display_name]，不碰 [avatar_path]。
-- ---------------------------------------------------------------------------
create or replace function public.update_household_branding(
  p_display_name text,
  p_avatar_path text,
  p_set_avatar boolean default false
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_hid uuid;
  v_is_admin boolean;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = 'P0001';
  end if;
  select hm.household_id, (hm.role = 'admin')
    into v_hid, v_is_admin
  from public.household_member hm
  where hm.user_id = v_uid
  limit 1;
  if v_hid is null then
    raise exception 'not_in_household' using errcode = 'P0001';
  end if;
  if not v_is_admin then
    raise exception 'not_household_admin' using errcode = 'P0001';
  end if;
  if p_set_avatar then
    update public.household
    set
      display_name = nullif(trim(p_display_name), ''),
      avatar_path = nullif(nullif(trim(p_avatar_path), ''), 'null')
    where id = v_hid;
  else
    update public.household
    set display_name = nullif(trim(p_display_name), '')
    where id = v_hid;
  end if;
end;
$$;

grant execute on function public.update_household_branding(text, text, boolean) to authenticated;
