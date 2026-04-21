import 'dart:convert';

import 'package:flutter/services.dart';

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
      final String raw =
          await rootBundle.loadString('assets/recognition_runtime.json');
      final Object? decoded = jsonDecode(raw);
      if (decoded is Map) {
        final Object? k = decoded['DASHSCOPE_API_KEY'];
        if (k != null) {
          final String s = k.toString().trim();
          if (s.isNotEmpty) {
            _runtimeApiKey = s;
          }
        }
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
