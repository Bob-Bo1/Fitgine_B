/// 复制为 `recognition_credentials.dart` 并填写（可将该文件加入 .gitignore）。
/// 或运行：`flutter run --dart-define=RECOGNITION_ENDPOINT=https://... --dart-define=RECOGNITION_API_KEY=...`
class RecognitionCredentials {
  RecognitionCredentials._();

  static const String endpoint = 'https://your-api.example.com/garment-recognize';
  static const String apiKey = '';

  static String get effectiveEndpoint =>
      String.fromEnvironment('RECOGNITION_ENDPOINT', defaultValue: endpoint);

  static String get effectiveApiKey =>
      String.fromEnvironment('RECOGNITION_API_KEY', defaultValue: apiKey);

  static bool get isConfigured => effectiveEndpoint.trim().isNotEmpty;
}
