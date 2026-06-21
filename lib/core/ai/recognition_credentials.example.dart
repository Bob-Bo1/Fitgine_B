/// 复制此文件为 `recognition_credentials.dart` 并填写你的 Coze 工作流信息。
/// 或使用 dart-define 注入：
/// ```bash
/// flutter run --dart-define=RECOGNITION_ENDPOINT=https://你的工作流.coze.site/run \
///             --dart-define=RECOGNITION_API_KEY=你的BearerToken
/// ```
class RecognitionCredentials {
  RecognitionCredentials._();

  static const String endpoint = 'https://YOUR_WORKFLOW.coze.site/run';
  static const String apiKey = '';

  static String get effectiveEndpoint =>
      String.fromEnvironment('RECOGNITION_ENDPOINT', defaultValue: endpoint);

  static String get effectiveApiKey =>
      String.fromEnvironment('RECOGNITION_API_KEY', defaultValue: apiKey);

  static bool get isConfigured =>
      effectiveEndpoint.trim().isNotEmpty && effectiveApiKey.trim().isNotEmpty;
}
