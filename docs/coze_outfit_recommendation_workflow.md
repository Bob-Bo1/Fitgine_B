# Coze 工作流：一件穿搭推荐

本文约定 **由 Coze 工作流** 完成「**生成一套可执行搭配**（一件穿搭）」时的：**入参、节点逻辑、出参结构**，并与 `lib/` 及 `docs/llm_input_inventory.md` 对齐。

> **「一件穿搭」**指输出 **一套** 方案（含若干 `garment_id`），不强制多套；若产品要「一次出 3 套」只需在出参中把 `outfit` 改为数组 `outfits`（见 §5 扩展说明）。

### 版本与变更记录（v2026-01，相对此前文档/旧工作流）

| 项目 | 旧版（此前文档为主） | v2026-01（当前约定） |
|------|----------------------|----------------------|
| 衣物归属 | `member_label: string` 单人 | **`member_labels: string[]`** 多选；兼容少量旧 JSON 仍带 `member_label`（见 §2） |
| 类型/属性主展示 | 偏 `type_detail`、`category` | **`garment_type_tags[]`、`key_attributes[]`** 与识别/衣帽库一致，搭配说明优先引用 |
| 购买时间 | 未写 | `purchased_at` 可选出现在 `wardrobe[]` 中（ISO8601）；工作流**仅辅助**，非必填 |
| Coze 侧改造说明 | 无独立编程提示词 | 新增 **[coze_outfit_recommendation_workflow_programming_prompt.md](coze_outfit_recommendation_workflow_programming_prompt.md)**：可整段复制给 Coze「编程」智能体，含**入参/出参类型表**与**与旧版差异** |
| 用户强制入套 | 未写 | `payload.locked_garment_ids_by_category`（**选传**）：按品类列出**必须**出现在本套 `garment_ids` 中的 `id`；大模型 + 代码校验**必须**遵守（见 §1.3、§3） |
| 单槽 / 叠穿 | 未强制 | **禁止叠穿**：同一 **`wardrobe[].category`** 下**默认最多 1 件**；仅当该品类在 **`locked_garment_ids_by_category` 中显式锁定多件**（数组长度 ≥2）时，该品类才允许对应件数（见 §2.1） |

**给 Coze 编程智能体的一键提示词**：见 [coze_outfit_recommendation_workflow_programming_prompt.md](coze_outfit_recommendation_workflow_programming_prompt.md) 中「可直接复制的主提示词」代码块。

---

## 1. 入参应传什么（给工作流起点的参数）

分 **必传** 与 **建议传**，按「大模型能合理决策」的最低集合设计。

### 1.1 必传（保证天气 + 场景 + 可选项来源）

| 参数名 | 类型 | 含义 | 与 App 的对应关系 |
|--------|------|------|-------------------|
| `user_id` | string (uuid) | 当前登录用户 | `auth.currentUser.id`；审计与 optional 查库用 |
| `scene` | string | 场景 | 与 App `matchingScenes` 一致：`居家` / `运动` / `正式` / `通勤` / `休闲` |
| `weather` | string | 天气一句话 | 与 `WeatherSnapshot.weather_summary_for_ai` 或拼装的文案一致；**不要用裸数字代替** |
| `temperature` | number | 温度（℃） | `temperature_for_ai ?? current_temp_c` |

说明：`lib/data/models/weather_snapshot.dart` 中 `recommendationWorkflowInputs(scene)` 已能生成 `scene` / `weather` / `temperature`；`user_id` 由调用方在发 HTTP 时一并带上。

### 1.2 强建议传（提升「可穿」与可解释性）

| 参数名 | 类型 | 含义 | 与 App 的对应关系 |
|--------|------|------|-------------------|
| `city` | string? | 查询天气用的城市 | `WeatherCityStore` 选中的中文城市名（便于追溯/日志） |
| `location_label` | string? | 地区展示文案 | `WeatherSnapshot.location_label` |
| `humidity_percent` | int? | 湿度 | `WeatherSnapshot.humidityPercent` |
| `wind_text` | string? | 风力 | `WeatherSnapshot.windText` |
| `insight_text` | string? | 今日洞察/提示 | `WeatherSnapshot.insightText`（可为空） |
| `wardrobe` | string (JSON) 或 object | **候选衣物列表** | 见下 §2（推荐主路径） |
| `slot_categories` | string[] | 本套要覆盖的品类 | App 穿搭槽位；值为 `wardrobe.category` 所用枚举子集（如 `衣服/裤子/外套/鞋子/包/配饰`）。**输出须遵守 §2.1**：默认每个 `category` 至多 1 件，除非该品类在锁定对象中显式多件 |
| `user_profile` | object? | 当前用户身材与偏好 | 从 `profiles` 拉取：`display_name`, `height_cm`, `weight_kg`, `edit_permission`（字段名可 snake_case 与 DB 一致） |

