-- 修复真机/部分环境：insert 时 id 为 null（表已存在但 id 无 default 时 006 的 create table 不会重跑）
-- 1) 补齐列默认值  2) RPC 内显式写入 uuid，不依赖列 default

alter table public.household
  alter column id set default gen_random_uuid();

alter table public.household_member
  alter column id set default gen_random_uuid();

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
