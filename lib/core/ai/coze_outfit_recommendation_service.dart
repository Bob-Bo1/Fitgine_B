import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../data/models/outfit_recommendation_result.dart';
import 'outfit_recommendation_credentials.dart';

/// 用户中止穿搭推荐 HTTP 请求时使用；与 [CozeOutfitRecommendationService.run] 的 [cancelToken] 配对。
class OutfitRecommendationCancelToken {
  bool _cancelled = false;
  http.Client? _client;

  bool get isCancelled => _cancelled;

  void _attachClient(http.Client client) {
    _client = client;
    if (_cancelled) {
      client.close();
    }
  }

  /// 关闭 loading 前调用：尽力中断底层连接，使 [run] 尽快结束。
  void cancel() {
    if (_cancelled) {
      return;
    }
    _cancelled = true;
    try {
      _client?.close();
    } catch (_) {}
    _client = null;
  }

  void _detachClient() {
    _client = null;
  }
}

/// 调用 Coze 一件穿搭推荐工作流；POST 体为 `{ "payload": { ... } }`。
class CozeOutfitRecommendationService {
  CozeOutfitRecommendationService();

  static const Duration _timeout = Duration(seconds: 120);

  /// [rootPayload] 为 [OutfitRecommendationPayload.build] 的返回值。
  /// [cancelToken] 若在外部 [OutfitRecommendationCancelToken.cancel] 被调用，将关闭连接并返回 `ok: false`、`error: 已取消`。
  Future<OutfitRecommendationResult> run(
    Map<String, Object?> rootPayload, {
    OutfitRecommendationCancelToken? cancelToken,
  }) async {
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
    final http.Client client = http.Client();
    cancelToken?._attachClient(client);
    try {
      final http.Response res = await client
          .post(uri, headers: headers, body: body)
          .timeout(_timeout);
      cancelToken?._detachClient();
      if (cancelToken?.isCancelled == true) {
        return OutfitRecommendationResult(
          ok: false,
          error: '已取消',
        );
      }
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
    } on Object catch (_) {
      cancelToken?._detachClient();
      if (cancelToken?.isCancelled == true) {
        return OutfitRecommendationResult(
          ok: false,
          error: '已取消',
        );
      }
      return const OutfitRecommendationResult(
        ok: false,
        error: '网络异常，请稍后重试',
      );
    } finally {
      cancelToken?._detachClient();
      try {
        client.close();
      } catch (_) {}
    }
  }
}
