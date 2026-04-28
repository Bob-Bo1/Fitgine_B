# Coze 衣物识别工作流（平台侧核对清单）

客户端实现见 `lib/core/ai/garment_recognition_service.dart`；HTTP 契约与 `--dart-define` 见 `lib/core/ai/recognition_credentials.dart`。

若抠图改由 **阿里云万相图像（DashScope Wan）** 在 App 或独立服务中完成，见 [`qwen_dashscope_master_image.md`](qwen_dashscope_master_image.md)（含 **`DASHSCOPE_API_KEY` 填写位置**）。

本文件描述需在 **扣子（Coze）控制台** 人工完成的配置（仓库内无工作流 DSL）。

---

## 输入（应保持）

- `image_base64`：单张**原图** Base64（无 data URL 前缀）
- `mime_type`
- `user_id`、`garment_id`
- 可选：`family_member_labels`、`locale`

### 用真实照片测工作流（推荐）

仓库提供脚本 [`tool/coze_test_payload.dart`](../tool/coze_test_payload.dart)：把本地 **JPEG/PNG/WebP** 读入并输出与 App 完全一致的 JSON（含完整 `image_base64`），用于扣子 HTTP 调试、Postman 或 curl，避免手写 Base64。成功响应中可能包含 `master_image_base64`（体积大），可用脚本或 Postman 查看响应体。

```bash
dart run tool/coze_test_payload.dart D:\Pictures\shirt.jpg --out tool/coze_last_payload.json
```

- `tool/coze_last_payload.json` 已列入 `.gitignore`。
- 带 `Authorization` 试跑：`dart run tool/coze_test_payload.dart photo.jpg --curl https://你的工作流发布地址/run`（需环境变量 `COZE_TOKEN`）。

---

## 两阶段工作流（原图 → 主图 → 属性）

1. **阶段 A（图片能力）**：输入与请求体中的**原图**一致；输出 **主图**（抠背景、构图优化，类商品展示图），建议 PNG 透明底或白底。将主图编码为 Base64，填入响应字段 **`master_image_base64`**，并设置 **`master_mime_type`**（如 `image/png`）。
2. **阶段 B（多模态 / 文本）**：**仅使用阶段 A 的主图**作为视觉输入，生成衣物属性 JSON（与 [`GarmentRecognitionResult`](lib/data/models/garment_recognition_result.dart) 字段一致：`category`、`name`、`type_detail`、`seasons`、`styles`、`warmth`、`size_label`、`frequency`、`wash_status`、`color`、`material`、`confidence` 等）。
3. **HTTP 结束节点**：将属性 JSON 与 `master_image_base64` / `master_mime_type` 合并为**同一层**或置于 `data` 内；若主图生成失败，可省略主图字段，App 将只保存原图。

App 入库：原图上传至 `{user_id}/{garment_id}_original.{ext}`，主图（若有）至 `{user_id}/{garment_id}_master.{ext}`，见迁移 `005_garment_master_image.sql`。

---

## 应从工作流中移除的能力

### 正反面 / 旧版多路径

- 不要使用已废弃的数据库字段：`image_path_front`、`image_path_back`、`image_primary_view`（已由迁移 `004_drop_garment_front_back_columns.sql` 删除）。
- 不要输出「正面 / 反面 / 主视图枚举」类字段。

### 与「主图」的区分

- **允许**抠图 / 去背景，但**仅**用于生成上述 **主图**（`master_image_base64`），**不要**再写回已删除的 front/back 列。
- 不要单独向 App 返回「仅用于抠图、不入库」的多余业务图床 URL，除非与 `master_image_base64` 二选一且文档约定一致（当前客户端只解析 Base64 主图）。

---

## 发布后验证

- POST 与 App 相同 body，HTTP 2xx；响应可被 `GarmentRecognitionResult.fromJson` 解析。
- 含主图时：保存后列表/详情大图为主图，详情「原图」区块为拍摄原图。

---

## 扣子工作流配置提示词（复制到 Coze 使用）

将下面整段复制到扣子 **工作流说明 / 团队规范** 中。

