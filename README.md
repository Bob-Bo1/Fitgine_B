# FitGenie — AI 衣物管理与穿搭助手

FitGenie 是一款面向家庭的 AI 衣物管理与穿搭推荐 App，支持衣物拍照识别、虚拟试穿、家庭共享衣帽库和穿搭库。

## 技术栈

| 模块 | 技术 |
|------|------|
| 前端框架 | Flutter 3.x |
| 后端/数据库 | Supabase (PostgreSQL + Row Level Security) |
| 认证 | Supabase Auth (手机/邮箱) |
| AI 衣物识别 | 扣子 (Coze) 工作流 |
| 虚拟试穿 | 扣子 (Coze) 工作流 |
| AI 穿搭推荐 | 扣子 (Coze) 工作流 |
| 天气查询 | 扣子 (Coze) 工作流 |
| 图像增强 | 阿里云 DashScope (万相) |

## 环境要求

- Flutter SDK 3.x
- Android Studio (Android 开发)
- Supabase 账号（免费层即可）

## 快速开始

```bash
git clone https://github.com/Bob-Bo1/Fitgine_B.git
cd Fitgine_B
flutter pub get
```

## API 配置

App 依赖 4 个外部服务，需分别配置。本项目**不包含任何真实 API 密钥**，请自行申请。

### 方式选择

| 方式 | 适用场景 |
|------|---------|
| **A. dart-define 编译注入** | CI / 多环境 / 不想改文件 |
| **B. 复制 `.example` 文件** | 本地开发（推荐） |

---

### 1. Supabase（必需）

用于用户认证、数据库、文件存储。

1. 在 [supabase.com](https://supabase.com/dashboard) 创建项目
2. 进入 **Project Settings → API**，复制 **Project URL** 和 **anon public key**

**方式 B**：修改 `lib/core/supabase/supabase_credentials.dart`
```dart
static const String url = 'https://你的项目ID.supabase.co';
static const String anonKey = '你的anon_public_key';
```

**方式 A**：
```bash
flutter run --dart-define=SUPABASE_URL=https://你的项目.supabase.co \
            --dart-define=SUPABASE_ANON_KEY=你的key
```

### 2. 扣子 (Coze) 衣物识别（必需）

1. 在 [coze.cn](https://www.coze.cn) 创建工作流，发布为 HTTP 触发器
2. 获取工作流的 API URL 和 Bearer Token

配置到 `assets/recognition_runtime.json`：
```json
{
  "RECOGNITION_API_KEY": "你的 Coze Bearer Token"
}
```

或通过 dart-define：`--dart-define=RECOGNITION_ENDPOINT=https://... --dart-define=RECOGNITION_API_KEY=...`

### 3. 扣子 (Coze) 穿搭推荐（可选）

同上，创建穿搭推荐工作流后配置：
```json
{
  "OUTFIT_RECOMMENDATION_ENDPOINT": "https://你的穿搭工作流.coze.site/run",
  "OUTFIT_RECOMMENDATION_API_KEY": "你的 Coze Bearer Token"
}
```

### 4. 扣子 (Coze) 虚拟试穿（可选）

```json
{
  "VIRTUAL_TRYON_COZE_URL": "https://你的试穿工作流.coze.site/run",
  "VIRTUAL_TRYON_API_KEY": "你的 Coze Bearer Token"
}
```

### 5. 扣子 (Coze) 天气查询（可选）

```json
{
  "WEATHER_ENDPOINT": "https://你的天气工作流.coze.site/run",
  "WEATHER_API_KEY": "你的 Coze Bearer Token"
}
```

### 6. 阿里云 DashScope（可选）

用于 AI 增强图像。在 [dashscope.aliyun.com](https://dashscope.aliyun.com) 获取 API Key：

```json
{
  "DASHSCOPE_API_KEY": "你的 DashScope API Key"
}
```

---

> 以上 Coze 和 DashScope 的 Key 都可以写在同一个 `assets/recognition_runtime.json` 中。
> 模板参考：`assets/recognition_runtime.json.example`

## 数据库迁移

本项目使用 Supabase 本地迁移。配置好 Supabase CLI 后：

```bash
supabase db push
```

或在 Supabase Dashboard → SQL Editor 中依次执行 `supabase/migrations/` 下的 SQL 文件。

## 运行

```bash
# 无 API（仅浏览界面）
flutter run

# 完整功能（需先配置以上密钥）
flutter run --dart-define-from-file=tool/recognition_secrets.json

# 或打包
flutter build apk --release
```

## 项目结构

```
lib/
├── app/                 # App 入口与启动流程
├── core/
│   ├── ai/              # AI 服务（识别/试穿/推荐/天气）
│   ├── router/          # 路由配置
│   ├── supabase/        # Supabase 初始化
│   └── theme/           # 主题
├── data/
│   ├── models/          # 数据模型
│   └── repositories/    # 数据仓库层
├── features/
│   ├── auth/            # 登录/注册
│   ├── family/          # 家庭管理
│   ├── outfit/          # 穿搭（生成/历史/库/详情）
│   └── wardrobe/        # 衣帽库（衣物添加/编辑/详情）
└── shared/
    └── widgets/         # 通用组件
```

## License

MIT
