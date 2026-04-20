import '../../data/models/weather_snapshot.dart';

/// 最近一次成功拉取的天气，供衣橱首页与搭配页共用。
class WeatherSnapshotCache {
  WeatherSnapshotCache._();

  static WeatherSnapshot? lastSuccess;
  static DateTime? lastSuccessAt;

  static void update(WeatherSnapshot snapshot) {
    lastSuccess = snapshot;
    lastSuccessAt = DateTime.now();
  }

  static void clear() {
    lastSuccess = null;
    lastSuccessAt = null;
  }
}
