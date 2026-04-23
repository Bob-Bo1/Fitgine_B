-- 列表专用小图路径；详情/编辑仍用 image_path_master ?? image_path
alter table public.garments
  add column if not exists image_path_thumb text;

comment on column public.garments.image_path_thumb is
  'Storage 路径（同 bucket），列表网格专用 JPEG 缩略；空则客户端回退到主图/原图';