### 1.3 选传

| 参数名 | 类型 | 含义 |
|--------|------|------|
| `target_member_label` | string? | 为家庭中某一成员名选衣时：**命中规则**为「该衣 `member_labels` 中含此名字符串」；无 `member_labels` 时可回退看兼容字段 `member_label`（与 App `filterGarmentsByMemberLabel` 一致） |
| `filters` | string[]? | 如 `优先当季` / 风格偏置等（与现 UI mock 可逐步对齐） |
| `locale` | string? | 如 `zh-Hans`；输出语言 |
| `locked_garment_ids_by_category` | object? | 当 App 侧「**强制将某件/多件衣纳入本套**」时传入。键为品类（与 `wardrobe[].category` 一致，如 `衣服` / `裤子` / `外套` / `鞋` 或 App 的 `鞋子` / `包` 等），值为该槽要**锁定**的 `garment_id` **字符串数组**。**常规**：每键 **1 个** id；**仅当用户在同一槽多选锁定时**，该数组可有 **≥2** 个 id，此时工作流**允许**该 `category` 下出现与数组**同长度**的选中件，且**必须**正好是这些 id。**规则**：大模型输出中**每一个**锁定 id 必须出现在 `outfit.garment_ids` 中；代码节点在校验「id ∈ `wardrobe`」之后，**再**校验**全部锁定 id 已入列**，并校验 **§2.1 单槽件数**（与 [编程提示词](coze_outfit_recommendation_workflow_programming_prompt.md) 一致） |

---

## 2. 衣帽库怎么进工作流（重要架构选择）

`garments` 在 **Supabase**；**RLS** 会限制「同家庭可见」等。二选一（或混用）：

| 方式 | 做法 | 优点 | 注意 |
|------|------|------|------|
| **A. 由 App 传 `wardrobe`（推荐）** | 客户端用用户 JWT 查 `garments`，序列化成 JSON 放入工作流入参 | 不调 Coze 不暴露 `anon key` 给「服务端节点」的滥用面；**RLS 与 App 一致** | 体量大时需截断列（可去掉 `image_path` 等或只传 `id+品类+关键属性`） |
| **B. 工作流内 HTTP 查 Supabase** | Coze 用「只读」`anon key` + 在 URL 中 `user_id=eq.xxx` | 入参小 | 需保证 **永远带 `user_id` 过滤**；**家庭共享**下列出多人衣物时，以 App 能读到的行集为准，通常仍由 A 更省心 |

**推荐传给模型的单条「衣物」字段**（在 `wardrobe` 数组里，字段名与 DB / `Garment.toJson()` 一致；App 通过 `OutfitRecommendationPayload` 序列化并**去掉**各 `image_path*`）：

- **必选索引键**：`id`, `name`, `category`
- **类型与属性（优先于仅看 `type_detail`）**：`garment_type_tags`（`string[]`）、`key_attributes`（`string[]`）；`type_detail` 仍可出现作长句/兼容
- **归属**：`member_labels`（`string[]`）；兼容旧数据可仍带 **`member_label`（string，可选）**，逻辑上等价于单人时的一个名字
- **其它常用**：`warmth`, `seasons`, `styles`, `wash_status`, `color`, `material`, `size_label`, `frequency`
- **选读**：`purchased_at`（`string` ISO8601，可空）
- 一般 **不传** 长 `image_path`；展示用 `id` 回 App 再签 URL

**过滤规则**（建议 App 侧先做，减少无效 token）：

- 仅 `wash_status` 为**可穿**态（如 `可直接穿着`）的衣物参与（与 `Garment.isWearable` 一致）；
- 若指定 `target_member_label`，再按 **`member_labels` 是否包含该名**（或兼容 `member_label`）过滤。

### 2.1 单槽单件与禁止叠穿（产品硬规则）

本条 **必须** 写进大模型 Prompt，并由 **代码节点强校验**（不可仅靠模型自觉）。

