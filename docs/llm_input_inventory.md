# 大模型输入参数清单：天气 · 家庭 · 衣帽库

本文梳理 **当前 Flutter 程序** 中与「穿搭推荐 / 大模型」相关的**可用输入维度**，并逐项对照 **Supabase 表结构**。用于设计 Prompt、工作流入参、以及后续落库时保持字段一致。

- **生成时间**：以仓库内 `lib/` 与 `supabase/migrations/` 为准。
- **说明**：天气数据 **不写入 Supabase**，仅存本地内存与 `SharedPreferences`；家庭与个人档案、衣物以 **Supabase** 为主，部分有 **本机 `PostLoginPrefs` 缓存** 需与云端同步对照。

---

## 1. 总览：参数从哪里来

| 域 | 主要来源 | 是否进 Supabase |
|----|----------|-----------------|
| 天气 | Coze 天气工作流 → `WeatherSnapshot`；城市 → `WeatherCityStore` | 否（无天气表） |
| 家庭 / 个人上下文 | `household` / `household_member` / `profiles`；页面与 `AppFamilyMember` 等 | 是 |
| 登录后本地缓存 | `PostLoginPrefs` | 否（与 `profiles` / `household` 有映射关系） |
| 衣帽库 | `garments` + Storage 图片路径 | 是（图片在 Storage） |
| 穿搭相关偏好（槽位/筛选/场景） | `OutfitSlotStore`、`Mock` 场景文案、搭配页多选 | 否（未持久化到 DB） |
| 穿搭历史 | `outfit_history` | 是（轻量；非 `develope.md` 中的 `outfits` 表） |

**已有代码与文档差异**：`docs/develope.md` §3.2.2 使用示例表名 `clothes` / `outfits`。实际迁移中为 **`public.garments`**、**`public.outfit_history`**。新工作流应对齐真实表名与列名（见下表）。

---

## 2. 天气：程序内字段（共 1 个结构体 + 1 个本地配置）

数据模型：`lib/data/models/weather_snapshot.dart`（`WeatherSnapshot`、`WeatherDailyItem`）。

| # | 字段名（JSON / Dart） | 类型 | 说明 | Supabase 对应 |
|---|------------------------|------|------|----------------|
| 1 | `location_label` | string? | 展示用地区 | **无** |
| 2 | `current_temp_c` | num? | 当前气温（℃） | **无** |
| 3 | `condition_text` | string? | 天气状况文案 | **无** |
| 4 | `condition_emoji` | string? | 图标/表情 | **无** |
| 5 | `humidity_percent` | int? | 湿度 0–100 | **无** |
| 6 | `wind_text` | string? | 风力/风向描述 | **无** |
| 7 | `daily` | 数组 | 若干日预报；每项见下 | **无** |
| 8 | `temperature_for_ai` | num? | 给推荐/模型的数值化温度 | **无** |
| 9 | `weather_summary_for_ai` | string? | 给推荐的一句话摘要 | **无** |
| 10 | `insight_text` | string? | 今日洞察；空时客户端有兜底文案 | **无** |

`daily[]` 每项（`WeatherDailyItem`）：

| # | 字段 | 类型 |
|---|------|------|
| d1 | `day_label` / `dayLabel` | string |
| d2 | `icon_emoji` / `iconEmoji` | string |
| d3 | `temp_range_text` / `tempRangeText` | string |

**与推荐工作流的现成组合（代码已封装）**  
`WeatherSnapshot.recommendationWorkflowInputs(String scene)` 输出：

- `scene`：场景（字符串，由调用方传入）
- `weather`：优先 `weather_summary_for_ai`，否则由 `current_temp_c` + `condition_text` 拼出
- `temperature`：`temperature_for_ai ?? current_temp_c`

**本地附加（不属 `WeatherSnapshot`）**