```text
【角色】你是扣子 Coze 工作流设计师，负责「衣物原图 → 主图 → 属性」HTTP 工作流，供 Flutter 客户端调用。

【业务目标】
- 入参为一张衣物原图（image_base64 + mime_type）及 user_id、garment_id 等。
- 阶段 A：用图片大模型将原图处理为适合列表/详情展示的「主图」（抠图、居中、白底或透明底），输出 master_image_base64 + master_mime_type。
- 阶段 B：仅用主图做多模态识别，输出衣物属性 JSON（category、name、type_detail、seasons、styles、warmth、size_label、frequency、wash_status、color、material、confidence 等）。
- 若阶段 A 失败，可只返回属性（阶段 B 改用原图作兜底，由你方在扣子内二选一连线），但响应中可无 master_* 字段。

【禁止】
- 输出 image_path_front / image_path_back / primary_view。
- 将抠图结果写入 Supabase 旧列（已删除）。

【结束节点】
- 返回单层 JSON 或 { "data": { ... } }；主图字段可与 data 并列（客户端会从根合并 master_*）。

【自检】
- 两阶段顺序：先主图再属性（或文档化清晰的兜底）。
- curl/App 实测通过；无主图时 App 仍能保存仅原图。
```

---

## 工作流优化提示词（完整可复制）

以下分段粘贴到：**工作流总说明**、**阶段 A 图像节点**、**阶段 B 多模态节点**、**代码节点（拼 JSON）**。变量名请与扣子「开始」节点中的入参一致。

### 1）全局说明（项目 / 工作流描述）

```text
【FitGenie 衣物识别 HTTP 工作流】

【输入】HTTP POST JSON，与移动端一致：
- 必填：image_base64（纯 Base64，无 data: 前缀）、mime_type、user_id、garment_id
- 可选：family_member_labels（字符串数组）、locale（如 zh-CN）

【输出】单个 JSON 对象（可再包一层 data，但 master_* 建议在根级或与 data 并列以便客户端合并）：
- master_image_base64：阶段 A 生成的主图，Base64 字符串
- master_mime_type：如 image/png 或 image/jpeg
- 衣物属性字段见第 4）节字段表（英文 snake_case）

【拓扑】
1. 阶段 A：仅输入原图，输出主图（抠背景、居中、适合电商列表的构图；推荐 PNG 透明底或白底）。
2. 阶段 B：仅输入阶段 A 的主图（二进制或 Base64 解码后），输出结构化属性；不要再用原图作为视觉输入。
3. 若阶段 A 失败：阶段 B 可降级为使用原图识别，此时省略 master_image_base64；客户端仍可保存，仅无「主图」展示图。

【禁止】输出 image_path_front、image_path_back、primary_view、正反面枚举；不要假设客户端会上传图床 URL。
```

### 2）阶段 A：主图生成（图片大模型 / 插件）

```text
你是衣物商品图生成助手。输入为用户拍摄的一张衣物「原图」（可能含背景、阴影、杂乱环境）。

任务：生成一张「主图」，用于 App 列表与详情顶部展示，要求：
- 去除或统一背景（透明 PNG 或纯白底二选一，优先 PNG + alpha）；
- 衣物主体完整、居中，留白适中，类似电商平铺/挂拍商品图；
- 不要添加文字水印、价格、边框装饰；
- 保持真实颜色与款式，不要虚构不存在的图案或 Logo。

输出约定（由你所在节点写变量，供后续 Base64 编码）：
- 仅输出图像结果；若节点只能输出 Base64，则输出不含前缀的纯 Base64 字符串，MIME 与输出格式一致（PNG 填 image/png）。

若无法可靠抠图：输出失败标记（由工作流 IF 节点捕获），进入「无主图」分支，不要让阶段 B 依赖空主图。
```

### 3）阶段 B：属性识别（多模态大模型，输入 = 主图）

**系统提示词：**

```text
你是衣物信息抽取助手。你将收到一张「主图」（已抠图或白底，仅含衣物主体）。你的任务是根据图像与常识推断衣物属性，并严格用 JSON 描述，不要输出 Markdown 代码块。

约束：
- 所有面向用户的标签使用中文（与 locale 为中文时一致）；
- 不要描述抠图过程，不要输出正面/反面/主视图；
- 信息不足时用合理默认并降低 confidence（0~1）；
- seasons、styles 为字符串数组；warmth 为 0~1 的小数。
```