1. **禁止叠穿（默认）**  
   对最终入选的每一个 `garment_id`，用 `wardrobe` 中对应行的 **`category`** 分组计数（**以 DB 字段 `category` 为准**，不要用 `garment_type_tags` 判断槽位）。  
   - 若某 `category` 在 `locked_garment_ids_by_category` 中**无键**或对应数组 **为空**：该 `category` 在全套中 **≤1 件**。  
     → **禁止**同时选两件 `category = 衣服`（如针织衫 + 卫衣）充当「内搭+外穿」；需要外搭层次时请选 **`category = 外套`** 的单品。  
   - 若某 `category` 在锁定对象中有长度为 **n（n≥1）** 的 id 数组：该 `category` 下入选件数 **必须等于 n**，且 id 集合与锁定列表**一致**。通常 **n=1**；**仅当用户在该槽多选锁定了 2 件时 n=2**，才允许该品类 2 件。

2. **`slot_categories` 与缺件**  
   应尽量满足 `payload.slot_categories` 所勾槽位；若衣橱确无可用单品（如无鞋），在 `reason` / `warnings` 中说明即可，**不得**为凑数而违反上条件数规则。

3. **`by_slot`**  
   可选；App 当前按每键**单个** uuid 解析。若某品类锁定 **多件**，`by_slot` 可只填其中一件或省略该键，以 **`garment_ids` + category 计数** 为准。

4. **`reason` 与列表一致**  
   `outfit.reason` 须**覆盖 `garment_ids` 中每一件**（至少点名名称或类型），不得只解释部分单品。

---

## 3. 工作流节点搭建逻辑（推荐顺序）

下图是 **逻辑顺序**；Coze 里具体节点名以你工作空间为准。

```mermaid
flowchart LR
  A[开始: 入参] --> B{wardrobe 是否已传?}
  B -->|否| C[HTTP GET: 拉取 garments 可选]
  B -->|是| D[大模型: 单套推荐]
  C --> D
  D --> E1[代码节点: 校验 id / 锁定槽位等]
  E1 --> G[大模型: 穿搭风格识别]
  G --> E2[代码节点: 合并 / 规范化出参]
  E2 --> F[结束: JSON 出参]
```

（若希望减少节点数，可将 **G** 与 **E2** 并入「单次大模型 + 增强版代码节点」：由代码解析 LLM 是否同时返回 `outfit` 与 `outfit_meta.outfit_styles`；契约与字段语义以下文为准。）

1. **开始**  
   声明 §1 中的变量（`user_id`, `scene`, `weather`, `temperature`, 以及可选 `wardrobe` JSON 等）。

2. **（可选）查库节点**  
   若采用 B 方案：用 HTTP 请求 `rest/v1/garments`，**必须**加 `user_id=eq.{{user_id}}` 及 `select=...`；注意响应大小与 RLS。  
   若采用 A 方案：**跳过**本步。

3. **大模型节点（核心：生成搭配）**  
   - **系统/用户 Prompt** 要写明：  
     - 只能从给定的 `wardrobe` 的 **`id` 集合** 中选，**禁止**编造 id；  
     - 本套需覆盖的品类由 `slot_categories` 或默认「衣服+裤子+鞋（+ 低温时外套）」；  
     - **§2.1**：**禁止叠穿**——同一 `wardrobe.category` **默认最多 1 件**；例外 **仅限** `locked_garment_ids_by_category` 该品类下 **显式锁定多件**（数组长度 ≥2）时，该品类恰好该多件且 id 与列表一致；需要外搭层次请选 **`category = 外套`**，不得再选第二件「衣服」代替。  
     - 若 `payload.locked_garment_ids_by_category` **有内容**：**每一个**列出的 `id` **必须**选入本套，并在有 `by_slot` 时落在**对应品类**；未锁定部分照常搭配。  
     - **`reason` 须覆盖 `garment_ids` 每一件**，不得只写部分单品。  
     - 结合 `scene`、`weather`、`temperature`、`user_profile` 写清理由，并**尽量引用**单品的 `garment_type_tags` / `key_attributes`；归属参考 `member_labels`（及兼容的 `member_label`）。  
   - 输出： **严格 JSON**（见 §4），不要 markdown 包装。

