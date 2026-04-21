-- 主图：抠图/展示优化后的图片路径；原图仍为 image_path。

alter table public.garments
  add column if not exists image_path_master text;

comment on column public.garments.image_path is
  '原图：bucket garment-images 内路径，如 {user_id}/{garment_id}_original.jpg';

comment on column public.garments.image_path_master is
  '主图（展示）：同 bucket 内路径，如 {user_id}/{garment_id}_master.png；为空时 App 回退为原图';