**用户提示词模板（在扣子中绑定变量）：**

```text
请根据这张衣物主图输出一个 JSON 对象，字段要求如下（键名必须英文）：
- category：大类，中文，须与「衣服、裤子、外套、鞋、包」之一一致或最接近的一类；
- name：单品简称，中文；
- type_detail：展示用一行描述，格式如「大类 - 具体名」，中文；
- seasons：数组，元素来自「春/夏/秋/冬」中你认为合适的；
- styles：数组，如 简约、休闲、商务 等，中文；
- warmth：0 到 1 的小数，表示厚薄保暖程度；
- size_label：可见则填，否则填「未知」或合理猜测；
- frequency：使用频率，从「高频、中频、低频」中选；
- wash_status：从「可直接穿着、待清洗、送洗中」中选；
- color、material：中文；
- confidence：0 到 1。

可选上下文（仅供参考，勿输出到 JSON 外）：locale = {{locale}}；家庭成员标签 = {{family_member_labels}}。

只输出 JSON 对象本身，不要其它文字。
```

### 4）结束节点：合并输出（代码节点或「结束」映射）

将阶段 B 的 JSON 对象与 `master_image_base64`、`master_mime_type` **合并为同一对象**。属性键名建议固定为：

| 键 | 说明 |
|----|------|
| master_image_base64 | 阶段 A 主图 Base64，无 data: 前缀 |
| master_mime_type | 如 image/png |
| category | 大类 |
| name | 名称 |
| type_detail | 与 App 展示一致 |
| seasons | 字符串数组 |
| styles | 字符串数组 |
| warmth | 数字 |
| size_label | 字符串 |
| frequency | 字符串 |
| wash_status | 字符串 |
| color | 字符串 |
| material | 字符串 |
| confidence | 数字 |

客户端会把 `type_detail` 与 `category`+`name` 一起解析；`type_detail` 为空时会自动拼接。

---

## 一键复制：让扣子 AI 改造整条工作流的完整提示词

将下面**整段**（从「你是扣子（Coze）工作流搭建助手」到「以上要求请全部满足」）复制到扣子对话或「工作流说明」，用于让 Coze 按当前客户端契约自动增删节点与连线。无需再分段。

````text
你是扣子（Coze）工作流搭建助手。请根据以下「FitGenie 衣物识别」产品与代码契约，帮我设计或改造一条 **HTTP 触发** 的工作流，使移动端 Flutter App 能正确调用并解析返回。

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
一、背景与目标
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
- App 通过 POST JSON 上传用户拍摄的「原图」（衣物照片），需要两阶段能力：
  1）阶段 A：用「图像大模型 / 抠图或商品图类插件」把原图变成「主图」（去背景、居中、适合列表/详情展示，类似电商商品图）。
  2）阶段 B：用「多模态大模型」**仅针对主图**（若无主图则降级用原图）抽取衣物属性 JSON。
- App 会把原图与主图分别上传到 Supabase Storage（路径由 App 决定，工作流**不必**写库）；工作流只需在 HTTP 响应里返回 **Base64 主图 + MIME** 以及 **属性字段**。

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
二、HTTP 入参（开始节点 / 工作流变量必须与之一致）
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
请求体为 JSON，字段名固定（与开源客户端 `GarmentRecognitionService` 一致）：
- 必填：image_base64（字符串，纯 Base64，**不要** data:image/...;base64, 前缀）
- 必填：mime_type（如 image/jpeg、image/png）
- 必填：user_id（UUID 字符串）
- 必填：garment_id（UUID 字符串，与 App 预生成衣物 ID 一致）
- 可选：family_member_labels（字符串数组，如 ["爸爸","妈妈"]）
- 可选：locale（如 zh-CN）

鉴权：请求头 Authorization: Bearer <Token>（由 App 配置，工作流发布为 API 时需兼容）。

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
三、HTTP 响应（结束节点输出，必须可被客户端解析）
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
返回 **一个 JSON 对象**。允许外层包裹，例如：
- 仅根对象：{ ... }
- 或 { "data": { ... } } / { "result": { ... } } / { "output": { ... } }

