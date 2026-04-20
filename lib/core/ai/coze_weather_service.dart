import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../data/models/weather_snapshot.dart';
import '../weather/weather_snapshot_cache.dart';
import 'weather_credentials.dart';

/// 调用 Coze 天气工作流；带内存短时缓存与失败时回退到 [WeatherSnapshotCache]。
class CozeWeatherService {
  CozeWeatherService();

  static const Duration _ttl = Duration(minutes: 45);

  static String? _cacheKey;
  static WeatherSnapshot? _memorySnapshot;
  static DateTime? _memoryAt;

  /// [latitude] / [longitude] 与 [city] 至少提供一种（由工作流约定）。
  Future<WeatherSnapshot> fetch({
    double? latitude,
    double? longitude,
    String? city,
  }) async {
    if (!WeatherCredentials.isConfigured) {
      throw StateError('Weather endpoint not configured');
    }

    final String key = _locationCacheKey(
      latitude: latitude,
      longitude: longitude,
      city: city,
    );
    final DateTime now = DateTime.now();
    if (_cacheKey == key &&
        _memorySnapshot != null &&
        _memoryAt != null &&
        now.difference(_memoryAt!) < _ttl) {
      return _memorySnapshot!;
    }

    final Uri uri = Uri.parse(WeatherCredentials.effectiveEndpoint.trim());
    final Map<String, String> headers = <String, String>{
      'Content-Type': 'application/json; charset=utf-8',
      'Accept': 'application/json',
    };
    final String k = WeatherCredentials.effectiveApiKey.trim();
    if (k.isNotEmpty) {
      headers['Authorization'] = 'Bearer $k';
    }

    final Map<String, dynamic> body = <String, dynamic>{};
    if (latitude != null && longitude != null) {
      body['latitude'] = latitude;
      body['longitude'] = longitude;
    }
    if (city != null && city.trim().isNotEmpty) {
      body['city'] = city.trim();
    }

    try {
      final http.Response res = await http
          .post(uri, headers: headers, body: jsonEncode(body))
          .timeout(const Duration(seconds: 30));
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw Exception('天气接口 HTTP ${res.statusCode}: ${res.body}');
      }
      final dynamic decoded = jsonDecode(res.body);
      if (decoded is! Map<String, dynamic>) {
        throw FormatException('天气接口返回不是 JSON 对象: ${res.body}');
      }
      WeatherSnapshot.assertNoCozeWorkflowError(decoded);
      final WeatherSnapshot? parsed =
          WeatherSnapshot.tryParseResponseBody(decoded);
      if (parsed == null) {
        throw FormatException('天气接口 JSON 无法解析为 WeatherSnapshot: ${res.body}');
      }
      _cacheKey = key;
      _memorySnapshot = parsed;
      _memoryAt = now;
      WeatherSnapshotCache.update(parsed);
      return parsed;
    } catch (_) {
      final WeatherSnapshot? stale = WeatherSnapshotCache.lastSuccess;
      if (stale != null) {
        return stale;
      }
      rethrow;
    }
  }

  static String _locationCacheKey({
    double? latitude,
    double? longitude,
    String? city,
  }) {
    if (latitude != null && longitude != null) {
      return 'll:${latitude.toStringAsFixed(2)}:${longitude.toStringAsFixed(2)}';
    }
    if (city != null && city.trim().isNotEmpty) {
      return 'city:${city.trim()}';
    }
    return 'none';
  }
}
