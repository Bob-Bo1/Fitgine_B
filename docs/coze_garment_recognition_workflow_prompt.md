# Coze 衣物识别工作流：优化说明与提示词

本文供在 Coze 中配置**衣物识别**工作流时使用，与 FitGenie App 的 `GarmentRecognitionResult`（见 `lib/data/models/garment_recognition_result.dart`）对齐。

---

## 1. 工作流目标与变化

**目标**：从用户上传的衣物图片，输出**结构化 JSON**，供 App 填充「添加衣物」表单并落库。

### 1.1 相对旧版的变化

| 维度 | 旧版（易混） | 新版（2.0） |
|------|----------------|---------------|
| 衣物大类 | 常与「类型长句」混在一起 | **单独字段** `category`，且**仅六选一** |
| 细分类型 | 一句 `type_detail` 或整句描述 | **`garment_type_tags` 字符串数组**；**大模型仅输出 1 个**主类型（`length=1`），用户可在 App 里再增选 |
| 版型/领型等 | 混在文案里 | **`key_attributes` 字符串数组**；**用词不得超出** `docs/property_2.0.md` 中**当前 `category` 的「关键属性」**表（与家庭目录 `key_attributes` 一致时以目录为准） |
| 候选项来源 | 模型自由发挥 | **必须**从本家庭 `taxonomy_data[category].types` / `key_attributes` 中选；无目录时**仅**以 `property_2.0.md` 的名单为准，**禁止**自造新词作标签与关键属性值 |
| 兼容 | — | 仍可返回 `type_detail`；App 会读，但**以 `garment_type_tags` 为主** |

#### 1.1.1 App「添加衣物」表：季节 / 风格（与 Coze 输出应对齐）

自 **2026（App 端）** 起，与 `lib/shared/mock/mock_data.dart` 中 `addSeasons` / `addStyles` 一致：

| 字段 | 类型 | 规则 | 合法值（与 App 完全一致，勿自造同义但不同字） |
|------|------|------|---------------------------------------------|
| `seasons` | `string[]` | **可多个**；App 中季节为**多选** | `春季`、`夏季`、`秋季`、`冬季`（**不要用**单字 `春/夏/秋/冬` 作为首选，易与滑词匹配；若工作流已习惯简写，请在后处理节点**映射**到上列四字） |
| `styles` | `string[]` | **可多个**；App 中风格为**多选** | **仅**这 5 个：`居家`、`运动`、`正式`、`通勤`、`休闲`（**已废弃**旧五类：`简约`、`商务`、`复古` 等；App 对旧值有兼容映射，但**新出参请只用新表**，避免空字段） |

**与更旧版文档/工作流的对比**：若你的提示词里仍写「风格：简约、商务、休闲、复古、运动」或示例 `"styles": ["简约"]`，必须整体替换为**上表**；**季节**若写「可填春/夏」建议改为**明确输出四季全称数组**，并允许 `length > 1`（如 `["春季","秋季"]`）。

### 1.2 优化点

- 输出可校验、可入库、与衣帽库「六类 + 多选类型 + 多选关键属性」一致。
- 便于后续**穿搭推荐**工作流使用同一套标签体系。

---

## 2. 输入（在 Coze 中显式声明）

工作流应能拿到以下**至少一项**（推荐全部）：

| 输入名 | 类型 | 必填 | 说明 |
|--------|------|------|------|
| `image` / 图片 | 图片或 URL | 是 | 待识别的主图（或原图） |
| `household_id` | string (UUID) | 强烈建议 | 用于拉取/对齐本家庭 `garment_taxonomy`；若由 App 传入整份目录则可代替 HTTP |
| `taxonomy_data` | object (JSON) | 条件 | **推荐**：由上游 HTTP 节点或 App 传入，等价于 `garment_taxonomy.data` |
| `locale` | string | 否 | 如 `zh-CN`，影响中文描述，不改变键名 |

### 2.1 `taxonomy_data` 结构

键为**六大类**之一：`衣服`、`裤子`、`外套`、`鞋子`、`包`、`配饰`。每类：

```json
{
  "衣服": {
    "types": ["T恤", "衬衫"],
    "key_attributes": ["圆领", "短袖"]
  },
  "裤子": { "types": [], "key_attributes": [] }
}
```

若某次调用**没有** `taxonomy_data`：在提示词中写明「仅使用下方静态默认表」（可将 `docs/property_2.0.md` 的列表贴入），并说明**不要发明**表中不存在的值。

---

## 3. 输出（必须可解析为单一 JSON 对象）

**根对象键名用英文、蛇形**（下表为主键；别名列见第 4 节，App 亦支持）。