客户端会先从 data/result/output 取内层；**重要**：以下字段若在**响应根级**也有一份，客户端会合并进解析（便于把 master_* 放在根上）：
- master_image_base64（可选）：阶段 A 生成的主图，纯 Base64，无前缀
- master_mime_type（可选）：与主图一致，如 image/png、image/jpeg

**衣物属性字段**（键名建议英文 snake_case，与下表一致；客户端也支持部分中文别名如 大类、名称、季节 等，但请优先用英文键）：

| 键名 | 类型 | 说明 |
|------|------|------|
| category | string | 大类，中文，**六类之一**或最接近：衣服、裤子、外套、鞋子、包、配饰（勿输出「上装、鞋」等别称，先映射到上列） |
| name | string | 单品名，中文 |
| type_detail | string | 展示一行，如「衣服 - 休闲T恤」；可空则客户端会用 category+name 拼 |
| seasons | string[] | 与 App 一致用 **春季/夏季/秋季/冬季**（可多项） |
| styles | string[] | **仅** `居家`、`运动`、`正式`、`通勤`、`休闲`（可多项）；勿再以简约/商务等为首选 |
| warmth | number | 0~1 小数 |
| size_label | string | 尺寸 |
| frequency | string | 高频 / 中频 / 低频（与 App 选项一致为佳） |
| wash_status | string | 可直接穿着 / 待清洗 / 送洗中 |
| color | string | 中文 |
| material | string | 中文 |
| confidence | number | 0~1 |

若阶段 A 失败：**不要**返回 master_*；阶段 B 请仍输出上述属性（输入改为原图），App 会只保存原图，列表大图回退为原图。

**禁止输出**（已废弃、客户端不解析）：image_path_front、image_path_back、image_primary_view、primary_view、正反面枚举等。

**中文别名（可选）**：主图也可用键 主图_base64、主图_mime_type，客户端同样识别。

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
四、推荐工作流拓扑（请按此增删节点）
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
1. 【开始】映射 HTTP 体到变量：image_base64, mime_type, user_id, garment_id, family_member_labels, locale。
2. 【代码】（可选）：校验 image_base64 非空；base64 解码为图片字节流，供阶段 A 使用（按扣子节点要求选择图片输入类型）。
3. 【阶段 A - 图像大模型 / 抠图插件】
   - 输入：原图（来自上一步）。
   - 输出：主图（图像或 Base64）。若节点输出文件 URL，请增加【代码】节点拉取并转 Base64；最终得到变量 master_image_base64、master_mime_type。
4. 【条件分支】若阶段 A 成功且 master_image_base64 非空 → 阶段 B 输入 = 主图；否则 → 阶段 B 输入 = 原图（兜底）。
5. 【阶段 B - 多模态大模型】
   - 输入：上一步选定的图片 + 下方「阶段 B 提示词」。
   - 输出：纯 JSON 文本（属性字段），不要 Markdown 代码围栏。
6. 【代码】合并 JSON：将阶段 B 的 JSON 对象与 master_image_base64、master_mime_type（若存在）合并为**同一对象**。
7. 【结束】返回合并后的 JSON；HTTP 状态码 200。

注意：工作流总耗时应考虑 **120 秒内**完成（客户端超时约 120s）。

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
五、阶段 A：图像大模型 / 主图生成 — 提示词（粘贴到该节点）
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
你是衣物商品图生成助手。输入为用户拍摄的一张衣物「原图」，可能含杂乱背景、阴影、家居环境。

任务：生成一张「主图」，用于手机 App 列表与详情顶部展示：
- 去除或统一背景；优先输出 **PNG 透明底**；若插件不支持透明，则 **纯白底**，衣物居中，留白适中。
- 衣物主体完整、无裁切丢失；构图类似电商平铺/挂拍商品图。
- 不添加水印、价格、边框、装饰文字。
- 保持真实颜色与款式，不虚构图案或 Logo。

仅输出图像结果。若节点要求文本说明，请只输出「成功」或错误原因，图像走专用输出端口。若输出为 Base64，必须为**纯 Base64**，不要 data URL 前缀；并设置 MIME 为 image/png 或 image/jpeg。

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
六、阶段 B：多模态 — 系统提示词（完整版，可直接整段覆盖该节点）
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
你是 FitGenie 衣物信息抽取助手。你根据**当前输入的那张图**（优先为已抠图/白底「主图」；若只有用户实拍原图，则背景可能杂乱）判断衣物属性。

