import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../../data/models/garment_recognition_result.dart';
import 'recognition_credentials.dart';

/// 调用远程识别服务：POST JSON（契约见 [RecognitionCredentials]；平台侧清单见 `docs/coze_garment_recognition.md`）。
class GarmentRecognitionService {
  GarmentRecognitionService();

  Future<GarmentRecognitionResult> recognize({
    required Uint8List imageBytes,
    required String mimeType,
    required String userId,
    required String garmentId,
    List<String>? familyMemberLabels,
    String? locale,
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
    final Map<String, dynamic> payload = <String, dynamic>{
      'image_base64': base64Encode(imageBytes),
      'mime_type': mimeType,
      'user_id': userId,
      'garment_id': garmentId,
    };
    if (familyMemberLabels != null && familyMemberLabels.isNotEmpty) {
      payload['family_member_labels'] = familyMemberLabels;
    }
    if (locale != null && locale.trim().isNotEmpty) {
      payload['locale'] = locale.trim();
    }
    final String body = jsonEncode(payload);
    final http.Response res = await http
        .post(uri, headers: headers, body: body)
        .timeout(const Duration(seconds: 120));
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
