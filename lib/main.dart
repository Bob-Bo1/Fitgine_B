import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'app/fitgenie_app.dart';
import 'core/ai/dashscope_credentials.dart';
import 'core/ai/recognition_credentials.dart';
import 'core/ai/outfit_recommendation_credentials.dart';
import 'core/ai/recognition_runtime_cache.dart';
import 'core/ai/virtual_tryon_credentials.dart';
import 'core/ai/weather_credentials.dart';
import 'core/supabase/supabase_init.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await RecognitionCredentials.preloadRuntimeSecrets();
  await DashScopeCredentials.preloadRuntimeSecrets();
  await WeatherCredentials.preloadRuntimeSecrets();
  await OutfitRecommendationCredentials.preloadRuntimeSecrets();
  await VirtualTryonCredentials.preloadRuntimeSecrets();
  if (kDebugMode) {
    debugPrint(
      '[FitGenie] RECOGNITION_API_KEY 有效长度: ${RecognitionCredentials.effectiveApiKey.length} '
      '（编译期 fromEnvironment 可能为 0；Android 调试用 assets/recognition_runtime.json，见 recognition_credentials.dart）',
    );
    debugPrint(
      '[FitGenie] RECOGNITION_ENDPOINT 有效: '
      '${RecognitionCredentials.effectiveEndpoint.isEmpty ? "空" : "已设"} '
      '| isConfigured=${RecognitionCredentials.isConfigured}',
    );
    debugPrint(
      '[FitGenie] WEATHER isConfigured=${WeatherCredentials.isConfigured}',
    );
    debugPrint(
      '[FitGenie] OUTFIT_RECOMM isConfigured='
      '${OutfitRecommendationCredentials.isConfigured}',
    );
    if (!OutfitRecommendationCredentials.isConfigured) {
      final Map<String, dynamic>? m = RecognitionRuntimeCache.map;
      debugPrint(
        '[FitGenie] OUTFIT 诊断: cache 已加载=${m != null} '
        'hasEndpointKey=${m?.containsKey('OUTFIT_RECOMMENDATION_ENDPOINT') ?? false} '
        'hasApiKeyKey=${m?.containsKey('OUTFIT_RECOMMENDATION_API_KEY') ?? false} '
        'endpointLen=${OutfitRecommendationCredentials.effectiveEndpoint.length} '
        'apiKeyLen=${OutfitRecommendationCredentials.effectiveApiKey.length}',
      );
    }
    debugPrint(
      '[FitGenie] VIRTUAL_TRYON isConfigured=${VirtualTryonCredentials.isConfigured}',
    );
    debugPrint(
      '[FitGenie] DASHSCOPE_API_KEY 有效长度: ${DashScopeCredentials.effectiveApiKey.length}',
    );
  }
  await ensureSupabaseInitialized();
  runApp(const FitGenieApp());
}