4. **校验节点（强建议，生产环境视为必备）**  
   用 **代码** 或「结果解析」做：  
   - 所有 `garment_id` 必须在本次 `wardrobe` 的 `id` 列表内；  
   - 同一件衣不可重复；  
   - **§2.1 件数**：按 `wardrobe` 反查每个入选 id 的 `category` 分组；对每个 `category`，`n_lock = length(locked[category] ?? [])`（缺键为 0）、`count` = 该品类件数。须满足：`n_lock == 0` 时 `count <= 1`；`n_lock >= 1` 时 `count == n_lock` 且该组 id 与锁定列表一致（可做 `鞋`/`鞋子` 键名归一）。违反则 **剔除多余 + warnings** 或 **`ok: false`**（与编程提示词定死一种，**推荐**纠偏）。  
   - **自 `payload.locked_garment_ids_by_category` 展平出的全部锁定 `id` 均须出现在** `outfit.garment_ids`（及与 `wardrobe[i].category` / `by_slot` 不冲突——实现细节见编程提示词）；  
   - 缺槽位时返回 `error` 或 `warnings` 而不是乱填。  
   - **可编程化清单**：见 [coze_outfit_recommendation_workflow_programming_prompt.md](coze_outfit_recommendation_workflow_programming_prompt.md)（供 Coze 内「编程」智能体生成**完整**校验脚本）。

5. **大模型节点（穿搭风格识别，在搭配已生成且 id 已校验之后）**  
   - **输入**：本套 `outfit.garment_ids`、对应 `wardrobe` 条目摘要（含 `category`、`garment_type_tags`、`key_attributes`、`styles`）、`outfit.reason`，以及用户侧 `scene` / `scenes`、天气等（与生成搭配时一致即可）。  
   - **任务**：判断**整套穿搭**更符合 App 的 **哪 1～2 个**场景标签；标签**只能**来自集合：**居家、运动、正式、通勤、休闲**（与 App `matchingScenes` 一致）。**通常输出 1 个**；仅在风格跨界、模型确实不确定时输出 **2 个**，不得超过 2 个。  
   - **输出**：建议为极小 JSON，例如 `{"outfit_styles":["通勤"]}` 或 `{"outfit_styles":["通勤","休闲"]}`，供代码节点写入根上的 `outfit_meta.outfit_styles`。  
   - **禁止**输出上述五词以外的风格词；代码节点须**剔除**非法项并视情况写入 `warnings`。

6. **合并 / 规范化节点（代码）**  
   将风格识别结果并入最终 return：对 `outfit_meta.outfit_styles`（或整段 `outfit_meta`）做**白名单过滤**（仅五场景）、**去重**、**截断为最多 2 项**；再与既有 `outfit`、`context_echo` 等一并输出。

7. **（可选）落库**  
   若要把本次推荐写入 `outfit_history`：需扩展表或新表以存 `garment_ids`（**当前** `outfit_history` 无衣物 id 列，见 `llm_input_inventory`）。MVP 可 **仅回传 JSON，由 App 保存**。

8. **结束**  
   将校验后的结构作为 **工作流最终输出** 返回给 App。

---

## 4. 最终输出内容（工作流 return）

### 4.1 一件穿搭的推荐 JSON 结构

建议 **固定** 如下字段，便于 Flutter `jsonDecode` 与 UI 绑定。

```json
{
  "ok": true,
  "outfit": {
    "title": "可选，短标题，如 通勤清爽搭配",
    "garment_ids": [
      "uuid-衣物1",
      "uuid-衣物2"
    ],
    "by_slot": {
      "衣服": "uuid-衣物1",
      "裤子": "uuid-衣物2",
      "鞋": "uuid-…",
      "外套": null
    },
    "reason": "2～4 句：逐件说明本套中每一件入选单品；结合天气、场景与 garment_type_tags / key_attributes。"
  },
  "outfit_meta": {
    "outfit_styles": ["通勤"],
    "member_label": "可选，与 App 展示一致",
    "items": []
  },
  "context_echo": {
    "scene": "通勤",
    "weather": "18℃ 晴转多云",
    "temperature": 18
  },
  "error": null,
  "warnings": []
}
```

