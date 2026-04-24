-- 归属人多选 (member_labels) + 购买时间 (purchased_at)
-- 单字段 member_label 在一次性迁移后删除，可安全重复执行 [DO] 块。

alter table public.garments
  add column if not exists member_labels text[] not null default '{}',
  add column if not exists purchased_at timestamptz;

update public.garments
  set purchased_at = created_at
  where purchased_at is null;

do $$
begin
  if exists (
    select 1
    from information_schema.columns
    where table_schema = 'public'
      and table_name = 'garments'
      and column_name = 'member_label'
  ) then
    update public.garments
    set member_labels = case
      when member_label is not null and btrim(member_label) <> '' then array[btrim(member_label)]::text[]
      else '{}'::text[]
    end;
    alter table public.garments drop column member_label;
  end if;
end
$$;

comment on column public.garments.member_labels is '家庭成员展示名多选';
comment on column public.garments.purchased_at is '购买日期；历史行默认与 created_at 一致';
