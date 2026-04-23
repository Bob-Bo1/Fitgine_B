-- Household (家庭) + members; RPC create/join; RLS.
-- 若线上已存在同名的 public.household 且结构不同，请先备份并在 SQL 中改列/约束后再执行。

-- ---------------------------------------------------------------------------
-- 1) Tables
-- ---------------------------------------------------------------------------

create table if not exists public.household (
  id uuid primary key default gen_random_uuid(),
  code text not null,
  created_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now()
);

alter table public.household
  add column if not exists code text,
  add column if not exists created_by uuid,
  add column if not exists created_at timestamptz default now() not null;

-- 约束与唯一：在列齐全后补（对已有表也尽量幂等）
do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conname = 'household_code_4d_chk'
  ) then
    alter table public.household
      add constraint household_code_4d_chk
      check (code ~ '^[0-9]{4}$');
  end if;
exception
  when others then
    null;
end;
$$;

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conname = 'household_code_key'
  ) then
    alter table public.household
      add constraint household_code_key unique (code);
  end if;
exception
  when duplicate_object then
    null;
end;
$$;

create index if not exists household_code_idx on public.household (code);

create table if not exists public.household_member (
  id uuid primary key default gen_random_uuid(),
  household_id uuid not null references public.household (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  role text not null default 'member',
  joined_at timestamptz not null default now(),
  constraint household_member_role_chk check (role in ('admin', 'member')),
  constraint household_member_user_unique unique (user_id),
  constraint household_member_household_user_unique unique (household_id, user_id)
);

create index if not exists household_member_household_id_idx
  on public.household_member (household_id);
create index if not exists household_member_user_id_idx
  on public.household_member (user_id);

-- ---------------------------------------------------------------------------
-- 2) RLS
-- ---------------------------------------------------------------------------

alter table public.household enable row level security;
alter table public.household_member enable row level security;

drop policy if exists "household_select_member" on public.household;
create policy "household_select_member"
  on public.household
  for select
  to authenticated
  using (
    exists (
      select 1
      from public.household_member hm
      where hm.household_id = household.id
        and hm.user_id = auth.uid()
    )
  );

-- 禁止客户端直写 household，仅 RPC（security definer）写入
drop policy if exists "household_no_insert" on public.household;
create policy "household_no_insert"
  on public.household
  for insert
  to authenticated
  with check (false);

drop policy if exists "household_no_update" on public.household;
create policy "household_no_update"
  on public.household
  for update
  to authenticated
  using (false);

drop policy if exists "household_no_delete" on public.household;
create policy "household_no_delete"
  on public.household
  for delete
  to authenticated
  using (false);

drop policy if exists "household_member_select_same" on public.household_member;
create policy "household_member_select_same"
  on public.household_member
  for select
  to authenticated
  using (
    exists (
      select 1
      from public.household_member hm
      where hm.household_id = household_member.household_id
        and hm.user_id = auth.uid()
    )
  );

drop policy if exists "household_member_no_insert" on public.household_member;
create policy "household_member_no_insert"
  on public.household_member
  for insert
  to authenticated
  with check (false);

drop policy if exists "household_member_no_update" on public.household_member;
create policy "household_member_no_update"
  on public.household_member
  for update
  to authenticated
  using (false);

drop policy if exists "household_member_no_delete" on public.household_member;
create policy "household_member_no_delete"
  on public.household_member
  for delete
  to authenticated
  using (false);

-- 同家庭成员可读取彼此 profiles（展示姓名）
drop policy if exists "profiles_select_household_peers" on public.profiles;
create policy "profiles_select_household_peers"
  on public.profiles
  for select
  to authenticated
  using (
    exists (
      select 1
      from public.household_member me
      inner join public.household_member peer
        on me.household_id = peer.household_id
      where me.user_id = auth.uid()
        and peer.user_id = profiles.id
    )
  );

-- ---------------------------------------------------------------------------
-- 3) RPC: create_household / join_household
-- ---------------------------------------------------------------------------

create or replace function public.create_household(p_code text)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_hid uuid;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = 'P0001';
  end if;
  if p_code is null or p_code !~ '^[0-9]{4}$' then
    raise exception 'invalid_code' using errcode = 'P0001';
  end if;
  if exists (select 1 from public.household_member where user_id = v_uid) then
    raise exception 'already_in_household' using errcode = 'P0001';
  end if;
  if exists (select 1 from public.household where code = p_code) then
    raise exception 'code_taken' using errcode = 'P0001';
  end if;
  -- 显式 uuid，避免部分库中 household.id 无 default 时 insert 报 id is null
  v_hid := gen_random_uuid();
  insert into public.household (id, code, created_by)
  values (v_hid, p_code, v_uid);
  insert into public.household_member (id, household_id, user_id, role)
  values (gen_random_uuid(), v_hid, v_uid, 'admin');
  return v_hid;
end;
$$;

create or replace function public.join_household(p_code text)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_hid uuid;
  v_current uuid;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = 'P0001';
  end if;
  if p_code is null or p_code !~ '^[0-9]{4}$' then
    raise exception 'invalid_code' using errcode = 'P0001';
  end if;
  select h.id into v_hid from public.household h where h.code = p_code;
  if v_hid is null then
    raise exception 'code_not_found' using errcode = 'P0001';
  end if;
  select household_id into v_current
  from public.household_member
  where user_id = v_uid
  limit 1;
  if v_current is not null then
    if v_current = v_hid then
      return v_hid;
    end if;
    raise exception 'already_in_another_household' using errcode = 'P0001';
  end if;
  insert into public.household_member (id, household_id, user_id, role)
  values (gen_random_uuid(), v_hid, v_uid, 'member');
  return v_hid;
end;
$$;

grant execute on function public.create_household(text) to authenticated;
grant execute on function public.join_household(text) to authenticated;