- **`outfit_meta`**（可选）：App 用于结果卡展示；其中 **`outfit_styles`** 为**穿搭风格识别**结果，`string[]`，元素**仅能**为 **居家 / 运动 / 正式 / 通勤 / 休闲**；**通常 1 个**，不确定时**最多 2 个**（去重）。非法词应由工作流代码节点剔除，可附 `warnings`。  
- **`garment_ids`**：一维列表，**必须全部来自入参 `wardrobe`**。若入参含 **`locked_garment_ids_by_category`**，其内列出的**每一个** `id` 也**必须**出现在本列表中。**同一 `wardrobe.category` 不得出现两件**，除非该 `category` 在锁定对象中显式锁定了对应多件（见 §2.1）。  
- **`by_slot`**：可选；键名与衣物 **`category`** 一致（含 App 的 `鞋子` 等）。**每键至多一个 uuid** 为宜；多锁定时以 `garment_ids` 为准。有锁定时，对应槽位应**优先**放锁定 id。  
- **失败**时：`"ok": false`，`"error": "人可读原因"`（如：候选中没有外套且温度＜10℃）。

### 4.2 与 App 的衔接

- App 用返回的 `garment_id` 调本地已有 `GarmentRepository.getById` 或列表缓存做详情与**签名图**。  
- 展示「适配天气」可继续用 `WeatherSnapshotCache` 的 `outfitDisplayLine`；工作流里 `context_echo` 仅作**一致性/调试**回显。  
- 结果卡上的**场景词**（最多两个、顿号拼接）：优先使用 `outfit_meta.outfit_styles`（与工作流**穿搭风格识别**一致且已白名单化）；若无或为空，再据本地衣物 `styles` ∩ 五场景推导（见 `MatchingCreatePage._sceneDisplayFromOutfitMax2`）。

---

## 5. 扩展：一次返回多套

若产品要「3 套备选」，把 `outfit` 改为 `outfits`（数组，每项同 §4.1 的 `outfit` 子结构），并在大模型里约定「三套互不重复、略有区分」即可。**单套内部**仍须遵守 **§2.1**（禁止同 `category` 无序叠穿；多件套数仅来自锁定）。

---

## 6. 与现有代码的入参拼法速查

| 来源 | 代码位置 |
|------|----------|
| `scene` + 天气三件套 | `WeatherSnapshot.recommendationWorkflowInputs(scene)` 再 + `user_id` |
| 城市 | `WeatherCityStore` |
| 槽位 | `OutfitSlotStore` |
| 用户档案 | `ProfileRepository.fetchCurrentProfile()` |
| 库存 JSON | 对 `Garment` 列表 `toJson()` 后去掉不需要的图路径字段可减小体积 |
| Coze 改造用提示词（入参/出参类型 + 与旧版差异） | [coze_outfit_recommendation_workflow_programming_prompt.md](coze_outfit_recommendation_workflow_programming_prompt.md) |

---

## 7. 可扩展性：以后加参数、加衣物字段，**尽量**不改 Coze 工作流

**可以接近「只改 App / 只改数据层」的目标**，前提是从一开始就采用 **「少变量 + 大块 JSON + 弱契约提示」** 的集成方式。Coze 里每增加**一个**独立入参/出参，通常仍要在画布上**绑一次**变量，所以**不要用「每个业务字段 = 一个工作流入参」**。

### 7.1 入参设计（推荐）

| 做法 | 说明 |
|------|------|
| **工作流只暴露 1～2 个入口** | 例如 `payload`（string，整段 JSON）或 `payload` + `bearer`；所有天气、用户、家庭、策略、**版本号** 都塞在 `payload` 里。以后加字段 = **只改 App 序列化**，不增加 Coze 入参位。 |
| **`wardrobe` 为「对象数组」、字段不固死** | 每条衣物 = 一个 JSON 对象，键随 Supabase / `Garment` 扩展而**自然多出来**；大模型与 Prompt 约定为：**阅读对象内出现的全部键**（或排除列表由 App 在 `payload` 里说明）。不依赖「第 3 个节点必须引用 `color` 列」这种硬编码。 |
| **可选 `schema_version`** | 根上带 `"schema_version": 2`；真正出现**不兼容**的语义时，用代码节点在版本间分支；多数迭代保持 v1 即可。 |

这样「增加衣物上的新列」= **只改** DB + App 的 `toJson`/查询的 `select`，**Coze 工作流图可不动**（只要该节点把 `payload` 原样进 LLM）。

### 7.2 Prompt 设计（工作流里尽量「稳定」）

