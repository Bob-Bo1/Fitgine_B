# FitGenie 智能穿搭助手 全栈技术文档（Flutter + Coze + Supabase）
**版本**：V1.0  
**最终产出**：可直接安装的安卓APK包  
**核心目标**：基于原PRD业务逻辑，用低代码全栈方案实现，无需传统服务器运维

---

## 一、项目总览
### 1.1 产品定位
- 产品形态：Flutter 跨平台安卓APP（后续可一键生成iOS）
- 核心价值：基于天气+个人库存+场景+身材，生成个性化智能穿搭
- 核心功能：衣帽库存管理、AI衣物识别、智能穿搭推荐、家庭共享
- 目标用户：通勤族、穿搭新手、家庭用户

### 1.2 技术选型总表
| 层级 | 技术/服务 | 核心职责 | 选型理由 |
|------|-----------|----------|----------|
| 前端 | Flutter 3.22+ + Dart 3.4+ | 跨平台UI、用户交互、本地缓存 | 一套代码生成安卓APK，新手友好，生态完善 |
| 后端数据库/存储/认证 | Supabase | PostgreSQL数据库、用户登录、衣物图片存储、行级权限 | 开箱即用全栈云服务，官方Flutter SDK，完全免费额度足够个人使用 |
| AI/业务编排 | Coze 工作流 | 衣物属性识别、穿搭推荐逻辑、数据读写编排 | 可视化拖拽搭建，无缝集成TRAE大模型，无需写后端代码 |
| 工具链 | Android Studio + Supabase控制台 + Coze控制台 | 开发、调试、打包、后端管理 | 全免费，官方支持完善 |

---

## 二、整体架构与数据流
### 2.1 三层核心架构
```
┌─────────────────────────────────────────────────────┐
│ 【前端层】Flutter APP（你编写）                      │
│ ├─ UI页面：登录/衣帽库/添加衣物/穿搭生成/家庭管理    │
│ ├─ 核心能力：相机/相册、图片压缩、本地缓存、状态管理 │
│ └─ 网络层：Supabase SDK（直连数据库/存储）+ HTTP（调用Coze） │
├─────────────────────────────────────────────────────┤
│ 【AI/业务层】Coze 工作流（可视化搭建）               │
│ ├─ 工作流1：衣物识别工作流（调用TRAE）               │
│ ├─ 工作流2：智能穿搭推荐工作流                       │
│ └─ 通用能力：HTTP节点（读写Supabase）、条件分支、循环 │
├─────────────────────────────────────────────────────┤
│ 【数据层】Supabase 云服务（零代码配置）              │
│ ├─ 数据库：PostgreSQL（用户、衣物、穿搭记录、家庭）  │
│ ├─ 对象存储：衣物图片、穿搭生成图                    │
│ ├─ 认证系统：邮箱/手机号/微信登录                    │
│ └─ 权限系统：行级安全（RLS），确保用户数据隔离       │
└─────────────────────────────────────────────────────┘
```

### 2.2 核心数据流（推荐模式）
#### 数据流1：添加衣物（拍照→AI识别→入库）
1. 用户在Flutter APP点击「拍照添加衣物」
2. APP调用相机/相册获取图片 → 本地压缩 → 上传至**Supabase存储桶**
3. APP调用**Coze衣物识别工作流**，传入：图片URL、当前用户ID
4. Coze工作流执行：
   - 调用TRAE大模型，识别衣物的类型、颜色、季节、风格、温暖度
   - 通过HTTP节点，将识别结果写入**Supabase数据库的clothes表**
   - 返回结构化识别结果给APP
5. APP展示识别结果，用户可编辑修正 → 确认后更新数据库

#### 数据流2：生成穿搭推荐
1. 用户在APP选择场景（通勤/约会/运动），APP自动获取当前天气
2. APP调用**Coze穿搭推荐工作流**，传入：用户ID、天气、场景、身材信息
3. Coze工作流执行：
   - 通过HTTP节点，从Supabase查询该用户的**当季可用衣物**
   - 调用TRAE大模型，结合天气/场景/身材生成3套穿搭组合
   - 将穿搭记录写入**outfits表**，便于后续查看
4. Coze返回穿搭列表（包含衣物ID、搭配理由、预览图URL）
5. APP展示穿搭结果，支持保存、分享、重新生成

