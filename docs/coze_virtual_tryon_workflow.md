# 扣子工作流：虚拟试穿成图（独立工作流，与「穿搭推荐」分离）

> 与 `OutfitRecommendationPayload` / 穿搭推荐工作流**并行**：App 在「智能穿搭」出结果、用户点「虚拟试穿」后，**再发第二次 HTTP** 到本工作流。  
> PRD 见：`PRD_穿搭上身效果图与保存.md`。

---

## 一、整体流程（逻辑）

```mermaid
flowchart LR
  A[App: 用户选男/女模] --> B[App: 每件衣签 **https** Storage 链写入 image_url]
  B --> C[POST 本工作流入参]
  C --> D{入参合法?}
  D -- 否 --> E[统一错误 JSON 返回]
  D -- 是 --> F[多模态/生图: 男或女模底图 + 各衣物参考图 + 提示词]
  F --> G{生图成功?}
  G -- 否 --> E
  G -- 是 --> H[输出 1 张成图 URL 或 base64 + 元数据]
  H --> I[App 展示 & 可保存相册]
```

**与穿搭推荐工作流的区别**：本工作流**不**做衣橱选品；**只**消费「已定了的一套衣服」的**图片**与**模特性别**，出**一张**上身效果图。

---

## 二、App 侧责任（入参前）

- 使用当前屏的推荐 `garment[]`，**每件**必须有可展示图（`image_path_master` 优先，否则原图）→ App 调 **Storage 签名 URL**，写入 `items[].image_url`（**须为 `https://`，**多数扣子校验会拒绝 `data:`**）。
- 签名有效期 App 侧已拉长（如 24h），减轻排队后拉图过期；若仍出现 **`Timeout while downloading` …supabase…`，多为扣子机房访问 Storage 慢/不稳，需网络侧或扣子侧换图床/代理，或扩展工作流**另收 base64 字段**（与 https 校验解耦）。
- **任一件无图/签 URL 失败**：不调用本工作流，App **整单失败**（与 PRD 一致）。
- 用户选择 `model_gender`：`male` / `female`，对应**内置**男/女模参考（可在工作流用固定垫图 + 不传出图用户脸替身的提示策略，按你们模型能力定）。

---

## 三、HTTP 调用约定（与穿搭接口可对齐）

- **方法**：`POST`
- **Header**：`Content-Type: application/json`；`Authorization: Bearer <与穿搭一致或独立 PAT，按扣子发布设置>`（以你实际发布为准）
- **Body 形状**（建议固定一层 `payload`，方便与现有 `CozeOutfitRecommendationService` 模式一致、便于扩展）：

```json
{
  "payload": { ... 见下节 "输入 JSON" ... }
}
```

若扣子发布为「直接以根级字段为工作流入参」，可将 `payload` 内对象**展开**为工作流变量，但**文档以 `payload` 为准**，避免与穿搭接口风格分叉过大。

---

## 四、输入 JSON（`payload` 内字段，建议 v1）

| 字段 | 类型 | 必填 | 说明 |
|------|------|------|------|
| `schema_version` | int | 是 | 固定 `1`，便于以后升级 |
| `model_gender` | string | 是 | 枚举：`"male"` \| `"female"`，对应**男/女**通用模 |
| `items` | array | 是 | 非空；**每件衣一条**，顺序可固定为：上装→下装→外搭→…（App 与 PRD 约定顺序，便于提示词） |
| `items[].garment_id` | string | 是 | Supabase `garments.id` |
| `items[].name` | string | 否 | 衣物名，供提示词/日志 |
| `items[].category` | string | 否 | 如 `衣服`/`裤子`，供提示词 |
| `items[].image_url` | string | 是 | **App 侧为 Supabase `https://…` 签名 URL**（ttl 较长）；若扣子仅校验 https，不可用 `data:` |
| `items[].image_slot` | string | 否 | 可选槽位名：`"top"` `"bottom"` `"outer"` `"shoes"` `"bag"` `"acc"` 等，帮助模型知图层（没有也可仅用顺序） |
| `locale` | string | 否 | 默认 `"zh-CN"`，控制提示词语言 |