- 系统提示只写**规则**（如：不得编造 `id`、只从 `wardrobe` 选、输出 JSON  shape），**不要**在提示里写死具体业务字段名列表（如只写死 `warmth` 而忘了下次加的 `formality`）。
- 需要频繁试文案时，可把**用户可见 instruction** 放在 `payload.instruction` 里由 App 传，**工作流里只引用一个变量** `{{payload}}` 子路径，**改话术不必重新发布工作流**（只改 App 或远端配置）。

若连「大模型系统提示」也想线上热更：可把提示放在 **可 HTTP 拉取的配置** 或 **数据库**，工作流里增加「首次 HTTP 拉取提示」**会算一次工作流结构变更**；但之后改提示 = 改配置，**仍不必改 Coze 图**（前提是第一版就接好这个 HTTP 节点）。

### 7.3 出参设计

- 与入参对称：工作流**结束节点**只返回**一个** `result` 字符串（JSON 文本）或**固定结构 + `extensions` 对象**，新增字段时优先加在 `extensions` 里，**旧版 App 忽略未知键**即可（客户端需做宽容解析）。

### 7.4 什么情况下「仍然」要动 Coze

- 新增**完全不同类型的节点**（例如新增第三方计分服务、多轮对话）要改图。
- 平台对**单节点输入大小**、**工作流入参个数** 有硬限制，且你的 JSON 超出上限，需要**拆包或多段调用**（属架构再设计）。

**结论**：**能做到「业务元数据与衣物字段在多数迭代里不修改工作流」**；关键是 **入口/出口用可扩展 JSON 信封**，**不要在 Coze 为每个新字段加独立变量**。

---

## 8. App 实际联调：HTTP 体、配置与实现位置

与天气工作流相同：**发布为 HTTP 的 Coze 工作流 URL** + **Bearer Token**；Flutter 在启动时从 `assets/recognition_runtime.json`、**`assets/fitgenie_outfit_runtime.json`（与主表合并、仅补全空的 `OUTFIT_RECOMMENDATION_*`）** 与 `--dart-define` 注入（`main.dart` 中 `OutfitRecommendationCredentials.preloadRuntimeSecrets()`，合并逻辑在 [lib/core/ai/recognition_runtime_cache.dart](lib/core/ai/recognition_runtime_cache.dart)）。

### 8.1 环境变量与 runtime 文件

| 键 / dart-define | 说明 |
|-------------------|------|
| `OUTFIT_RECOMMENDATION_ENDPOINT` | 工作流 `https://*.coze.site/run` |
| `OUTFIT_RECOMMENDATION_API_KEY` | 与 `Authorization: Bearer` 一致 |

[tool/recognition_secrets.json.example](tool/recognition_secrets.json.example) 中已列出样例行；本机/CI 可拷贝为 `tool/recognition_secrets.json` 并由 Android Gradle 同步到主表。穿搭专用键还可单独放在 [assets/fitgenie_outfit_runtime.json](assets/fitgenie_outfit_runtime.json)（[示例模板](assets/fitgenie_outfit_runtime.json.example)），**不被 Gradle 覆盖主表** 的合并路径所抹掉，适合主表缺 `OUTFIT_*` 时补全（勿提交真密钥）。

### 8.2 请求体（`CozeOutfitRecommendationService`）

- **方法**：`POST`，`Content-Type: application/json`。
- **体**：**仅一层** `payload` 键，值为 [OutfitRecommendationPayload.build] 的 Map；衣物项已**去掉** `image_path` / `image_path_master` 以省 token。

```json
{
  "payload": {
    "schema_version": 1,
    "user_id": "uuid-当前用户",
    "scene": "通勤",
    "slot_categories": ["包", "外套", "鞋", "衣服", "裤子"],
    "filters": ["优先当季"],
    "wardrobe": [
      {
        "id": "…",
        "user_id": "…",
        "name": "休闲衬衫",
        "category": "衣服",
        "type_detail": "…",
        "garment_type_tags": ["衬衫"],
        "key_attributes": ["长袖"],
        "member_labels": ["我"],
        "warmth": 0.6,
        "seasons": ["春", "秋"],
        "styles": ["商务"],
        "wash_status": "可直接穿着",
        "purchased_at": "2025-12-01T00:00:00.000Z"
      }
    ],
    "city": "杭州",
    "user_profile": {
      "id": "uuid",
      "display_name": "昵称",
      "height_cm": "170",
      "weight_kg": "60",
      "edit_permission": "家庭内可互相编辑成员信息与衣物"
    },
    "weather_detail": {
      "current_temp_c": 18,
      "weather_summary_for_ai": "18℃ 晴"
    },
    "recommendation_inputs": {
      "scene": "通勤",
      "weather": "18℃ 晴",
      "temperature": 18
    },
    "locked_garment_ids_by_category": {
      "衣服": ["<锁定上装的 uuid>"]
    }
  }
}
```

