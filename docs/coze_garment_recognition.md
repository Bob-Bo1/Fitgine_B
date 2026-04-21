# Coze 衣物识别工作流（平台侧核对清单）

客户端实现见 `lib/core/ai/garment_recognition_service.dart`；HTTP 契约与 `--dart-define` 见 `lib/core/ai/recognition_credentials.dart`。

本文件描述需在 **扣子（Coze）控制台** 人工完成的改造（仓库内无工作流 DSL）。

---

## 输入（应保持）

- `image_base64`：单张原图 Base64（无 data URL 前缀）
- `mime_type`
- `user_id`、`garment_id`
- 可选：`family_member_labels`、`locale`

### 用真实照片测工作流（推荐）

仓库提供脚本 [`tool/coze_test_payload.dart`](../tool/coze_test_payload.dart)：把本地 **JPEG/PNG/WebP** 读入并输出与 App 完全一致的 JSON（含完整 `image_base64`），用于扣子 HTTP 调试、Postman 或 curl，避免手写 Base64。

```bash
# 项目根目录；将某张衣物照片路径替换为你的文件
dart run tool/coze_test_payload.dart D:\Pictures\shirt.jpg --out tool/coze_last_payload.json
```

- 标准输出即为 JSON，可复制到扣子「请求体」；`tool/coze_last_payload.json` 已列入 `.gitignore`。
- 带 `Authorization` 试跑（需已设置 `COZE_TOKEN` 环境变量）：  
  `dart run tool/coze_test_payload.dart photo.jpg --curl https://你的工作流发布地址/run`  
  脚本会把请求体写入**临时文件**并打印 `curl --data-binary @文件` 示例，避免命令行过长。

---

## 应从工作流中移除的能力

### 正反面 / 多图（与 App、Supabase 单字段 `image_path` 对齐）

- 任何与「正面 / 反面 / 主视图」相关的入参、分支或输出，例如：`primary_view`、`image_path_front`、`image_path_back`、要求模型区分正反面等。
- 工作流输出 JSON 中**不要**再出现上述字段；仅返回衣物**属性**（类别、名称、季节、材质等），见 `recognition_credentials.dart` 响应示例。

### 大模型抠图（本次同步删除）

- **删除**依赖多模态/分割/抠图类能力的一切节点，包括但不限于：
  - 「抠图 / 去背景 / 透明底 PNG / 衣物分割 / 主体提取」等大模型插件或 HTTP 调用；
  - 抠图结果上传对象存储、并回写 `image_path_front`、`image_path_back` 或类似路径字段的步骤（数据库侧已由迁移 `004_drop_garment_front_back_columns.sql` 删除相关列）。
- **保留**：对**同一张入参原图**做**视觉理解与分类**（读图 → 输出结构化标签与文本字段），不生成新图片文件作为业务输出。

---

## 发布后验证

使用与 App 相同的 `POST` body（Bearer Token 与线上一致）调用发布后的 `run` 地址，确认 HTTP 2xx 且返回可被 `GarmentRecognitionResult.fromJson` 解析。

---

## 扣子工作流配置提示词（复制到 Coze 使用）

将下面整段复制到扣子 **AI 搭建助手 / 工作流说明 / 团队规范** 中，用于新建或改造「衣物识别」工作流；也可拆成「工作流描述」与「多模态节点提示词」两处粘贴。

```text
【角色】你是扣子 Coze 工作流设计师，负责「衣物原图识别」HTTP 工作流，供 Flutter 客户端调用。

【业务目标】
- 仅处理客户端 POST 传入的**一张衣物原图**（字段 image_base64 + mime_type）。
- 工作流**只输出结构化 JSON 文本**（衣物属性：大类、名称、季节、风格、温暖度、尺寸、使用频率、清洗状态、颜色、材质、置信度等），用于用户核对与保存。
- **禁止**：抠图、去背景、生成透明 PNG、衣物分割后另存图、区分正反面、输出多张图或主视图枚举、向客户端返回除属性外的图片 URL/Base64 作为必填业务字段。

【HTTP 入参（须与工作流开始变量一致）】
- 必填：image_base64（纯 Base64，无 data: 前缀）、mime_type、user_id、garment_id
- 可选：family_member_labels（字符串数组）、locale（如 zh-CN）

【工作流拓扑建议】
1. 开始节点：映射上述 JSON 字段为工作流变量。
2. （可选）代码节点：校验 image_base64 非空；将 Base64 转为图片输入给多模态模型（按扣子平台要求选择图片变量类型）。
3. **唯一**视觉理解节点：使用支持图像输入的大模型，**只**根据原图回答衣物属性；不要链接任何「抠图 / 去背景 / 分割 / 图像生成」插件或子工作流。
4. 代码或 LLM 节点：将模型输出整理为**单层 JSON 对象**（字段名使用英文 snake_case 或与客户端约定一致，如 category、name、type_detail、seasons、styles、warmth、size_label、frequency、wash_status、color、material、confidence）。
5. 结束节点：返回该 JSON；外层可包 data/result，客户端会从嵌套中解包。

【多模态大模型 — 系统提示词模板】
你是衣物信息抽取助手。用户会提供一张衣物照片（可能含背景、悬挂或平铺）。你的任务 ONLY：根据可见区域推断衣物属性，用 JSON 输出。不要描述抠图步骤，不要输出正面/反面，不要建议生成新图片。若信息不足，用合理默认值并降低 confidence。

【多模态大模型 — 用户提示词模板】
请根据这张衣物原图，输出一个 JSON，字段包括：category（大类，中文）、name（单品名，中文）、type_detail（与客户端展示一致，如「衣服 - 休闲T恤」）、seasons（数组）、styles（数组）、warmth（0–1 小数）、size_label、frequency、wash_status、color、material、confidence（0–1）。locale 为 {{locale}} 时标签用中文。家庭成员仅作上下文参考：{{family_member_labels}}。

【自检清单】
- 工作流图中是否已无任何抠图/去背景/分割/出图节点？
- 结束输出是否仅含文本型 JSON，无 image_path_front/back、primary_view？
- 发布后用 curl 或 App 实测 POST，HTTP 200 且 JSON 可被解析。
```

---

## 客户端解析参考

响应字段与 `GarmentRecognitionResult.fromJson` 的兼容说明见 `lib/data/models/garment_recognition_result.dart`（支持 `data` / `result` 包裹与中英键名别名）。
