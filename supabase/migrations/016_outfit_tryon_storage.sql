-- Virtual try-on image in private Storage (not only external Coze URL).

alter table public.outfit_history
  add column if not exists virtual_tryon_storage_path text null;

comment on column public.outfit_history.virtual_tryon_storage_path is
  'Object path in bucket outfit-tryon, e.g. {user_id}/{outfit_history_id}/virtual_tryon.jpg';

insert into storage.buckets (id, name, public)
values ('outfit-tryon', 'outfit-tryon', false)
on conflict (id) do update set public = excluded.public;

drop policy if exists "outfit_tryon_select_own" on storage.objects;
drop policy if exists "outfit_tryon_insert_own" on storage.objects;
drop policy if exists "outfit_tryon_update_own" on storage.objects;
drop policy if exists "outfit_tryon_delete_own" on storage.objects;

create policy "outfit_tryon_select_own"
  on storage.objects for select
  to authenticated
  using (
    bucket_id = 'outfit-tryon'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

create policy "outfit_tryon_insert_own"
  on storage.objects for insert
  to authenticated
  with check (
    bucket_id = 'outfit-tryon'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

create policy "outfit_tryon_update_own"
  on storage.objects for update
  to authenticated
  using (
    bucket_id = 'outfit-tryon'
    and (storage.foldername(name))[1] = auth.uid()::text
  )
  with check (
    bucket_id = 'outfit-tryon'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

create policy "outfit_tryon_delete_own"
  on storage.objects for delete
  to authenticated
  using (
    bucket_id = 'outfit-tryon'
    and (storage.foldername(name))[1] = auth.uid()::text
  );
