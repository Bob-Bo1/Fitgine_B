import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../../data/models/garment_recognition_result.dart';
import 'recognition_credentials.dart';

/// 调用远程识别服务：POST JSON
/// `{ "image_base64": "<base64>", "mime_type": "image/jpeg" }`
/// 响应为 JSON，解析规则见 [GarmentRecognitionResult.fromJson]。
class GarmentRecognitionService {
  GarmentRecognitionService();

  Future<GarmentRecognitionResult> recognize({
    required Uint8List imageBytes,
    required String mimeType,
  }) async {
    if (!RecognitionCredentials.isConfigured) {
      throw StateError('Recognition endpoint not configured');
    }
    final Uri uri = Uri.parse(RecognitionCredentials.effectiveEndpoint.trim());
    final Map<String, String> headers = <String, String>{
      'Content-Type': 'application/json; charset=utf-8',
      'Accept': 'application/json',
    };
    final String key = RecognitionCredentials.effectiveApiKey.trim();
    if (key.isNotEmpty) {
      headers['Authorization'] = 'Bearer $key';
    }
    final String body = jsonEncode(<String, dynamic>{
      'image_base64': base64Encode(imageBytes),
      'mime_type': mimeType,
    });
    final http.Response res = await http
        .post(uri, headers: headers, body: body)
        .timeout(const Duration(seconds: 90));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('识别接口 HTTP ${res.statusCode}: ${res.body}');
    }
    final dynamic decoded = jsonDecode(res.body);
    if (decoded is! Map<String, dynamic>) {
      throw FormatException('识别接口返回不是 JSON 对象: ${res.body}');
    }
    return GarmentRecognitionResult.fromJson(decoded);
  }
}