#### 数据流3：查看衣帽库/历史记录
1. APP通过**Supabase Flutter SDK**，直接查询当前用户的clothes表/outfits表
2. Supabase自动应用行级权限，只返回该用户有权限查看的数据
3. APP渲染列表，支持按分类、季节、风格筛选

---

## 三、各层详细设计
### 3.1 Supabase 数据层设计（必须先配置）
#### 3.1.1 数据库表结构（直接复制执行SQL）
登录Supabase控制台 → 新建项目 → SQL编辑器 → 新建查询，执行以下SQL：
```sql
-- 1. 用户表（复用Supabase内置auth.users，扩展用户信息）
create table profiles (
  id uuid references auth.users primary key,
  nickname text,
  avatar_url text,
  height int, -- 身高cm
  weight int, -- 体重kg
  body_type text, -- 体型：偏瘦/正常/偏胖
  skin_color text, -- 肤色：白皙/自然/偏黄/偏黑
  style_preference text[], -- 风格偏好：["简约","商务"]
  created_at timestamp default now()
);

-- 自动创建用户资料
create function public.handle_new_user() 
returns trigger as $$
begin
  insert into public.profiles (id)
  values (new.id);
  return new;
end;
$$ language plpgsql security definer;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- 2. 衣物表
create table clothes (
  id uuid primary key default gen_random_uuid(),
  user_id uuid references auth.users not null,
  image_url text not null, -- 衣物原图 URL
  type text not null, -- 上衣/裤子/外套/裙子/鞋子/配饰
  subtype text, -- 短袖/卫衣/牛仔裤等
  color text,
  season text[], -- ["春季","秋季"]
  style text[], -- ["简约","休闲"]
  warmth_level int, -- 温暖度1-5
  brand text,
  price numeric,
  wash_status text, -- 干净/待洗/清洗中
  use_count int default 0,
  created_at timestamp default now()
);

-- 3. 穿搭记录表
create table outfits (
  id uuid primary key default gen_random_uuid(),
  user_id uuid references auth.users not null,
  scene text not null, -- 通勤/约会/运动
  weather text not null, -- 15℃ 晴天
  clothes_ids uuid[] not null, -- 包含的衣物ID数组
  reason text, -- 搭配理由
  preview_url text, -- 穿搭预览图URL
  created_at timestamp default now()
);

-- 4. 家庭表（可选，实现家庭共享）
create table families (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  owner_id uuid references auth.users not null,
  created_at timestamp default now()
);

-- 家庭成员表
create table family_members (
  id uuid primary key default gen_random_uuid(),
  family_id uuid references families not null,
  user_id uuid references auth.users not null,
  permission text not null, -- 查看者/编辑者
  created_at timestamp default now()
);

-- 开启行级安全（RLS），确保数据隔离
alter table profiles enable row level security;
alter table clothes enable row level security;
alter table outfits enable row level security;

-- 策略：用户只能查看/编辑自己的数据
create policy "用户可查看自己的资料" on profiles
  for select using (auth.uid() = id);

create policy "用户可编辑自己的资料" on profiles
  for update using (auth.uid() = id);

create policy "用户可管理自己的衣物" on clothes
  for all using (auth.uid() = user_id);

create policy "用户可管理自己的穿搭记录" on outfits
  for all using (auth.uid() = user_id);
```

#### 3.1.2 存储桶配置
1. Supabase控制台 → 存储 → 新建存储桶：`clothes-images`
2. 权限设置：添加策略，允许**已认证用户**上传和查看自己的文件
3. 策略SQL示例：
```sql
create policy "用户可上传自己的衣物图片"
on storage.objects for insert
to authenticated
with check (bucket_id = 'clothes-images' and storage.foldername() = auth.uid()::text);

create policy "用户可查看自己的衣物图片"
on storage.objects for select
to authenticated
using (bucket_id = 'clothes-images' and storage.foldername() = auth.uid()::text);
```