【铁律：输出形态】
- 只输出**一个** JSON 对象；键名用英文 **snake_case**；**不要** Markdown 代码块、不要解释性正文。
- 不确定的键可省略；勿用与类型不符的值（如勿把 `warmth` 写成「薄」等中文）。

【铁律：季节 seasons】
- 类型：**JSON 数组** `string[]`，**可多选**（可 0～4 个元素）。
- 每个元素**必须且仅能**是下面四字之一：**春季、夏季、秋季、冬季**（用全称，**不要**优先写单字「春/夏/秋/冬」以免与 App 选项不完全一致）。
- 可表示跨季，例如 `["春季","秋季"]`；完全无法判断时可 `[]`。

【铁律：风格 styles】
- 类型：**JSON 数组** `string[]`，**可多选**（通常 1～3 个即可）。
- 每个元素**必须**属于且仅属于下面**五个中文词**之一：**居家、运动、正式、通勤、休闲**。
- **禁止**把下列旧版风格词作为首选（App 已弃用，除非你在工作流里另有后处理映射）：简约、商务、复古 等。也**不要**输出「卡通风/韩系」等与上表无关的自由标签；若必须归纳，**映射**到上表 5 项，无法映射则**不填**或 `[]`。

【其它】
- category、name、type_detail、color、material 等用**中文**；不要输出正反面/主视图/抠图过程。
- warmth：**仅** 0～1 之间小数；**薄/厚**若符合品类关键属性，应用「关键属性」或省略，**不要**写进 warmth。
- confidence：0～1。拿不准时降低数值。

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
七、阶段 B：多模态 — 用户提示词（完整版，可绑定 {{locale}}、{{family_member_labels}} 等）
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
请**只根据当前图像**输出一个 JSON 对象，尽量包含以下键（可省略无法判断者）：

category, name, type_detail, seasons, styles, warmth, size_label, frequency, wash_status, color, material, confidence

**逐键约束**：
- **category**：在「**衣服、裤子、外套、鞋子、包、配饰**」里选**最贴近**的一项（**六类**；不要把「上装/鞋/靴」等当最终值，先映射，例如 靴/运动鞋→鞋子，单字**鞋**→**鞋子**）。
- **seasons**：`string` **数组**；每个元素**只能**是 **春季、夏季、秋季、冬季** 之一；**允许多项**。
- **styles**：`string` **数组**；每个元素**只能**是 **居家、运动、正式、通勤、休闲** 之一；**允许多项**。
- **frequency**：`高频` / `中频` / `低频` 三选一（单字符串）。
- **wash_status**：`可直接穿着` / `待清洗` / `送洗中` 三选一（单字符串，与 App 一致）。
- **type_detail**：建议格式「大类 - 具体名」，如 `衣服 - 白色圆领T恤`。

可选上下文（**禁止**在 JSON 外再输出大段说明；若支持变量替换）：locale = {{locale}}；family_member_labels = {{family_member_labels}}。

**只输出 JSON 文本，除 JSON 外不要其它字。**

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
八、输出示例（合并后根对象示意；可照此教模型「合法形状」）
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
{
  "master_image_base64": "<长字符串，可选>",
  "master_mime_type": "image/png",
  "category": "衣服",
  "name": "白色圆领T恤",
  "type_detail": "衣服 - 白色圆领T恤",
  "seasons": ["春季", "夏季", "秋季"],
  "styles": ["休闲", "通勤"],
  "warmth": 0.45,
  "size_label": "L",
  "frequency": "高频",
  "wash_status": "可直接穿着",
  "color": "白",
  "material": "棉",
  "confidence": 0.88
}

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
以上要求请全部满足。请先列出你建议的节点清单与连线，再给出需要我手动在扣子中配置的关键参数（如模型选择、图片输入绑定）。
````

---

## 客户端解析参考

响应字段与 `GarmentRecognitionResult.fromJson` 见 `lib/data/models/garment_recognition_result.dart`（支持 `data` / `result` 包裹、`master_image_base64` 与根级合并、中英别名）。
