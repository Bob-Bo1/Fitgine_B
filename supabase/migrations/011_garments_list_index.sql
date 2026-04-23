-- List: filter by category + order by created_at desc (common in wardrobe / RLS still applies)
create index if not exists garments_category_created_at_idx
  on public.garments (category, created_at desc);