| 字段/键 | 说明 | Supabase |
|--------|------|----------|
| `weather_selected_city`（`WeatherCityStore`） | 用户选中的**中文城市名**（有默认与可选列表 `weather_city_options.dart`） | **无** |

**运行时缓存**（`WeatherSnapshotCache`）：仅存最近一次成功的 `WeatherSnapshot` 与拉取时间，**非持久化**。

**可作为大模型输入的「标量/文本」数量小结**：顶层 **10** 个字段 + `daily` 内 **3×N** 个子字段（常见 N=3 即 **9** 项）+ 选城 **1** 项 = 若全部传入约 **20** 个有语义单元；若把 `daily` 合并为 1 个 JSON 则顶层约 **12** 个键（含 `daily` 数组 1 个）。

---

## 3. 家庭与个人：`profiles` / `household` / `household_member`

### 3.1 Supabase 列与程序模型对照

**`public.profiles`**（迁移：`001_initial.sql` + `009_household_profile_branding.sql`）  
`AppProfile`：`lib/data/models/app_profile.dart`

| DB 列 | 类型 | App 字段 | 用于 LLM 的语义 |
|-------|------|-----------|-----------------|
| `id` | uuid | `id` | 当前用户 id，与 `auth.users` 一致 |
| `display_name` | text | `displayName` | 称呼、个性化文案 |
| `updated_at` | timestamptz | `updatedAt` | 元数据，可选 |
| `height_cm` | text | `heightCm` | 身材/尺码上下文 |
| `weight_kg` | text | `weightKg` | 身材上下文 |
| `edit_permission` | text | `editPermission` | 协作/编辑策略描述 |
| `avatar_emoji` | text | `avatarEmoji` | 轻量形象标签 |
| `avatar_path` | text | `avatarPath` | `profile-avatars` 桶路径（通常不把二进制给 LLM，可传 path 或略） |

**`public.household`**

| DB 列 | 类型 | 程序（`HouseholdContext`） | LLM 语义 |
|-------|------|----------------------------|----------|
| `id` | uuid | `householdId` | 家庭 id |
| `code` | text(4 位数字) | `code` | 家庭码（是否暴露给模型可按隐私策略） |
| `created_by` | uuid | *未在模型* | 创建者 |
| `created_at` | timestamptz | *未在模型* | 元数据 |
| `display_name` | text | `displayName` | 家庭展示名 |
| `avatar_path` | text | `avatarPath` | `household-media` 桶 |

**`public.household_member`**

| DB 列 | 类型 | 程序（`AppFamilyMember` 等） | LLM 语义 |
|-------|------|------------------------------|----------|
| `id` | uuid | *列表查询可直接带* | 成员行 id |
| `household_id` | uuid | 由查询上下文得到 | 归属家庭 |
| `user_id` | uuid | `userId` | 成员用户 id |
| `role` | text `admin`/`member` | `role` | 权限/协作说明 |
| `joined_at` | timestamptz | *可扩展查询* | 入家时间，一般弱相关 |

`AppFamilyMember` 另含 **`isCurrentUser`（仅客户端）**，不入库，用于 UI；给模型时建议显式传「当前被服务用户 id」。

**`HouseholdStats`**（`memberCount` / `garmentCount`）由仓储查询汇总，**非单独表**。

### 3.2 本机 `PostLoginPrefs`（与云端应对齐）

`lib/core/family/post_login_prefs.dart` 注释写「后续可换 Supabase」；目前与上表关系如下（适合作为「与云端可能不一致时」的排查清单）：

| 本机 Key 含义 | 与 Supabase 关系 |
|---------------|-----------------|
| 家庭码、角色、引导完成标志 | 应对齐 `household` / `household_member`；登录时 `post_login_cloud_sync` 会尝试回补 |
| 我的昵称、身高、体重、编辑偏好、emoji | 应对齐 `profiles` |
| 家庭卡片名称、本机家庭图路径 | 展示用；管理员上传后入 `household` + `household-media` |