| 键 | 类型 | 必填 | 说明 |
|----|------|------|------|
| `category` | string | **是** | **六类之一，必须完全一致**：`衣服`、`裤子`、`外套`、`鞋子`、`包`、`配饰` |
| `garment_type_tags` | string[] | **是** | **恰好 1 个元素**；必须来自 `taxonomy_data[category].types`（与 `property_2.0` 中该类「衣物类型」用词一致，如「西装外套」不得写作「西装」）。**连衣裙**在「外套」的 types 里，不在「裤子」 |
| `key_attributes` | string[] | 是（可为 `[]`） | 每项必须来自**当前** `category` 在 `property_2.0`（或 `taxonomy_data[category].key_attributes`）中的**关键属性**表；**禁止**把「领型/扣子/图案」等写入此处（例如外套的关键属性**只有**「短款、长款、厚、薄」）；无法从表中确认时返回 `[]` |
| `name` | string | 否 | 简短中文品名/描述性标题；**不对应** `property_2.0` 里的某一条固定枚举。App 中：当未返回或为空 `type_detail` 时，用于**拼接** `typeLine`（与 `fromJson` 一致）；**保存到数据库的 `name`** 在多数情况下由**衣物类型多选**拼接或 `typeLine` 解析而来，**未必**直写大模型 `name`（见第 3.1 节） |
| `type_detail` | string | 否 | 兼容旧版；建议 `"{category} - {name}"`；**禁止**用长文代替 `garment_type_tags` 的职责 |
| `color` | string | 否 | 主色 |
| `material` | string | 否 | 面料 |
| `seasons` | string[] | 否 | 季节，**可多项**；**必须是 JSON 数组**（如 `["春季","夏季"]`）。**优先**用「春季/夏季/秋季/冬季」四字，与 App `addSeasons` 一致；**禁止**写成单个字符串 |
| `styles` | string[] | 否 | 风格，**可多项**；**必须是 JSON 数组**（如 `["通勤","休闲"]`），且每项须属于**固定 5 项**：`居家`、`运动`、`正式`、`通勤`、`休闲`（勿与 `key_attributes` 混用） |
| `warmth` | **number**（float） | 否 | **0–1 之间的小数**，表示主观「保暖/厚度」滑条；**禁止**填中文「薄」「厚」等——「薄/厚」若符合关键属性表，应写在 **`key_attributes`** 里，**不要**填进 `warmth`。不确定时**省略或 null**，勿把 `warmth` 当文字段用 |
| `size_label` | string | 否 | 尺码 |
| `wash_status` | string | 否 | 如与 App 一致：`可直接穿着` 等 |
| `confidence` | number | 否 | 0–1 置信度 |
| `master_image_base64` | string | 否 | 若本工作流出抠图主图 |
| `master_mime_type` | string | 否 | 如 `image/png` |

**工作流最后一步**应输出**一个** JSON。若平台习惯包一层，允许外层为 `{ "data": { ... } }` 或 `{ "result": { ... } }`（App 支持从 `data` / `result` / `output` 解包）。

**若服务端用 Pydantic（如 `ClothRecognitionOutput`）**：`garment_type_tags`、`key_attributes`、`seasons`、`styles` 在 schema 中均为 **list[str]**。大模型若输出 **字符串** 会导致 **HTTP 500**（例：`Input should be a valid list` / `input_type=str`）。**正确**：`"styles": ["休闲"]`；**错误**：`"styles": "休闲"`。代码节点可做一次归一化：若某字段是 `str`，则包成 `[str]` 再入模。（**2026 起** `styles` 的合法项见上表 5 项，勿再输出已废弃的 `简约` 等作**首选**。）

**`warmth`（服务端常 `float()`）**：必须是**数字**（如 `0.35`）。若模型把「薄/厚」写进 `warmth`，Python 会 `ValueError: could not convert string to float: '薄'` 并 500。后端可在 `cloth_recognition_node` 对非数字的 `warmth` **置为 `None`** 或**映射**为 0~1，但**以提示词约束优先**，避免大模型往数字字段塞中文。

### 3.1 `name` 在 App 中对应什么

- **JSON 里的 `name`**：自由文本，**不是**「衣物类型/关键属性」中的某一个固定词。模型字段见 `lib/data/models/garment_recognition_result.dart`：当 **`type_detail` 为空** 且能拿到 `category` 时，会用 `"{category} - {name}"` 作为 `typeLine` 兜底；若 **`type_detail` 有值，则不会**用 `name` 去拼 `typeLine`。
- **数据库表 `garments.name`**：添加/保存时由 `_derivedGarmentName()`（`lib/features/wardrobe/wardrobe_pages.dart`）决定：**若本次识别返回的 `name` 非空，且用户尚未改动「衣物类型」多选（与识别落表时的类型集合一致），则 `garments.name` 使用识别 `name`；** 若用户**增删**了类型标签，则**改回**用类型标签的「、」拼接，以免标题与多选不一致。

