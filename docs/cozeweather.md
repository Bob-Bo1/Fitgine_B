# Coze 天气查询工作流 — 搭建提示词（对齐 FitGenie 3.2.3）

将以下内容复制到 Coze 工作流说明、需求描述，或用于对话生成工作流节点。

---

## 需求说明（可直接粘贴）

请为我设计并实现一个 **HTTP 可调用的天气查询工作流**，供 Flutter App 使用。鉴权由 Coze「发布 API」统一处理（客户端带 `Authorization: Bearer`），工作流内只需处理 **POST 的 JSON 业务体**。

### 一、输入（HTTP POST Body，JSON）

客户端会发送 **至少一种**定位信息（字段名必须一致）：

1. **优先**：`latitude`（number）、`longitude`（number），WGS84，来自手机 GPS。
2. **降级**：若仅有 `city`（string，如「北京」「上海市」），则用城市查询天气；若同时有经纬度与城市，**以经纬度为准**查询当前位置天气。

若 `latitude` / `longitude` 与 `city` 都缺失或无法解析，工作流应返回明确错误信息（HTTP 4xx 或业务 code），不要返回空对象。

### 二、输出（工作流结束节点返回的 JSON）

**优先直接返回扁平 JSON**（不要多套一层无意义包装；若必须包一层，仅允许 `data` 或 `result`，且内层必须是下表结构）。

| 字段 | 类型 | 必填 | 说明 |
|------|------|------|------|
| `location_label` | string | 是 | 展示用，如「上海市 · 浦东新区」 |
| `current_temp_c` | number | 是 | 当前气温（℃） |
| `condition_text` | string | 是 | 如「晴转多云」 |
| `condition_emoji` | string | 建议 | 单个大图标，如「☀️」「⛅」 |
| `humidity_percent` | int | 可选 | 0–100 |
| `wind_text` | string | 可选 | 如「微风 2 级」 |
| `daily` | array | 是 | **长度 3**，元素见下表 |
| `temperature_for_ai` | number | 是 | 给后续「穿搭推荐」工作流的温度，可与 `current_temp_c` 相同 |
| `weather_summary_for_ai` | string | 是 | 一句话，如「18℃ 晴转多云」，供推荐工作流入参衔接 |
| `insight_text` | string | 可选 | 一句「今日搭配提醒」；可不填，客户端会按温度兜底 |

**`daily` 数组元素结构（每项）：**

| 字段 | 类型 | 说明 |
|------|------|------|
| `day_label` | string | 如「明天」「后天」「周五」 |
| `icon_emoji` | string | 如「⛅」 |
| `temp_range_text` | string | 如「16° / 22°」 |

对应明天 / 后天 / 第三天共 **3 条**。

### 三、工作流程（节点顺序）

1. **开始**：接收 HTTP POST JSON，解析 `latitude`、`longitude`、`city`。
2. **分支**：
   - 若存在有效 `latitude` 与 `longitude` → 调用配置的天气数据源（插件或 HTTP 节点，**API Key 仅在 Coze 侧配置**，不写进 App）。
   - 否则若存在非空 `city` → 按城市查询。
   - 否则 → 返回参数错误。
3. **数据转换**：将第三方返回映射为上述输出表字段；`daily` 必须凑满 3 条（按预报接口能拿到的未来日序填充；不足则合理占位）。
4. **生成 `weather_summary_for_ai`**：建议格式为「{整数或一位小数}℃ {condition_text}」，与 `temperature_for_ai` 一致、可读。
5. **可选 `insight_text`**：用规则或短模型生成一句中文穿搭提示（偏叠穿 / 防晒 / 保暖），不超过 40 字。
6. **结束**：返回 JSON；确保数字字段为 number，不要传字符串形式的数字（除非客户端已做兼容）。

### 四、约束

- 不在响应里要求客户端再调其他 URL；一次 POST 即返回完整天气块。
- 与「穿搭推荐工作流」衔接：`weather_summary_for_ai` → 文档中的 `weather`，`temperature_for_ai` → `temperature`（见 `docs/develope.md` 3.2.2）。

### 五、补充提问（可选）

> 请列出推荐使用的节点类型（HTTP / 插件 / 代码）及每个节点的输入输出映射。

---

## Flutter 侧对应关系（备忘）

- 请求体：`latitude`、`longitude` 或 `city`（见 `lib/core/ai/coze_weather_service.dart`）。
- 凭证：`WEATHER_ENDPOINT`、`WEATHER_API_KEY`（见 `lib/core/ai/weather_credentials.dart`）。
- 详细协议：`docs/develope.md` 章节 **3.2.3**。

