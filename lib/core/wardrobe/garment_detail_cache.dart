import 'dart:async';

import '../../data/models/garment.dart';
import '../cache/fitgenie_disk_cache.dart';

/// 单件衣物详情：内存 + 本机 JSON；在 [getById] 成功后写入，进详情时优先于列表行数据展示。
class GarmentDetailCache {
  GarmentDetailCache._();

  static final Map<String, Garment> _mem = <String, Garment>{};

  static String _memKey(String userId, String garmentId) => '$userId|$garmentId';

  static String _relativeFile(String userId, String garmentId) {
    final String safe = garmentId.replaceAll(RegExp(r'[/\\]'), '_');
    return 'wardrobe/${userId}_garment_$safe.json';
  }

  static Garment? get(String? userId, String? garmentId) {
    if (userId == null ||
        userId.isEmpty ||
        garmentId == null ||
        garmentId.isEmpty) {
      return null;
    }
    return _mem[_memKey(userId, garmentId)];
  }

  static void primeMemory(String userId, Garment g) {
    if (userId.isEmpty) {
      return;
    }
    _mem[_memKey(userId, g.id)] = g;
  }

  static Future<Garment?> loadPersisted(String userId, String garmentId) async {
    if (userId.isEmpty) {
      return null;
    }
    final Map<String, dynamic>? j = await FitgenieDiskCache.readJson(
      _relativeFile(userId, garmentId),
    );
    if (j == null) {
      return null;
    }
    try {
      return Garment.fromJson(j);
    } catch (_) {
      return null;
    }
  }

  static void put(String userId, Garment g) {
    if (userId.isEmpty) {
      return;
    }
    primeMemory(userId, g);
    unawaited(
      FitgenieDiskCache.writeJson(
        _relativeFile(userId, g.id),
        g.toJson(),
      ),
    );
  }

  static void clearMemory() {
    _mem.clear();
  }
}
