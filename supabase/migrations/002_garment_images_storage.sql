-- Garment main photo path in Storage + private bucket policies

alter table public.garments
  add column if not exists image_path text;

comment on column public.garments.image_path is
  'Object path in bucket garment-images, e.g. {user_id}/{garment_id}.jpg';

-- Bucket (private: use signed URLs from the app). Create/update in Dashboard if this fails.
insert into storage.buckets (id, name, public)
values ('garment-images', 'garment-images', false)
on conflict (id) do update set public = excluded.public;

-- Paths are {auth.uid()}/{filename}
drop policy if exists "garment_images_select_own" on storage.objects;
drop policy if exists "garment_images_insert_own" on storage.objects;
drop policy if exists "garment_images_update_own" on storage.objects;
drop policy if exists "garment_images_delete_own" on storage.objects;

create policy "garment_images_select_own"
  on storage.objects for select
  to authenticated
  using (
    bucket_id = 'garment-images'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

create policy "garment_images_insert_own"
  on storage.objects for insert
  to authenticated
  with check (
    bucket_id = 'garment-images'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

create policy "garment_images_update_own"
  on storage.objects for update
  to authenticated
  using (
    bucket_id = 'garment-images'
    and (storage.foldername(name))[1] = auth.uid()::text
  )
  with check (
    bucket_id = 'garment-images'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

create policy "garment_images_delete_own"
  on storage.objects for delete
  to authenticated
  using (
    bucket_id = 'garment-images'
    and (storage.foldername(name))[1] = auth.uid()::text
  );
