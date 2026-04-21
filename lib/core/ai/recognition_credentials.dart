import 'dart:convert';

import 'package:flutter/services.dart';

/// 衣物图像识别接口（可由 Coze 工作流发布 HTTP、Supabase Edge Function 等转发）。
///
/// **请求（POST JSON）**
/// ```json
/// {
///   "image_base64": "<base64>",
///   "mime_type": "image/jpeg",
///   "user_id": "<当前用户 UUID>",
///   "garment_id": "<预生成衣物 UUID>",
///   "family_member_labels": ["爸爸","妈妈"],
///   "locale": "zh-CN"
/// }
/// ```
/// （后两项可选。）
///
/// **响应（JSON，可包一层 `data` / `result`）示例**
/// 工作流宜两阶段：先由原图生成主图（抠图/展示优化），再用主图产出属性；主图字段可与 `data` 并列或在 `data` 内。
/// ```json
/// {
///   "master_image_base64": "<png 或 jpeg base64，可选>",
///   "master_mime_type": "image/png",
///   "category": "衣服",
///   "name": "休闲T恤",
///   "type_detail": "衣服 - 休闲T恤",
///   "color": "白",
///   "material": "棉",
///   "seasons": ["夏"],
///   "styles": ["简约"],
///   "warmth": 0.55,
///   "size_label": "L",
///   "frequency": "高频",
///   "wash_status": "可直接穿着",
///   "confidence": 0.88
/// }
/// ```
/// 无主图时省略 `master_image_base64`，App 仅保存原图。
///
/// **方式 C（Android 调试推荐）**：`android/app/build.gradle.kts` 在 `compileFlutterBuild*`
/// 前把 `tool/recognition_secrets.json` 复制到 `assets/recognition_runtime.json`，启动时
/// [preloadRuntimeSecrets] 读入。解决 Android Studio `flutter run` 主机同步的 kernel
/// 不带 `String.fromEnvironment` 的问题。
///
/// 安全：不要把 Bearer Token 提交到公开仓库；构建后若 `assets/recognition_runtime.json`
/// 被覆盖为含真实 Token，勿提交该文件。
///
/// **方式 A**：`flutter run --dart-define=RECOGNITION_API_KEY=你的Token`
/// （JWT 里含 `=` 时，部分 IDE 会截断；若始终「未配置」请改用方式 B。）
///
/// **方式 B**：复制 `tool/recognition_secrets.json.example` 为
/// `tool/recognition_secrets.json`，填入 Token，在 **Additional run args** 写：
/// `--dart-define-from-file=tool/recognition_secrets.json`
///
/// 覆盖地址：`--dart-define=RECOGNITION_ENDPOINT=...`
class RecognitionCredentials {
  RecognitionCredentials._();

  static String? _runtimeApiKey;
  static bool _preloadAttempted = false;

  /// 从 Asset 读入 `assets/recognition_runtime.json`（由 Gradle 从 tool 复制）。须在 [main] 中 await。
  static Future<void> preloadRuntimeSecrets() async {
    if (_preloadAttempted) {
      return;
    }
    _preloadAttempted = true;
    try {
      final String raw =
          await rootBundle.loadString('assets/recognition_runtime.json');
      final Object? decoded = jsonDecode(raw);
      if (decoded is Map) {
        final Object? k = decoded['RECOGNITION_API_KEY'];
        if (k != null) {
          final String s = k.toString().trim();
          if (s.isNotEmpty) {
            _runtimeApiKey = s;
          }
        }
      }
    } catch (_) {
      // 资源缺失或格式错误时保持仅依赖 fromEnvironment
    }
  }

  /// Coze 工作流 HTTP 地址（默认已指向你的 `/run` 端点）。
  static const String endpoint = 'https://prmtzghgsk.coze.site/run';

  /// 若编译参数里显式传入空的 `RECOGNITION_ENDPOINT=`，`fromEnvironment` 会得到空串
  /// （不会回落到 [defaultValue]），此时仍使用 [endpoint]。
  static String get effectiveEndpoint {
    final String raw =
        String.fromEnvironment('RECOGNITION_ENDPOINT', defaultValue: endpoint);
    final String t = raw.trim();
    return t.isEmpty ? endpoint : t;
  }

  /// Coze `Authorization: Bearer <token>`：优先编译期 dart-define，否则为 [preloadRuntimeSecrets] 读入的值。
  static const String apiKey = '';

  static String get effectiveApiKey {
    const String env =
        String.fromEnvironment('RECOGNITION_API_KEY', defaultValue: apiKey);
    final String trimmed = env.trim();
    if (trimmed.isNotEmpty) {
      return trimmed;
    }
    return (_runtimeApiKey ?? '').trim();
  }

  /// 需同时配置地址与 Bearer，避免只填 URL 却向 Coze 发无 Token 请求。
  static bool get isConfigured =>
      effectiveEndpoint.trim().isNotEmpty && effectiveApiKey.trim().isNotEmpty;
}
