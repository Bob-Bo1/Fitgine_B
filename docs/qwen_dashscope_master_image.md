# 万相主图（DashScope 抠图/编辑）+ Coze 参数识别 — 流程与 API Key

## 流程（与当前 App 设计对齐）

1. **原图**：用户拍照/选图（App 本地字节）。
2. **万相图像模型**（DashScope Wan）：由 [`QwenMasterImageService`](../lib/core/ai/qwen_master_image_service.dart) 调用 `multimodal-generation`，模型默认 **`wan2.7-image`**（可用 `QWEN_IMAGE_MODEL` 覆盖为 `wan2.7-image-pro` 等）。入参为 `data:{mime};base64,...`，响应内图片 **临时 URL** 由客户端下载为 PNG 字节作为 **主图**。提示词要点：**透明底**；主体从 **衣服（上装）、裤子、首饰、外套、鞋** 中择一类、**一次只出一件**，不凭空加款、不成套；衣服/裤子/首饰/外套偏 **正视图**，**鞋** 约 **45° 俯视**，整体 **电商主图** 风格。
3. **Coze 工作流**：使用 **主图**（万相成功时）或 **原图**（DashScope 未配置或失败时）调用 [`GarmentRecognitionService`](../lib/core/ai/garment_recognition_service.dart) 做属性识别；Coze 若仍返回 `master_image_base64`，仅在万相未产出主图时作为兜底写入。

> 说明：Coze 侧若**不再**负责抠图，工作流输入可改为只接收 `image_base64`（此处即主图）+ `mime_type`，与现有客户端字段名相同，语义变为「待识别图」。

## DashScope API Key 填在哪里

阿里云百炼 / DashScope 的 Key 形如 `sk-...`，**不要**提交到 Git。

### 1）本机用 curl / Postman 测万相（你贴的示例）

在终端先注入环境变量，再执行 curl：

**PowerShell（Windows）**

```powershell
$env:DASHSCOPE_API_KEY = "sk-你的Key"
curl.exe --location "https://dashscope.aliyuncs.com/api/v1/services/aigc/multimodal-generation/generation" `
  --header "Content-Type: application/json" `
  --header "Authorization: Bearer $env:DASHSCOPE_API_KEY" `
  --data '{ ... }'
```

**bash**

```bash
export DASHSCOPE_API_KEY="sk-你的Key"
curl --location 'https://dashscope.aliyuncs.com/api/v1/services/aigc/multimodal-generation/generation' \
  --header 'Content-Type: application/json' \
  --header "Authorization: Bearer $DASHSCOPE_API_KEY" \
  --data '{ ... }'
```

### 2）Flutter App 内调用 DashScope 万相（推荐与 Coze 密钥同文件）

与 `RECOGNITION_API_KEY` 相同机制，在 **`tool/recognition_secrets.json`**（从 [`tool/recognition_secrets.json.example`](../tool/recognition_secrets.json.example) 复制）中增加一行：

```json
{
  "RECOGNITION_API_KEY": "Coze的Bearer",
  "RECOGNITION_ENDPOINT": "https://xxx.coze.site/run",
  "WEATHER_ENDPOINT": "",
  "WEATHER_API_KEY": "",
  "DASHSCOPE_API_KEY": "sk-你的DashScopeKey"
}
```

- Android Studio 调试：Gradle 会把该文件拷到 `assets/recognition_runtime.json`，运行时由 [`DashScopeCredentials`](../lib/core/ai/dashscope_credentials.dart) 读取（与识别、天气密钥同流程）。
- 命令行运行也可：**额外**加  
  `--dart-define=DASHSCOPE_API_KEY=sk-你的Key`  
  优先级高于 json 文件（与现有密钥一致）。

### 3）仅在命令行跑一次 Flutter（不依赖 json）

```bash
flutter run --dart-define=DASHSCOPE_API_KEY=sk-你的Key
```

### 4）扣子（Coze）工作流里用「HTTP 节点」直连 DashScope

- 在扣子工作流中为该 HTTP 请求配置 Header：`Authorization: Bearer <密钥>`。
- 密钥不要写死在节点里：使用扣子提供的 **密钥 / 环境变量**（名称如 `DASHSCOPE_API_KEY`），在扣子控制台里填入 `sk-...`。

此时 **Key 在扣子平台**，不在本仓库。

## 模型名称

- 默认使用 **`wan2.7-image`**；同系列常见还有 **`wan2.7-image-pro`**。请以 [万相图像编辑](https://help.aliyun.com/zh/model-studio/wan-image-edit) 与 [DashScope 文档](https://help.aliyun.com/zh/model-studio/) 当前可用模型名为准，在请求 JSON 的 `"model"` 字段或 `QWEN_IMAGE_MODEL` 中填写。

## 请求体与图片输入

官方示例里 `input.messages[].content` 使用 **公网图片 URL**。App 内若只有本地文件，常见做法：

- 先上传临时可访问地址（如 OSS）；或  
- 查当前 `multimodal-generation` 接口是否支持 **Base64 图片**（以最新文档为准）。

主图生成成功后，再将结果交给 Coze 或写入 App 的 `master_image_bytes` 上传逻辑（见 [`wardrobe_pages` 保存流程](../lib/features/wardrobe/wardrobe_pages.dart)）。

## 与 Coze 文档的关系

工作流编排、结束节点 JSON 仍见 [`coze_garment_recognition.md`](coze_garment_recognition.md)；若抠图完全迁到万相，请在该工作流中删除「阶段 A 抠图」节点，避免重复。