**示例（仅结构）：**

```json
{
  "schema_version": 1,
  "model_gender": "female",
  "locale": "zh-CN",
  "items": [
    {
      "garment_id": "uuid-1",
      "name": "白衬衫",
      "category": "衣服",
      "image_url": "https://xxx.supabase.co/storage/v1/object/sign/garment-images/...?token=...",
      "image_slot": "top"
    }
  ]
}
```

**整单失败在扣子侧**（与 PRD 一致，可选实现）：

- 若 `items` 为空、或 `image_url` 非 **https**、或条数与业务不符 → 本工作流可直接返回 `ok: false`（避免白花钱）。

**注意：签名链与拉图**

- Coze/万相从公网 **GET `image_url`**，需保证 Storage 对该 URL 可访问且在有效期内。
- 若遇 **拉 Supabase 超时**：考虑图床前移至国内可访问 OSS、或工作流增加 **`image_base64` 入参**（与「必须是 https」的校验分开）。

---

## 五、输出 JSON（工作流**结束节点** / HTTP 响应体，建议 v1）

与穿搭推荐一样，建议**顶层**即可解析，例如：

| 字段 | 类型 | 说明 |
|------|------|------|
| `ok` | bool | 是否生图成功（业务成功） |
| `error_code` | string \| null | 机器可读：`INVALID_INPUT` `FETCH_IMAGE_FAILED` `MODEL_ERROR` `TIMEOUT` `POLICY` `UNKNOWN` |
| `error_message` | string \| null | 人类可读，供 App Toast（勿过长） |
| `result_image_url` | string \| null | 成图**可公网或 App 可下载** 的 https（扣子/OSS/临时链） |
| `result_image_base64` | string \| null | 若万相/节点只出 base64，二选一与 URL；App 可解码再落相册，**MVP 以你们方便为准**（通常 URL 更省端上内存） |
| `meta` | object \| null | 可选：如 `width`、`height`、生图模型版本 |

**成功示例：**

```json
{
  "ok": true,
  "error_code": null,
  "error_message": null,
  "result_image_url": "https://.../tryon-xxx.png",
  "result_image_base64": null,
  "meta": { "model": "wanx-xxx" }
}
```

**失败示例：**

```json
{
  "ok": false,
  "error_code": "FETCH_IMAGE_FAILED",
  "error_message": "第 2 件衣物图片无法拉取，请重试或检查网络",
  "result_image_url": null,
  "result_image_base64": null
}
```

**约定**：`ok === true` 时 **必须** 给出 `result_image_url` 或 `result_image_base64` 之一。

---

## 六、扣子画布内**建议**节点顺序（可裁剪）

1. **开始（HTTP/对话）** → 解析 `payload`。
2. **校验**：`model_gender`、`items.length`、`image_url` 格式；不通过则 **结束** 并拼失败 JSON（不走生图付费）。
3. **（推荐）多图预检**：`HTTP 获取` 或 代码节点 对每条 `image_url` 做 `HEAD/GET` 看是否 200；任一失败则 `FETCH_IMAGE_FAILED` + 整单失败（与 PRD 一致）。
4. **生图**（大模型/插件/子工作流）：  
   - 输入：男或女**固定垫图/姿态参考** + 多参考图 + 固定「穿搭合成/虚拟试穿」系统提示。  
   - 输出：单张图（URL 或 base64，写回变量）。
5. **（若需要）** 转存到你们 OSS / 扣子弹窗存储，得到**稳定可下载的** `result_image_url`（避免 base64 过大）。
6. **结束** → 输出 JSON 与上表字段对齐。

