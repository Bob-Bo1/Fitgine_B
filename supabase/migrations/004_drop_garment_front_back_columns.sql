-- 去掉正/反面与主视图列，统一仅使用 image_path（原图）。
-- 若线上从未添加这些列，本迁移仅执行 DROP IF EXISTS 与 comment，可安全用于空库。

do $$
declare
  has_front boolean;
  has_back boolean;
begin
  select exists (
    select 1 from information_schema.columns
    where table_schema = 'public' and table_name = 'garments' and column_name = 'image_path_front'
  ) into has_front;
  select exists (
    select 1 from information_schema.columns
    where table_schema = 'public' and table_name = 'garments' and column_name = 'image_path_back'
  ) into has_back;

  if has_front and has_back then
    update public.garments
    set image_path = coalesce(
      nullif(trim(image_path_front), ''),
      nullif(trim(image_path_back), '')
    )
    where (image_path is null or trim(image_path) = '')
      and coalesce(
        nullif(trim(image_path_front), ''),
        nullif(trim(image_path_back), '')
      ) is not null;
  elsif has_front then
    update public.garments
    set image_path = nullif(trim(image_path_front), '')
    where (image_path is null or trim(image_path) = '')
      and nullif(trim(image_path_front), '') is not null;
  elsif has_back then
    update public.garments
    set image_path = nullif(trim(image_path_back), '')
    where (image_path is null or trim(image_path) = '')
      and nullif(trim(image_path_back), '') is not null;
  end if;
end $$;

alter table public.garments
  drop column if exists image_path_front,
  drop column if exists image_path_back,
  drop column if exists image_primary_view;

comment on column public.garments.image_path is
  '原图：bucket garment-images 内对象路径，如 {user_id}/{garment_id}.jpg';
