import 'recognition_runtime_cache.dart';

/// Coze 天气工作流 HTTP（与 [GarmentRecognitionService] 相同鉴权方式）。
///
/// 配置：`WEATHER_ENDPOINT`、`WEATHER_API_KEY`（`--dart-define` 或
/// `assets/recognition_runtime.json` 中与识别密钥同文件）。
class WeatherCredentials {
  WeatherCredentials._();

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
      final String? k = RecognitionRuntimeCache.stringValue('WEATHER_API_KEY');
      if (k != null) {
        _runtimeApiKey = k;
      }
      final String? e = RecognitionRuntimeCache.stringValue('WEATHER_ENDPOINT');
      if (e != null) {
        _runtimeEndpoint = e;
      }
    } catch (_) {}
  }

  static const String defaultEndpoint = '';

  static String get effectiveEndpoint {
    const String env = String.fromEnvironment(
      'WEATHER_ENDPOINT',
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
    const String env =
        String.fromEnvironment('WEATHER_API_KEY', defaultValue: apiKeyPlaceholder);
    final String trimmed = env.trim();
    if (trimmed.isNotEmpty) {
      return trimmed;
    }
    return (_runtimeApiKey ?? '').trim();
  }

  static bool get isConfigured =>
      effectiveEndpoint.isNotEmpty && effectiveApiKey.isNotEmpty;
}
