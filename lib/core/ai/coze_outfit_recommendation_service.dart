import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../data/models/outfit_recommendation_result.dart';
import 'outfit_recommendation_credentials.dart';

/// 调用 Coze 一件穿搭推荐工作流；POST 体为 `{ "payload": { ... } }`。
class CozeOutfitRecommendationService {
  CozeOutfitRecommendationService();

  static const Duration _timeout = Duration(seconds: 120);

  /// [rootPayload] 为 [OutfitRecommendationPayload.build] 的返回值。
  Future<OutfitRecommendationResult> run(Map<String, Object?> rootPayload) async {
    if (!OutfitRecommendationCredentials.isConfigured) {
      throw StateError('Outfit recommendation endpoint not configured');
    }
    final Uri uri =
        Uri.parse(OutfitRecommendationCredentials.effectiveEndpoint.trim());
    final Map<String, String> headers = <String, String>{
      'Content-Type': 'application/json; charset=utf-8',
      'Accept': 'application/json',
    };
    final String k = OutfitRecommendationCredentials.effectiveApiKey.trim();
    if (k.isNotEmpty) {
      headers['Authorization'] = 'Bearer $k';
    }
    final String body = jsonEncode(<String, Object?>{
      'payload': rootPayload,
    });
    final http.Response res = await http
        .post(uri, headers: headers, body: body)
        .timeout(_timeout);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      return OutfitRecommendationResult(
        ok: false,
        error: '接口 HTTP ${res.statusCode}: ${res.body.length > 300 ? res.body.substring(0, 300) : res.body}',
      );
    }
    final dynamic decoded = jsonDecode(res.body);
    if (decoded is! Map<String, dynamic>) {
      return OutfitRecommendationResult(
        ok: false,
        error: '返回不是 JSON 对象',
      );
    }
    final OutfitRecommendationResult? parsed =
        OutfitRecommendationResult.tryParseRoot(decoded);
    if (parsed != null) {
      return parsed;
    }
    return OutfitRecommendationResult(
      ok: false,
      error: '无法解析为穿搭结果: ${res.body.length > 400 ? res.body.substring(0, 400) : res.body}',
    );
  }
}