### 3.2 Coze 工作流设计（可视化搭建）
#### 3.2.1 工作流1：衣物识别工作流
**触发方式**：API触发  
**输入参数**：`image_url`（衣物图片URL）、`user_id`（当前用户ID）  
**步骤**：
1. 开始节点 → 接收输入参数
2. 调用TRAE大模型节点，Prompt：
   ```
   你是专业的衣物识别专家，请识别以下图片中的衣物，返回严格的JSON格式，不要有多余内容：
   图片URL：{{image_url}}
   返回字段：
   - type: 上衣/裤子/外套/裙子/鞋子/配饰
   - subtype: 具体类型（如短袖T恤、牛仔裤、羽绒服）
   - color: 主要颜色
   - season: 适合的季节（数组，如["春季","秋季"]）
   - style: 适合的风格（数组，如["简约","商务"]）
   - warmth_level: 温暖度1-5（1=最薄，5=最厚）
   ```
3. HTTP节点（POST）：将TRAE返回的结果 + `user_id` 写入Supabase的`clothes`表
   - URL：`https://你的项目ID.supabase.co/rest/v1/clothes`
   - 请求头：
     ```
     apikey: 你的Supabase anon key
     Authorization: Bearer 你的Supabase anon key
     Content-Type: application/json
     Prefer: return=representation
     ```
   - 请求体：
     ```json
     {
       "user_id": "{{user_id}}",
       "image_url": "{{image_url}}",
       "type": "{{TRAE输出.type}}",
       "subtype": "{{TRAE输出.subtype}}",
       "color": "{{TRAE输出.color}}",
       "season": {{TRAE输出.season}},
       "style": {{TRAE输出.style}},
       "warmth_level": {{TRAE输出.warmth_level}}
     }
     ```
4. 结束节点 → 返回HTTP节点的插入结果

#### 3.2.2 工作流2：智能穿搭推荐工作流
**触发方式**：API触发  
**输入参数**：`user_id`、`weather`（如"15℃ 晴天"）、`scene`（如"通勤"）、`temperature`（数值，如15）  
**步骤**：
1. 开始节点 → 接收输入参数
2. HTTP节点（GET）：从Supabase查询该用户的当季衣物
   - URL：`https://你的项目ID.supabase.co/rest/v1/clothes?user_id=eq.{{user_id}}`
3. 调用TRAE大模型节点，Prompt：
   ```
   你是专业的穿搭顾问，根据以下信息生成3套适合的穿搭：
   - 天气：{{weather}}，温度：{{temperature}}℃
   - 场景：{{scene}}
   - 用户可用衣物：{{HTTP节点返回的衣物列表JSON}}
   要求：
   1. 每套穿搭包含上衣、下装、外套（温度低于15℃）、鞋子
   2. 只能使用用户提供的衣物，用衣物ID标识
   3. 每套穿搭给出简短的搭配理由
   返回严格的JSON格式：
   {
     "outfits": [
       {
         "clothes_ids": ["衣物ID1", "衣物ID2"],
         "reason": "搭配理由"
       }
     ]
   }
   ```
4. HTTP节点（POST）：将生成的穿搭记录写入Supabase的`outfits`表
5. 结束节点 → 返回TRAE生成的穿搭列表

#### 3.2.3 工作流3：天气查询工作流（Flutter 衣橱首页 / 搭配入参）
**触发方式**：与衣物识别相同，发布为 **HTTP POST**（如 `*.coze.site/run`），客户端使用 `Authorization: Bearer <Token>`。

**输入（JSON，与 Flutter `CozeWeatherService` 一致）**  
- **App 主路径**：仅发送 **`city`**（`string`，中文城市名，如「杭州」）。用户在衣橱天气卡手动选城，默认杭州，偏好存 `shared_preferences`（见 `WeatherCityStore`、`kWeatherCityOptions`）。
- **可选（兼容）**：`latitude`、`longitude`（`double`）——工作流可仍支持仅经纬度查询；App 当前不再传 GPS。

**输出（JSON，建议由结束节点直接返回以下扁平结构；若外层包一层 `data` / `result`，App 也会尝试解包）**