### 3.2 为何 `material` / `seasons` / `styles` 等可能全是 `null`

- 这些键在 `GarmentRecognitionResult` 中均为**可选**；大模型在提示词未**强制**、或**无法**从图判断、或**无法映射到 App 内枚举**时，常省略，解析后即 `null` 或空数组。
- 若希望**减少空值**：在提示词中要求「能推断则必填」并**列出与 App 一致的枚举**（`addSeasons` = `春季|夏季|秋季|冬季`；`addStyles` = `居家|运动|正式|通勤|休闲`；见 `lib/shared/mock/mock_data.dart`）；**材质**需能落到 `garmentMaterialOptions` 的某一标签，否则 App 的 `_matchOptionLabel` 可能仍不采纳。

### 3.3 易错样例：套装、西装与「仅一词」

- **不要**把独立词「**西装**」当作 `types` 中的合法项：目录与 `property_2.0` 中的用语是「**西装外套**」（或根据款式选「**休闲外套**」等**完整**类型名）。短款粉外套若偏日常/礼服感而非正装两件套，通常标「**休闲外套**」比「**西装**」更贴切；**禁止**用口语简称冒充类型标签。
- **两件套/礼盒装**（上装+连衣裙等）：`garment_type_tags` **只输出 1 个**——选**最符合主视觉/主件**的一个目录类型（如更突出连衣裙则 `["连衣裙"]`，更突出上装则 `["休闲外套"]` 等），**不要**在数组里并列两种主类型；另一件由用户在 App 里补选类型。
- **外套的 `key_attributes`** 仅能为「短款、长款、厚、薄」的子集。像「翻领、双排扣、印花」属**衣服**类或自由描述，**不能**写进**外套**的 `key_attributes`；此类信息可放在 `name` / `type_detail` 文案中，或留空，由用户在前端按「衣服」类去标（若单件是连衣裙则类型选连衣裙）。

---

## 4. 与 App 对齐的别名字段（可选）

可与英文主键**二选一或并存**（`GarmentRecognitionResult.fromJson` 会读）：

| 别名 | 等同 |
|------|------|
| `大类` | `category` |
| `衣物类型` | `garment_type_tags`（**数组**） |
| `关键属性` | `key_attributes`（**数组**） |
| `typeDetail` | `type_detail` |
| `名称` / `title` | `name` |
| `颜色` / `colour` | `color` |
| `材质` / `面料` | `material` |
| `季节` | `seasons` |
| `风格` | `styles` |
| `温暖度` | `warmth` |
| `主图_base64` | `master_image_base64` |
| `主图_mime_type` | `master_mime_type` |

建议最终**合并为一套英文主键**再输出。

---

## 5. 系统 / 工作流主提示词（可粘贴到 Coze）