给大模型时 **建议以 `ProfileRepository` / `FamilyRepository` 拉取的云端数据为主**，`PostLoginPrefs` 作离线或兜底。

**家庭域可作为结构化输入的字段计数（单用户、不含列表展开）**  
- `profiles`：**7** 个业务向字段（`id` + 上面 6 项展示类）+ `updated_at` 可选。  
- 若展开「同家庭所有成员」：每名成员约 **user_id、role、display_name**（3）+ 可选 joined_at。  
- `household` 级：**2** 个展示主字段 + `code` + `id` 等元数据。

---

## 4. 衣帽库：`public.garments` 与 `Garment` 模型

表结构演变：`001_initial.sql` → `003`/`004`/`005` → `002` 图片 → `010` 家庭共享 RLS。  
模型：`lib/data/models/garment.dart`。品类常量：`lib/core/wardrobe/garment_constants.dart`（`kGarmentCategories` 等）。

| # | DB 列 | 类型 | Dart 字段 | 大模型建议用途 |
|---|--------|------|------------|----------------|
| 1 | `id` | uuid | `id` | 输出中引用「选用衣物」 |
| 2 | `user_id` | uuid | `userId` | 归属/共享上下文（**不可改**） |
| 3 | `name` | text | `name` | 名称与描述 |
| 4 | `category` | text | `category` | **六类**：衣服/裤子/外套/鞋子/包/配饰（老数据可能为「鞋」，读时归一为「鞋子」） |
| 5 | `type_detail` | text | `typeDetail` | 兼容旧数据；新流程以 `garment_type_tags` 为主，可存「、」拼接 |
| 5b | `garment_type_tags` | text[] | `garmentTypeTags` | **衣物类型**多选（业务上替代原「衣物类型」红框） |
| 5c | `key_attributes` | text[] | `keyAttributes` | **关键属性**多选，与颜色/材质平级 |
| 6 | `size_label` | text | `sizeLabel` | 尺码 |
| 7 | `warmth` | double | `warmth` | 厚薄 |
| 8 | `seasons` | text[] | `seasons` | 季节 |
| 9 | `styles` | text[] | `styles` | 风格 |
| 10 | `frequency` | text | `frequency` | 穿着频率/标签 |
| 11 | `wash_status` | text | `washStatus` | 是否可穿（如 `可直接穿着`） |
| 12 | `color` | text | `color` | 颜色 |
| 13 | `material` | text | `material` | 面料 |
| 14 | `member_label` | text | `memberLabel` | 家庭内归属展示名 |
| 15 | `image_path` | text | `imagePath` | Storage 原图路径（**通常给 URL 或略图**） |
| 16 | `image_path_master` | text | `imagePathMaster` | 主图路径 |
| 17 | `created_at` | timestamptz | `createdAt` | 排序/新度 |
| 18 | `updated_at` | timestamptz | *DB 有列，当前 `Garment` 未映射* | 若直接读 PostgREST 可带给模型做「新旧」 |

`Garment.isWearable` 由 `washStatus == kWearableWashStatus`（`可直接穿着`）派生，**入模前可过滤**。

**与 AI 识别结果**：`GarmentRecognitionResult` 可含 `category`、`garment_type_tags`、`key_attributes`（与 Coze/万象 JSON 对齐）；`typeLine`/`type_detail` 仍兼容。主图 bytes 不入库列（进 Storage 后只存 path）。

**候选项来源（按家庭）**：`public.garment_taxonomy`（`household_id` + `data` jsonb），App 入口「编辑衣物类型 / 关键属性表」；Coze 可经带用户 JWT 的 REST 读同表，或由 App 将 `data` 传入工作流变量。

**单件衣物可暴露给 LLM 的列数小结**：在 `garment_type_tags`/`key_attributes` 落地后，语义字段在原 18 列基础上 **+2** 个数组维度。

---