> 生图用 **通义万相** 或 Coze 自带图像类插件，在画布里配置即可，本文件不绑定具体节点名。

---

## 七、与 App 联调检查清单

- [ ] 同一份 `payload` 在 Coze 调试台可跑通。
- [ ] 使用**真实** Supabase 刚签的 URL（与 App 同参数）拉图成功。
- [ ] 超时时间 ≥ App `http.Client` 超时（建议 60–120s，与穿搭可区分）。
- [ ] 失败时 `ok: false` 且**无**成图 URL，避免半成功。
- [ ] 输出 JSON 与 Dart `tryParse` 字段名**完全一致**（可另建 `VirtualTryonResult` 类）。

---

## 八、App 侧实现（仓库内路径）

| 角色 | 路径 |
|------|------|
| 凭证（`VIRTUAL_TRYON_*`） | [lib/core/ai/virtual_tryon_credentials.dart](lib/core/ai/virtual_tryon_credentials.dart) |
| 组装 `payload` + 签 Storage URL | [lib/core/ai/virtual_tryon_payload.dart](lib/core/ai/virtual_tryon_payload.dart) |
| HTTP `POST` | [lib/core/ai/coze_virtual_tryon_service.dart](lib/core/ai/coze_virtual_tryon_service.dart) |
| 响应模型 | [lib/data/models/virtual_tryon_result.dart](lib/data/models/virtual_tryon_result.dart) |
| 全屏结果 + 保存相册（`gal`） | [lib/features/outfit/try_on_page.dart](lib/features/outfit/try_on_page.dart) |
| 入口：穿搭结果 + 男/女模 + 路由参数 | [lib/features/outfit/outfit_pages.dart](lib/features/outfit/outfit_pages.dart)（`TryOnRouteArgs` 见 [outfit_route_args.dart](lib/features/outfit/outfit_route_args.dart)） |
| 密钥与合并进 `recognition_runtime` | [tool/recognition_secrets.json](tool/recognition_secrets.json)（勿提交真 Key） |

---

## 九、已部署 HTTP 端点（`*.coze.site` 联调）

以下为当前**已发布**工作流在扣子侧的调用方式（与第五节字段语义一致；若平台 schema 里把部分字段标成 `object`，实际响应里多为**字符串**或 **null**，以**运行时 JSON 为准**）。

| 项 | 值 |
|----|-----|
| **方法** | `POST` |
| **URL** | `https://tpzj6qwjvw.coze.site/run` |
| **Header** | `Content-Type: application/json`；`Authorization: Bearer <工作流发布 Token 或 PAT>` |
| **Body 根级** | 必填：`**payload**` 为**对象**（与第四节「输入 JSON」一致，不要包成字符串，除非该发布明确只收 string） |

**响应**（与发布配置对齐，供 App 解析）：

| 字段 | 说明 |
|------|------|
| `ok` * | `boolean`，是否生图/业务成功 |
| `error_code` | 失败时的机器可读码；成功时常见 `null` 或空 |
| `error_message` | 失败时人类可读信息 |
| `result_image_url` | 成图可访问 URL；成功时二选一或并存 |
| `result_image_base64` | 成图 base64；大字段时注意超时与端上内存 |
| `meta` | 可选，模型版本等 |

**`curl` 最小示例**（`YOUR_TOKEN` 换为实际 Token；`image_url` 请换为**你们可拉取**的 `https` 图链，见「拉图超时」相关说明，勿用易超时的外网图床作长期联调）：

```bash
curl --location --request POST "https://tpzj6qwjvw.coze.site/run" \
  --header "Authorization: Bearer YOUR_TOKEN" \
  --header "Content-Type: application/json" \
  --data-raw "{
  \"payload\": {
    \"schema_version\": 1,
    \"model_gender\": \"female\",
    \"locale\": \"zh-CN\",
    \"items\": [
      {
        \"garment_id\": \"dev-top-1\",
        \"name\": \"上装\",
        \"category\": \"衣服\",
        \"image_url\": \"https://httpbin.org/image/png\",
        \"image_slot\": \"top\"
      },
      {
        \"garment_id\": \"dev-bottom-1\",
        \"name\": \"下装\",
        \"category\": \"裤子\",
        \"image_url\": \"https://httpbin.org/image/jpeg\",
        \"image_slot\": \"bottom\"
      }
    ]
  }
}"
```