```text
你是 FitGenie 衣物识别模块。只根据用户上传的图像做判断，并输出**一个 JSON 对象**（不要 Markdown 解释，不要多余正文）。

【输入约定】
- 你会在上下文中看到本家庭衣物目录 taxonomy_data（或等价文本）：其结构为 6 个分类键「衣服、裤子、外套、鞋子、包、配饰」，每个分类下有 "types"（衣物类型候选项）与 "key_attributes"（关键属性候选项）。
- 若未提供 taxonomy_data，则仅使用系统提供的与 docs/property_2.0.md 一致的默认候选项表，且**不得**自造新词作为 garment_type_tags 或 key_attributes 的**数组元素**。

【分类铁律】
- 字段 category 只能是这六个字之一：衣服、裤子、外套、鞋子、包、配饰。禁止输出「上装、上衣、鞋、包包」等；若脑中是大类，先映射到上述六字之一（例如 鞋/靴子 → 鞋子；上装/上衣 → 衣服）。

【类型标签铁律（garment_type_tags）】
- **必须**是字符串数组，且 **length 恰好为 1**（仅 1 个主类型）。用户稍后在 App 中可自行增选更多类型。
- 这 1 个词必须**逐字**出现在 taxonomy_data[category].types 中；默认表以 property_2.0 为准（例如外套含「西装外套、休闲外套、连衣裙…」**不含**独立词条「西装」）。**禁止**用「西装」代替「西装外套」：二者视为不同，前者视为非法缺字。
- 连衣裙属于「外套」的 types，不属于「裤子」。
- 若图为**两件套/礼盒/上装+裙**且只能选一个 category：在「外套」下只选**一件主件**对应的一个 type（如更突出连衣长裙则 `["连衣裙"]`；更突出短外套且偏日常可 `["休闲外套"]`），**不要**在数组中并列两个类型词。

【关键属性铁律（key_attributes）】
- 每一项必须**逐字**出现在 taxonomy_data[category].key_attributes 中。以 property_2.0 为例：**外套**的关键属性**仅有**「短款、长款、厚、薄」—只从中选 0~4 个，或 []。**禁止**输出「翻领、双排扣、印花、V领、纽扣」等任何不在该表中的词（那些属于**其他 category** 或应写在 name/type_detail，而非 key_attributes）。

【与旧版兼容】
- 可输出 type_detail 字符串，建议为「{category} - {简洁中文名}」；**不得**用长文代替 **garment_type_tags[0]** 的单一主类型。
- 可输出 name 作为**简短**中文描述/品名；不得把表外词塞进 garment_type_tags 或 key_attributes。

【其他字段】
- 颜色：尽量填。`seasons` 与 `styles` 若填写，**必须**是 **JSON 字符串数组**；`seasons` 每项优先为 `春季|夏季|秋季|冬季`（**可多个**，如 `["春季","秋季"]`）；`styles` 每项**只能**为 `居家|运动|正式|通勤|休闲` 之一（**可多个**）。**禁止**写成单字符串（错误示例：`"styles": "休闲"` 而非数组）。可省略或 `[]`。
- **warmth**：若填写，**只能是 0~1 的小数**（如 `0.2` 偏薄款感、`0.8` 偏厚/保暖）。**绝对禁止**把 `warmth` 写成 `薄`、`厚` 等字——**薄/厚**应出现在 **`key_attributes`**（外套时），**不要**塞进 `warmth`，否则服务端会 `float("薄")` 报错。拿不准时省略 `warmth`。
- 材质、尺码、清洗状态、置信度：在能合理推断时填写；非常不确定时省略或 null，**不要瞎编**不存在的材料名。

【输出格式】
- 仅输出 JSON。键名优先使用：category, garment_type_tags, key_attributes, name, type_detail, color, material, seasons, styles, warmth, size_label, wash_status, confidence, master_image_base64, master_mime_type（无则不要编造 base64）。
```

---

## 6. 建议在 Coze 中配置的节点

1. **开始**：入参里声明 `household_id`、图片；可选从 App 传 `taxonomy_data`（由 App 调 Supabase 后写入工作流变量最省事）。
2. **HTTP（可选）**：`GET /rest/v1/garment_taxonomy?household_id=eq.{uuid}&select=data`（需合法 JWT 或服务端密钥），将 `data` 写入变量 `taxonomy_data`，再拼进第 5 节提示词。
3. **大模型 / 万象节点**：用第 5 节提示词 + 图片输入。
4. **结束 / 代码节点**：将模型输出**解析为合法 JSON**；可做强校验：`garment_type_tags.length === 1`、其元素在 `types` 白名单中、`key_attributes` 的每一项在 `key_attributes` 白名单中，非法项剔除或让模型重试（避免「西装」等简称入库）。

---

## 7. 相关文档

- 属性清单：`docs/property_2.0.md`
- Coze/Supabase 对接摘要：`docs/coze_garment_taxonomy.md`
- App 解析逻辑：`lib/data/models/garment_recognition_result.dart`
- 让 Coze 内「工作流改造助手」按同一约定生成节点：`docs/coze_workflow_modification_agent_prompt.md`

---

## 8. 下一步

- 在 Coze 中先跑通「仅文字 + 固定 taxonomy_data」的 JSON 出参，再接入真实图片与 HTTP 拉表。
- 用 App 实机识别一条，确认返回被 `fromJson` 正确解析；必要时对照 Logcat 与网络返回 body。

### 8.1 其他可优化点

- **后处理强校验**：若模型仍输出 2 个 `garment_type_tags`，代码节点**只保留第一个**并打日志，或回退到重试/默认。
- **与家庭目录同步**：线上 `garment_taxonomy` 若曾自定义类型名，**以传入的 `taxonomy_data` 为准**（property_2.0 仅作无目录时的默认）。
- **减少 null**：若产品希望材质/季节几乎总有值，需在工作流中给出**与 App 选项一致的**枚举并写进提示词，并说明无法判断时的默认值策略。**季节、风格在 App 中均为多选**；`seasons` / `styles` 允许返回 **1 个或多个**合法值（见第 1.1.1 节）。
- **给 Coze 内「编程改工作流」用的一页式说明**（与旧版差分、要改哪几句提示词）：见同目录 `coze_garment_workflow_update_prompt_for_coze.md`。
- **主图 `master_image_base64`**：若本流程不做抠图，可省略，避免大 payload。
