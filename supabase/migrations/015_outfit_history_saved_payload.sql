-- Outfit history: saved-to-library flag, garment ids, meta, virtual try-on URL, reason.

alter table public.outfit_history
  add column if not exists is_saved boolean not null default false;

alter table public.outfit_history
  add column if not exists garment_ids uuid[] null;

alter table public.outfit_history
  add column if not exists outfit_meta jsonb null;

alter table public.outfit_history
  add column if not exists virtual_tryon_image_url text null;

alter table public.outfit_history
  add column if not exists reason text null;

create index if not exists outfit_history_user_saved_created_idx
  on public.outfit_history (user_id, is_saved, created_at desc)
  where is_saved = true;