- `locked_garment_ids_by_category`：**选传**；无「强制入套」时不发或发 `{}`。上例表示该上装**必须**出现在本套 `outfit.garment_ids` 中（并在 `by_slot.衣服` 中对应，若生成了 `by_slot`）。

**Coze 工作流开始节点**：建一个**对象**类型变量，名称 **`payload`**，绑定到 HTTP 体 `payload` 整段，供后续大模型节点用 `{{payload.wardrobe}}` 等。

### 8.3 响应与解析

- App 用 [OutfitRecommendationResult.tryParseRoot](lib/data/models/outfit_recommendation_result.dart) 对根 JSON 做 `data` / `result` / `output` 解包（与 [WeatherSnapshot.tryParseResponseBody] 类同）。
- 成功结构见 **§4.1**；`ok` 为 `false` 或缺少合法 `outfit` / `garment_ids` 时，App 显示 `error` 文案。

**与 Coze 发布说明中「error / warnings 类型为 object」的兼容**：解析器会把 `error` 当 **string** 或 **object**（优先读取 `message` / `msg` 等字段）；`warnings` 支持 **array** 或 **object**（object 会转成 `key: value` 字符串列表）。

### 8.3.1 发布后的 curl 自测（与 App 一致）

```bash
curl --location --request POST 'https://<你的>.coze.site/run' \
  --header 'Authorization: Bearer <YOUR_TOKEN>' \
  --header 'Content-Type: application/json' \
  --data '{"payload":{"schema_version":1,"user_id":"…","scene":"通勤","slot_categories":["衣服","裤子"],"filters":[],"wardrobe":[]}}'
```

### 8.3.2 配置落点（Android 必看）

- **Android 构建**：[android/app/build.gradle.kts](android/app/build.gradle.kts) 在编译前会把 **`tool/recognition_secrets.json` 覆盖复制到 `assets/recognition_runtime.json`**。因此以 **`tool/recognition_secrets.json` 为单一数据源** 最省事（改完后 Clean / 重装）；若只改 `assets/recognition_runtime.json` 不打构建，下次 Gradle 可能又把它盖掉。若你遇到 **Logcat 中 `OUTFIT 诊断: ... hasEndpointKey=false`**：说明打进 APK 的主 JSON 仍**没有** `OUTFIT_*` 键，请把两条键写入 **`assets/fitgenie_outfit_runtime.json`**（或修正 `tool` 后全量重编）；App 在 [RecognitionRuntimeCache](lib/core/ai/recognition_runtime_cache.dart) 中会把该文件**合并进**运行时 Map，仅当主表里对应键**为空或缺失**时生效。
- `OutfitRecommendationCredentials` 同时支持 **`--dart-define`**（与天气、识别同机制）；Gradle 已从 `tool/recognition_secrets.json` 合并 `OUTFIT_RECOMMENDATION_*` 进 Flutter 的 dart-defines，与 Asset 双路径一致。
- Debug 下主表或 `fitgenie_outfit_runtime` 读失败时，控制台会打印 `[RecognitionRuntimeCache] ...` 相关行。

### 8.4 代码入口

| 文件 | 作用 |
|------|------|
| [lib/core/ai/outfit_recommendation_credentials.dart](lib/core/ai/outfit_recommendation_credentials.dart) | 端点/Token |
| [lib/core/ai/outfit_recommendation_payload.dart](lib/core/ai/outfit_recommendation_payload.dart) | 组装可扩展 `payload` |
| [lib/core/ai/coze_outfit_recommendation_service.dart](lib/core/ai/coze_outfit_recommendation_service.dart) | `POST` 调用 |
| [lib/features/outfit/outfit_pages.dart](lib/features/outfit/outfit_pages.dart) | 「重新生成」按钮、`runWithBlockingLoading`、结果写 `outfit_history`（`note` 含 `garment_ids` 文本行） |

---

**维护提醒**：表名以 **`public.garments`** 为准；**不要** 使用 `docs/develope.md` 中的示例表名 `clothes` / `outfits` 作真实 Rest 路径，除非已迁库重命名（当前未做）。