---

## 当前工作流 HTTP 端点与调用示例

**POST**（与衣物识别工作流相同：仅换 URL 与 Body 字段）

```text
https://dkffvhrhtg.coze.site/run
```

**请求头**

- `Authorization: Bearer <YOUR_TOKEN>`（与识别工作流共用同一类 Personal Access Token / 发布密钥，或单独一条，取决于你在 Coze 里为「天气工作流」生成的密钥）
- `Content-Type: application/json`

**请求体说明**

- `latitude`、`longitude` 为 **数字**（JSON number），不是 `{}`。
- `city` 为 **字符串**；若用经纬度查询，可传空字符串或不传该字段（按你工作流实际约定）。

**curl 示例（请替换经纬度与 Token）**

```bash
curl --location --request POST 'https://dkffvhrhtg.coze.site/run' \
  --header 'Authorization: Bearer <YOUR_TOKEN>' \
  --header 'Content-Type: application/json' \
  --data '{"latitude":31.2304,"longitude":121.4737,"city":""}'
```

仅城市降级示例：

```bash
--data '{"city":"北京"}'
```

---

## 返回 JSON 字段（与你提供的 Coze 侧定义对齐）

| 字段 | 类型 | 说明 |
|------|------|------|
| `location_label` | string | 必填*，位置展示标签 |
| `current_temp_c` | number | 必填*，当前气温（℃） |
| `condition_text` | string | 必填*，天气状况 |
| `condition_emoji` | string | 可选，天气 emoji |
| `humidity_percent` | number（推荐） | 可选；若 Coze 标成 object，App 会尽量解析 |
| `wind_text` | string（推荐） | 可选；同上 |
| `daily` | array | 必填*，未来 3 天，元素含 `day_label`、`icon_emoji`、`temp_range_text` |
| `temperature_for_ai` | number | 必填*，给 AI / 穿搭推荐的温度 |
| `weather_summary_for_ai` | string | 必填*，给 AI 的天气总结 |
| `insight_text` | string（推荐） | 可选，穿搭提示 |
| `error_code` | 任意 / null | 无错误时为 `null`；非 0 时 App 会视为失败 |
| `error_message` | 任意 / null | 无错误时为 `null`；有文案时 App 会抛出该错误信息 |

\* 与 Flutter `WeatherSnapshot` 解析一致；成功路径下建议上述「必填」字段均给出。

---

## 在项目中填写 Coze API（与衣物识别工作流一致）

配置方式与 **衣物识别** 相同，只是多两个 **天气专用** 键：`WEATHER_ENDPOINT`、`WEATHER_API_KEY`。

1. **推荐：本地密钥文件（与识别同文件）**  
   - 复制 `tool/recognition_secrets.json.example` 为 `tool/recognition_secrets.json`（若已有则直接编辑）。  
   - 在同一 JSON 里填写：  
     - `RECOGNITION_API_KEY`：识别工作流 Bearer  
     - `WEATHER_ENDPOINT`：`https://dkffvhrhtg.coze.site/run`  
     - `WEATHER_API_KEY`：天气工作流 Bearer（可与识别相同或单独一条，以 Coze 发布页为准）  
   - Android Studio 运行参数（Additional run args）中增加：  
     `--dart-define-from-file=tool/recognition_secrets.json`  
   - Gradle 会在编译前把该文件拷到 `assets/recognition_runtime.json`，启动时由 `WeatherCredentials.preloadRuntimeSecrets()` 读入（见 `lib/core/ai/weather_credentials.dart`）。

2. **命令行 / CI：`--dart-define`**  

   ```text
   --dart-define=WEATHER_ENDPOINT=https://dkffvhrhtg.coze.site/run
   --dart-define=WEATHER_API_KEY=<YOUR_TOKEN>
   ```

3. **代码中读取位置（勿把真实 Token 提交到 Git）**  
   - 端点：`lib/core/ai/weather_credentials.dart` → `WeatherCredentials.effectiveEndpoint`  
   - Token：`WeatherCredentials.effectiveApiKey`  
   - 发起请求：`lib/core/ai/coze_weather_service.dart`

与识别接口并列时，**同一 `recognition_secrets.json` 里同时维护两套 URL + 两套 Bearer** 即可；衣物识别仍用 `RECOGNITION_ENDPOINT` / `RECOGNITION_API_KEY`（见 `lib/core/ai/recognition_credentials.dart`）。
