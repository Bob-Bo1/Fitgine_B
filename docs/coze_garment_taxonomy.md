# Coze / 万象：衣物分类 2.0 对接说明

## 识别工作流（出参）

建议在 JSON 中输出与 App 一致的字段（见 `GarmentRecognitionResult.fromJson`）：

| 键 | 类型 | 说明 |
|----|------|------|
| `category` | string | 六类之一：`衣服`、`裤子`、`外套`、`鞋子`、`包`、`配饰` |
| `garment_type_tags` | string[] | 衣物类型，须落在该家庭 `garment_taxonomy.data[category].types` 中 |
| `key_attributes` | string[] | 关键属性，须落在 `...key_attributes` 中 |
| `type_detail` | string | 可选，兼容旧版；App 仍以数组为主 |

工作流执行前应用 **HTTP 节点**（或上游 App 传入变量）拉取 `public.garment_taxonomy` 的 `data`（`household_id` 与当前用户家庭一致），把 `types` / `key_attributes` 列表贴进万象/大模型系统提示，约束**不得**输出表外词。

## 穿搭推荐工作流

`wardrobe[]` 中每件衣物会包含 `garment_type_tags`、`key_attributes`（及可选 `type_detail`）。在 Prompt 中优先用标签数组描述单品，再生成搭配理由。

## Supabase

- 迁移 `012_garment_type_tags_and_taxonomy.sql` 含 `garments` 新列与 `garment_taxonomy` 表。  
- 无 JWT 的 Coze 服务端若需只读，可用 **service role** 调 PostgREST，**务必**在查询中带 `household_id=eq.<uuid>`，避免全表。
