-- FitGenie MVP A: profiles + garments + outfit_history
-- Run in Supabase SQL Editor or via supabase db push

-- Profiles (1:1 with auth.users)
create table if not exists public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  display_name text,
  updated_at timestamptz not null default now()
);

alter table public.profiles enable row level security;

create policy "profiles_select_own"
  on public.profiles for select
  using (auth.uid() = id);

create policy "profiles_insert_own"
  on public.profiles for insert
  with check (auth.uid() = id);

create policy "profiles_update_own"
  on public.profiles for update
  using (auth.uid() = id)
  with check (auth.uid() = id);

-- Garments
create table if not exists public.garments (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  name text not null default '未命名衣物',
  category text not null,
  type_detail text,
  size_label text,
  warmth double precision,
  seasons text[] default '{}',
  styles text[] default '{}',
  frequency text,
  wash_status text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists garments_user_id_idx on public.garments (user_id);
create index if not exists garments_category_idx on public.garments (user_id, category);

alter table public.garments enable row level security;

create policy "garments_crud_own"
  on public.garments for all
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

-- Outfit history (minimal, for 智能穿搭 page list)
create table if not exists public.outfit_history (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  title text not null default '穿搭记录',
  emoji text not null default '👔',
  note text,
  created_at timestamptz not null default now()
);

create index if not exists outfit_history_user_idx on public.outfit_history (user_id, created_at desc);

alter table public.outfit_history enable row level security;

create policy "outfit_history_crud_own"
  on public.outfit_history for all
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

-- New user -> profile row
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.profiles (id, display_name)
  values (
    new.id,
    coalesce(
      new.raw_user_meta_data->>'full_name',
      nullif(trim(split_part(coalesce(new.email, ''), '@', 1)), ''),
      '用户'
    )
  );
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- Storage bucket + policies: see migrations/002_garment_images_storage.sql