| 字段 | 类型 | 说明 |
|------|------|------|
| `location_label` | string | 展示用地区，如「上海市 · 浦东新区」 |
| `current_temp_c` | number | 当前气温（℃） |
| `condition_text` | string | 天气状况，如「晴转多云」 |
| `condition_emoji` | string | 大图标用，如「☀️」 |
| `humidity_percent` | int | 湿度 0–100，可选 |
| `wind_text` | string | 如风「微风 2 级」，可选 |
| `daily` | array | 长度 3：`{ "day_label", "icon_emoji", "temp_range_text" }` |
| `temperature_for_ai` | number | 给「穿搭推荐工作流」的温度数值（可与 `current_temp_c` 相同） |
| `weather_summary_for_ai` | string | 给推荐工作流的一句话，如「18℃ 晴转多云」 |
| `insight_text` | string | 可选；若为空，App 端根据温度生成简短「今日搭配提醒」 |

**Flutter 配置**（与识别接口并列，勿提交真实密钥）  
- `--dart-define=WEATHER_ENDPOINT=<工作流 URL>`  
- `--dart-define=WEATHER_API_KEY=<Bearer Token>`  
- 或使用 `tool/recognition_secrets.json` 同文件增加 `WEATHER_ENDPOINT`、`WEATHER_API_KEY`，由 Gradle 拷入 `assets/recognition_runtime.json` 后在启动时预载（见 `WeatherCredentials`）。

**与 3.2.2 的衔接**：调用穿搭推荐工作流时，将 `weather_summary_for_ai` 作为文档中的 `weather`，将 `temperature_for_ai` 作为 `temperature` 传入即可。

### 3.3 Flutter 前端层设计
#### 3.3.1 页面结构
```
lib/
├── main.dart          # 程序入口，初始化Supabase
├── pages/             # 页面
│   ├── login_page.dart       # 登录页
│   ├── wardrobe_page.dart    # 衣帽库首页
│   ├── add_clothing_page.dart # 添加衣物页
│   ├── outfit_page.dart      # 穿搭生成页
│   ├── outfit_detail_page.dart # 穿搭详情页
│   └── profile_page.dart     # 个人中心页
├── models/            # 数据模型
│   ├── clothing.dart
│   └── outfit.dart
├── services/          # 服务层
│   ├── supabase_service.dart # Supabase封装
│   └── coze_service.dart     # Coze API封装
└── widgets/           # 通用组件
    ├── clothing_card.dart
    └── outfit_card.dart
```

#### 3.3.2 核心服务封装
**coze_service.dart**（调用Coze工作流）：
```dart
import 'package:http/http.dart' as http;
import 'dart:convert';

class CozeService {
  static const String baseUrl = 'https://api.coze.cn/v1/workflow';
  static const String apiKey = '你的Coze API密钥';

  // 调用衣物识别工作流
  static Future<Map<String, dynamic>> recognizeClothing(String imageUrl, String userId) async {
    final response = await http.post(
      Uri.parse('$baseUrl/你的工作流ID/run'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $apiKey',
      },
      body: jsonEncode({
        'image_url': imageUrl,
        'user_id': userId,
      }),
    );
    return jsonDecode(response.body);
  }

  // 调用穿搭推荐工作流
  static Future<Map<String, dynamic>> generateOutfit({
    required String userId,
    required String weather,
    required String scene,
    required int temperature,
  }) async {
    final response = await http.post(
      Uri.parse('$baseUrl/你的工作流ID/run'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $apiKey',
      },
      body: jsonEncode({
        'user_id': userId,
        'weather': weather,
        'scene': scene,
        'temperature': temperature,
      }),
    );
    return jsonDecode(response.body);
  }
}
```

---

## 四、你的开发任务清单（按顺序执行）
### 阶段1：环境准备（1天）
1. 注册并创建Supabase项目：https://supabase.com/
   - 记录项目URL、anon key
   - 执行3.1.1的SQL创建表和权限
   - 创建`clothes-images`存储桶并配置权限
2. 注册并创建Coze账号：https://www.coze.cn/
   - 创建两个空白工作流：「衣物识别」「穿搭推荐」
   - 按照3.2的步骤配置工作流节点
   - 开启工作流的API触发，记录工作流ID和API密钥
3. 搭建Flutter开发环境
   - 安装Flutter SDK：https://flutter.dev/docs/get-started/install
   - 安装Android Studio，配置安卓模拟器
   - 运行`flutter doctor`确认环境正常