## 5. 穿搭相关（非 `garments`）

### 5.1 `public.outfit_history`（`OutfitHistoryRow`）

`001_initial.sql` + `002_outfit_history_scene.sql`：  

| 列 | 说明 |
|----|------|
| `id`, `user_id`, `title`, `emoji`, `note`, `created_at` | 当前为**轻量记录**；**无**衣物 id 列表列 |
| `scene` | 可选；生成时**主场景**（与 `matchingScenes` 一致），用于「穿搭库」按场景 Tab 筛选；旧数据为 null 时仅在「全部」出现 |

给大模型作「历史偏好」时，目前只能传 **标题/表情/笔记/时间**，**无法从 DB 直接还原成套装 id**（与 `develope.md` 中设想的「含衣物 ID 的 outfits 表」不同）。

### 5.2 仅 App 内（`SharedPreferences` / 状态）

| 来源 | 内容 | 大模型价值 |
|------|------|------------|
| `OutfitSlotStore` | 用户选中的槽位多选：衣服/裤子/外套/鞋/包 | 约束「本套要包含哪些品类」 |
| `MatchingCreatePage` | `_scene`（`居家`/`运动`/`正式`/`通勤`/`休闲`） | 与 `recommendationWorkflowInputs` 的 `scene` 一致建议 |
| `matchingFilterOptions` | 如「优先当季」「爸爸」等 | 仅 Mock，未接 DB |
| `WeatherSnapshot.recommendationWorkflowInputs` | 已汇总 `scene` + 天气 + 温度 | 见 §2 |

---

## 6. 身份与跨域

| 键 | 来源 | 说明 |
|----|------|------|
| `user_id` / 当前用户 id | `Supabase.instance.client.auth.currentUser?.id` | 与 `profiles.id`、`garments.user_id` 一致；推荐请求、审计必备 |
| 同家庭「可见衣物」 | RLS `auth_shares_household_with`（见 `010`） | 拉取 `garments` 时由服务端过滤，**模型侧收到的列表与 App 可见范围一致**即可 |

---

## 7. 与 `develope.md` §3.2.2 的对照（工作流入参落盘）

| 文档示例 | 实际项目 |
|----------|----------|
| 表 `clothes` | `public.garments`（列名见 §4，非 `clothes`） |
| 表 `outfits` + 多字段 | 仅有 `outfit_history`；**无**「衣物 id 列表 + 预览图 URL」的规范列 |
| 入参 `user_id`, `weather`, `scene`, `temperature` | 与 `WeatherSnapshot.recommendationWorkflowInputs` + 登录用户 id **一致**；需自行补充「身材/档案」时从 **§3** 取 |

**结论**：新增强模型工作流时，入参应 **以本文 §2–4 的字段为权威**；若需要持久化整套装扮，**需要新迁移**扩展 `outfit_history` 或新增表，而不是沿用文档里的 `outfits` 未迁移定义。

---

## 8. 推荐打包给大模型的「最小/完整」建议

- **最小（与现代码一致）**：`user_id` + `WeatherSnapshot.recommendationWorkflowInputs(scene)` 即 `scene`、`weather`、`temperature`。  
- **家庭/身材**：`profiles` 的 `height_cm`, `weight_kg`, `display_name`, `edit_permission` 等。  
- **城市**：`WeatherCityStore.getSelectedCity()`。  
- **库存**：`garments` 行**子集**（建议 Strip `image_*` 或换签名短链策略），**仅** `isWearable == true` 的行。  
- **偏好**：`OutfitSlotStore` 的槽位 + 页面上的 `scene` 字符串。  
- **成员维度**：若按「为某一家庭成员搭配」，增加目标 `user_id` 或 `member_label` 过滤条件，与同家庭 RLS 一致。

---

**维护说明**：本文件应在变更 `WeatherSnapshot`、`Garment`、`AppProfile`、或新增 `supabase/migrations` 时同步更新。
