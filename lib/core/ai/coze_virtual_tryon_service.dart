import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../data/models/virtual_tryon_result.dart';
import 'virtual_tryon_credentials.dart';

/// 调用 Coze 虚拟试穿工作流；POST 体为 `{ "payload": { ... } }`。
class CozeVirtualTryonService {
  CozeVirtualTryonService();

  static const Duration _timeout = Duration(seconds: 120);

  /// [innerPayload] 为 [VirtualTryonPayload.build] 返回的 `payload` map（无外层 `payload` 键）。
  Future<VirtualTryonResult> run(Map<String, Object?> innerPayload) async {
    if (!VirtualTryonCredentials.isConfigured) {
      return const VirtualTryonResult(
        ok: false,
        rawError: '虚拟试穿工作流未配置（VIRTUAL_TRYON_COZE_URL / VIRTUAL_TRYON_API_KEY）',
      );
    }
    final Uri uri = Uri.parse(VirtualTryonCredentials.effectiveEndpoint.trim());
    final Map<String, String> headers = <String, String>{
      'Content-Type': 'application/json; charset=utf-8',
      'Accept': 'application/json',
    };
    final String k = VirtualTryonCredentials.effectiveApiKey.trim();
    if (k.isNotEmpty) {
      headers['Authorization'] = 'Bearer $k';
    }
    final String body = jsonEncode(<String, Object?>{
      'payload': innerPayload,
    });
    final http.Response res =
        await http.post(uri, headers: headers, body: body).timeout(_timeout);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      return VirtualTryonResult(
        ok: false,
        rawError: 'HTTP ${res.statusCode}: ${res.body.length > 300 ? res.body.substring(0, 300) : res.body}',
      );
    }
    final dynamic decoded = jsonDecode(res.body);
    if (decoded is! Map<String, dynamic>) {
      return const VirtualTryonResult(
        ok: false,
        rawError: '返回不是 JSON 对象',
      );
    }
    final VirtualTryonResult? parsed = VirtualTryonResult.tryParseRoot(decoded);
    if (parsed != null) {
      return parsed;
    }
    return VirtualTryonResult(
      ok: false,
      rawError: '无法解析虚拟试穿结果: ${res.body.length > 400 ? res.body.substring(0, 400) : res.body}',
    );
  }
}