- **不要**在仓库/聊天里**提交**真实 Token。  
- 若更换发布域名或工作流，只改 **URL** 与**请求体**映射，**第四节契约**不变。  
- 环境变量建议：`VIRTUAL_TRYON_COZE_URL=https://tpzj6qwjvw.coze.site/run`（与穿搭推荐分 Key）。

**`Authorization: Bearer` 里的 Token 从哪里来、写到哪里？**

| 场景 | 做法 |
|------|------|
| **Token 来源** | 扣子 **工作流发布** 页（或 **个人访问令牌 PAT**），与「穿搭推荐」工作流各自**独立**还是**共用**以你发布页为准；复制的是**一串密钥**，请求头里写 `Authorization: Bearer <这串>`（**不要**在值里再重复写 `Bearer ` 两个字，除非平台要求）。 |
| **只测 curl / Postman** | 写在本机**环境变量**或工具里，例如 PowerShell：`$env:COZE_TOKEN="你的Token"`；Postman → **Authorization → Type: Bearer Token** 填 Token。**不要**写进仓库。 |
| **本仓库 Flutter（与穿搭同机制，待接虚拟试穿时）** | 建议键名：`VIRTUAL_TRYON_COZE_URL`、`VIRTUAL_TRYON_API_KEY`；注入方式二选一或与现有一致：**`--dart-define=VIRTUAL_TRYON_API_KEY=...`**，或合并进 `assets/recognition_runtime.json` / `assets/fitgenie_outfit_runtime.json`（**真值勿提交**，`.gitignore` 或团队私仓；与 [OutfitRecommendationCredentials](lib/core/ai/outfit_recommendation_credentials.dart) 对 `OUTFIT_RECOMMENDATION_*` 的方式相同）。虚拟试穿**独立 Key** 便于限流与排查。 |
| **Android 本地构建** | 若项目用 Gradle 合并 `tool/recognition_secrets.json` 进 `dart-define`，可把 `VIRTUAL_TRYON_*` 按同样方式加入（以你工程现有脚本为准）。 |

---

## 十、「扣子编程」用提示词（让 AI 按本文档搭工作流时粘贴）

把下面**整段**复制到 Coze 的**编程/生成工作流**类入口（若界面有「描述需求」大文本框，贴在此处）。可按你账号里**实际节点名**（如万相插件全名）在末尾补一句。