### 阶段2：Flutter项目初始化与基础功能（2天）
1. 创建Flutter项目：`flutter create fit_genie`
2. 添加依赖到`pubspec.yaml`：
   ```yaml
   dependencies:
     flutter:
       sdk: flutter
     supabase_flutter: ^2.0.0
     image_picker: ^1.0.4
     flutter_image_compress: ^2.1.0
     http: ^1.1.0
     cached_network_image: ^3.3.0
     shared_preferences: ^2.2.2
   ```
3. 初始化Supabase（main.dart）
4. 实现登录页：支持邮箱密码登录/注册
5. 实现个人中心页：编辑用户资料（身高、体重、风格偏好）

### 阶段3：核心功能开发（3天）
1. 实现衣帽库页：
   - 从Supabase加载衣物列表，网格展示
   - 支持按类型、季节、风格筛选
2. 实现添加衣物页：
   - 拍照/从相册选择图片
   - 本地压缩图片
   - 上传到Supabase存储
   - 调用Coze衣物识别工作流
   - 展示并编辑识别结果，保存到数据库
3. 实现穿搭生成页：
   - 自动获取当前天气（可集成高德天气API）
   - 选择场景（通勤/约会/运动）
   - 调用Coze穿搭推荐工作流
   - 展示穿搭结果，支持保存、分享

### 阶段4：测试与打包APK（1天）
1. 功能测试：
   - 登录注册、添加衣物、AI识别、生成穿搭
   - 测试数据隔离：不同用户看不到彼此的衣物
   - 测试离线场景、网络异常场景
2. 生成签名APK：
   - 在Android Studio中生成签名密钥
   - 配置`android/app/build.gradle`
   - 执行命令：`flutter build apk --release`
3. 将生成的`build/app/outputs/flutter-apk/app-release.apk`发送到手机安装

---

## 五、打包APK详细步骤
1. 生成签名密钥：
   - Android Studio → Build → Generate Signed Bundle / APK
   - 选择APK → Next → Create new
   - 填写密钥库路径、密码、别名等信息，保存密钥文件
2. 配置签名：
   - 在`android/key.properties`中添加：
     ```properties
     storePassword=你的密钥库密码
     keyPassword=你的密钥密码
     keyAlias=你的密钥别名
     storeFile=密钥库文件路径
     ```
   - 修改`android/app/build.gradle`：
     ```gradle
     def keystoreProperties = new Properties()
     def keystorePropertiesFile = rootProject.file('key.properties')
     if (keystorePropertiesFile.exists()) {
       keystoreProperties.load(new FileInputStream(keystorePropertiesFile))
     }

     android {
       signingConfigs {
         release {
           keyAlias keystoreProperties['keyAlias']
           keyPassword keystoreProperties['keyPassword']
           storeFile file(keystoreProperties['storeFile'])
           storePassword keystoreProperties['storePassword']
         }
       }
       buildTypes {
         release {
           signingConfig signingConfigs.release
           minifyEnabled true
           shrinkResources true
         }
       }
     }
     ```
3. 执行打包命令：
   ```bash
   flutter clean
   flutter pub get
   flutter build apk --release
   ```

---

## 六、注意事项与后续优化
### 6.1 关键注意事项
1. **密钥安全**：不要将Supabase密钥、Coze API密钥提交到代码仓库
2. **权限申请**：安卓端需要申请相机、存储、网络权限，在`AndroidManifest.xml`中配置
3. **图片压缩**：上传前必须压缩图片，避免存储超限和上传超时
4. **错误处理**：所有网络请求都要添加try-catch，给用户友好的错误提示

### 6.2 后续优化方向
1. 实现家庭共享功能：添加家庭管理、权限控制
2. 集成3D虚拟试穿：使用Coze生成穿搭预览图
3. 添加穿搭历史记录、收藏功能
4. 集成推送通知：提醒清洗衣物、季节穿搭建议
5. 优化Coze工作流：添加更多判断逻辑，提高推荐准确率

---

## 七、下一步行动
1. 先完成**阶段1**的环境准备，创建Supabase和Coze项目
2. 执行SQL创建数据库表和存储桶
3. 按照3.2的步骤搭建两个核心Coze工作流
4. 开始Flutter项目开发，按阶段实现功能

需要我帮你补充某个部分的详细代码（如天气集成、图片上传、穿搭展示），或者帮你优化Coze工作流的Prompt吗？