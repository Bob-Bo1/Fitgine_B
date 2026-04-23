import 'recognition_runtime_cache.dart';

/// 阿里云 DashScope（万相图像等）API Key。
///
/// 配置：`DASHSCOPE_API_KEY`（`--dart-define` 或与识别密钥同文件
/// `assets/recognition_runtime.json` / `tool/recognition_secrets.json`）。
///
/// 安全：勿将真实 Key 提交到公开仓库。
class DashScopeCredentials {
  DashScopeCredentials._();

  static String? _runtimeApiKey;
  static bool _preloadAttempted = false;

  /// 须在 [main] 中 await，与 [RecognitionCredentials.preloadRuntimeSecrets] 同序即可。
  static Future<void> preloadRuntimeSecrets() async {
    if (_preloadAttempted) {
      return;
    }
    _preloadAttempted = true;
    try {
      await RecognitionRuntimeCache.ensureLoaded();
      final String? k = RecognitionRuntimeCache.stringValue('DASHSCOPE_API_KEY');
      if (k != null) {
        _runtimeApiKey = k;
      }
    } catch (_) {}
  }

  static String get effectiveApiKey {
    const String env =
        String.fromEnvironment('DASHSCOPE_API_KEY', defaultValue: '');
    if (env.trim().isNotEmpty) {
      return env.trim();
    }
    return _runtimeApiKey?.trim() ?? '';
  }

  static bool get isConfigured => effectiveApiKey.isNotEmpty;
}
