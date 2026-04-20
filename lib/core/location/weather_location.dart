import 'dart:async';

import 'package:geolocator/geolocator.dart';

/// 用于请求 Coze 天气工作流的经纬度；失败时返回 null（调用方可用城市或占位）。
///
/// 模拟器上 GPS 可能长时间无 fix，[getCurrentPosition] 不设超时时会一直阻塞，
/// 导致衣橱首页天气区无限转圈；因此设置 [timeLimit] 并捕获异常。
Future<({double latitude, double longitude})?> tryGetWeatherCoordinates() async {
  try {
    final bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      return null;
    }
    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      return null;
    }
    final Position pos = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.medium,
        timeLimit: Duration(seconds: 12),
      ),
    );
    return (latitude: pos.latitude, longitude: pos.longitude);
  } on TimeoutException {
    return null;
  } catch (_) {
    return null;
  }
}
