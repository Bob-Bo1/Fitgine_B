-- 衣物「类型」多选 + 「关键属性」多选；按家庭的可编辑目录
-- 老分类「鞋」归一为「鞋子」

alter table public.garments
  add column if not exists garment_type_tags text[] not null default '{}';

alter table public.garments
  add column if not exists key_attributes text[] not null default '{}';

comment on column public.garments.garment_type_tags is
  '衣物类型多选，替代原 type_detail 的展示主来源';
comment on column public.garments.key_attributes is
  '关键属性多选，与 color/material 平级';

update public.garments
set category = '鞋子'
where category = '鞋';

create table if not exists public.garment_taxonomy (
  household_id uuid primary key references public.household (id) on delete cascade,
  data jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);

comment on table public.garment_taxonomy is
  '每个家庭：分类 -> { types, key_attributes } 候选项，供 App/Coze/万象';
comment on column public.garment_taxonomy.data is
  'JSON：键为六大类名，值 {"types":[], "key_attributes":[]}';

create index if not exists garment_taxonomy_updated_at_idx
  on public.garment_taxonomy (updated_at desc);

alter table public.garment_taxonomy enable row level security;

drop policy if exists "garment_taxonomy_select_household" on public.garment_taxonomy;
create policy "garment_taxonomy_select_household"
  on public.garment_taxonomy
  for select
  to authenticated
  using (
    exists (
      select 1
      from public.household_member hm
      where hm.household_id = garment_taxonomy.household_id
        and hm.user_id = (select auth.uid())
    )
  );

drop policy if exists "garment_taxonomy_insert_household" on public.garment_taxonomy;
create policy "garment_taxonomy_insert_household"
  on public.garment_taxonomy
  for insert
  to authenticated
  with check (
    exists (
      select 1
      from public.household_member hm
      where hm.household_id = garment_taxonomy.household_id
        and hm.user_id = (select auth.uid())
    )
  );

drop policy if exists "garment_taxonomy_update_household" on public.garment_taxonomy;
create policy "garment_taxonomy_update_household"
  on public.garment_taxonomy
  for update
  to authenticated
  using (
    exists (
      select 1
      from public.household_member hm
      where hm.household_id = garment_taxonomy.household_id
        and hm.user_id = (select auth.uid())
    )
  )
  with check (
    exists (
      select 1
      from public.household_member hm
      where hm.household_id = garment_taxonomy.household_id
        and hm.user_id = (select auth.uid())
    )
  );
