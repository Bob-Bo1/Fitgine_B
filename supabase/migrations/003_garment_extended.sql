-- Extended garment fields + category rename to five-slot model (衣服/裤子/外套/鞋/包).
-- 原「配饰」合并进「包」；若需腰带等小类可后续加 subtype。

alter table public.garments
  add column if not exists color text,
  add column if not exists material text,
  add column if not exists member_label text;

comment on column public.garments.color is '主色或用户选择的颜色标签';
comment on column public.garments.material is '面料/材质';
comment on column public.garments.member_label is '家庭成员展示名（不含「全部成员」）';

-- 历史 category 映射到新五类
update public.garments set category = '衣服' where category = '上装';
update public.garments set category = '包' where category = '配饰';
