-- 穿搭库按「场景」Tab 筛选
alter table public.outfit_history
  add column if not exists scene text;

create index if not exists outfit_history_user_scene_created_idx
  on public.outfit_history (user_id, scene, created_at desc);