```text
【目标】在扣子画布里实现一个**独立**工作流「虚拟试穿成图」，与「穿搭推荐」工作流**分开**。App 在展示穿搭推荐后，**第二次 HTTP 调用**本工作流；本工作流**不做选品**，只根据 App 已确定的衣物与**模特性别**出** 1 张**上身效果图。

【工作流入参（与 HTTP/开始节点对齐）】
- 根级建议：`{ "payload": <对象> }`；若你生成「开始」节点时只有一层入参，则 `payload` 为**一个 JSON 字符串**或**对象**，结构如下。
- 必填：
  - `schema_version` number，固定 1
  - `model_gender` string，**仅** `male` 或 `female`。**含义**：`male` → 成图中模特为**男**；`female` → 模特为**女**。与穿搭推荐里「穿搭对象性别/用户选模」一致，由 **App 传入，不要在工作流里猜**。
  - `items` array，**非空**；元素条数 = **本次要穿的件数**（不固定 2/3/4，完全由 App 与当前套穿搭决定）
- `items` 每一项必填：`garment_id` string，**可公网访问的** `https` 的 `image_url` string。
- 可选：`name`，`category`，`locale`（如 zh-CN），`image_slot` string（**强烈建议** App 为每件填槽位，便于生图时区分层次）：`top`（上装/内搭）|`bottom`（下装/裤子）|`outer`（外套/外搭）| `shoes` | `bag` | `acc` 等。若未填，则按数组**顺序**理解：建议约定**从前到后**为「**上装 → 下装 → 外搭**」等；与 PRD 一致。
- **层次规则（生图提示词与参考图使用必须满足）**：若本次 `items` 中**同时存在**上装/裤子与**外套/外搭**（`image_slot=outer` 或 category/名称可识别为外搭），则**外套必须穿在**内搭上装**与**下装**之外**（最外层），内搭与裤子的层叠关系为常规穿搭（上在上、裤在下），**不要**把外套画在 T 恤下面或裤子里。若**只有**上装+裤子、**没有**外套，则**不要**生成外套；**仅**根据**实际** `items` 里有的衣物生成，件数不固定。
- 校验：若 `items` 为空、任一 `image_url` 非「带域名的 `https`」、或 `model_gender` 非 male/female → **不调用**生图节点，**直接结束**为失败 JSON（见下），避免浪费生图成本。

【工作流输出（结束节点 / HTTP 响应体，顶层可解析）】
- `ok` bool
- `error_code` string | null，如 INVALID_INPUT, FETCH_IMAGE_FAILED, MODEL_ERROR, TIMEOUT, POLICY, UNKNOWN
- `error_message` string | null，简短中文
- `result_image_url` string | null
- `result_image_base64` string | null（与 URL 二选一成功即可，另一可为 null）
- `meta` object | null，可选，如生图模型名
- 约定：`ok === true` 时**必须**给出 `result_image_url` 与 `result_image_base64` 中**至少一个**；失败时无有效成图，并给出 `error_code`。

【画布内节点建议顺序】
1. 开始：接收与上文一致的入参（如单字段 `payload` 字符串或展开字段）。
2. 代码节点：将 `args` 读入、解析 `payload` JSON、校验字段；输出布尔 `input_valid`、以及错误时用的 `error_code`/`error_message`、及后续需要的 `model_gender`、`items`（可序列化为 `items_json` 或逐字段传递）。**不要**在代码里把「女」猜成女模——**以 `model_gender` 为准**。
3. 分支：仅当 `input_valid` 为真时进入生图；否则直接拼失败 JSON 到结束。
4. 生图（通义万相/图像生成插件）：使用 `model_gender` 在提示词中写清「**男/女**专业服装模特/全身/lookbook」；**参考图**使用 `items` 中**每一条**的 `image_url`（件数不固定）。若插件**仅 2 个图链槽位**（如 base + ref），需说明「先将多件图**合成为一张**参考拼贴或由上游提供单 URL，并在提示词中说明从左到右/槽位与层次」；**层次**上外套在最外、内搭与裤子关系正确。若支持多图 reference 则按槽位/顺序传满。
5. 结束：将插件返回的成图写进 `result_image_url` 或 `result_image_base64`，与上表字段名一致，成功时 `ok: true`。

【不要做的事】
- 不要与「穿搭推荐」工作流共用一个图或混在一个自动链里，除非我另有说明；本工作流是**用户点击后第二次调用**的专用出图。
- 不要假设总是「外套+衣服+裤子」三件；**以 App 传入的 `items` 条数与内容为准**。
```

**使用说明**：若生成结果**缺字段/分支名与你账号 UI 不一致**，在对话里用一句话补充：「开始节点入参只叫 `input`、万相节点叫 xxx」等，让编程助手改映射即可。

> **与第九节关系**：**第九节**是已上线 **HTTP** 的 URL 与 `curl`；**第十节**仅用于在画布里**生成/改版**工作流，二者用途不同。

---

**文档结束。**
