import 'package:flutter/foundation.dart';

import 'recognition_runtime_cache.dart';

/// Coze 一件穿搭推荐工作流 HTTP（与 [WeatherCredentials] 相同鉴权方式）。
///
/// 配置：`OUTFIT_RECOMMENDATION_ENDPOINT`、`OUTFIT_RECOMMENDATION_API_KEY`（`--dart-define` 或
/// `assets/recognition_runtime.json` 中与天气、识别同文件）。
class OutfitRecommendationCredentials {
  OutfitRecommendationCredentials._();

  static String? _runtimeApiKey;
  static String? _runtimeEndpoint;
  static bool _preloadAttempted = false;

  static Future<void> preloadRuntimeSecrets() async {
    if (_preloadAttempted) {
      return;
    }
    _preloadAttempted = true;
    try {
      await RecognitionRuntimeCache.ensureLoaded();
      final String? k =
          RecognitionRuntimeCache.stringValue('OUTFIT_RECOMMENDATION_API_KEY');
      if (k != null) {
        _runtimeApiKey = k;
      }
      final String? e =
          RecognitionRuntimeCache.stringValue('OUTFIT_RECOMMENDATION_ENDPOINT');
      if (e != null) {
        _runtimeEndpoint = e;
      }
    } catch (e, _) {
      if (kDebugMode) {
        debugPrint('[OutfitRec] 从 RecognitionRuntimeCache 注入失败: $e');
      }
    }
  }

  static const String defaultEndpoint = '';

  static String get effectiveEndpoint {
    const String env = String.fromEnvironment(
      'OUTFIT_RECOMMENDATION_ENDPOINT',
      defaultValue: defaultEndpoint,
    );
    final String t = env.trim();
    if (t.isNotEmpty) {
      return t;
    }
    return (_runtimeEndpoint ?? '').trim();
  }

  static const String apiKeyPlaceholder = '';

  static String get effectiveApiKey {
    const String env = String.fromEnvironment(
      'OUTFIT_RECOMMENDATION_API_KEY',
      defaultValue: apiKeyPlaceholder,
    );
    final String trimmed = env.trim();
    if (trimmed.isNotEmpty) {
      return trimmed;
    }
    return (_runtimeApiKey ?? '').trim();
  }

  static bool get isConfigured =>
      effectiveEndpoint.isNotEmpty && effectiveApiKey.isNotEmpty;
}
