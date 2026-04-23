import 'dart:async';
import 'dart:convert';

import '../../data/models/garment.dart';
import '../cache/fitgenie_disk_cache.dart';

/// 衣帽库列表：内存 + 本机 JSON；与 Supabase 对齐在拉取后通过 [listContentSignature] 比较再更新 UI。
class WardrobeListCache {
  WardrobeListCache._();

  static final Map<String, _WardrobeListEntry> _map =
      <String, _WardrobeListEntry>{};

  static String _key(String? category, bool onlyWearable) =>
      '${category ?? 'all'}|${onlyWearable ? '1' : '0'}';

  static String _relativeFile(String userId, String? category, bool onlyWearable) {
    final String cat = category == null || category.isEmpty
        ? 'all'
        : category.replaceAll(RegExp(r'[/\\]'), '_');
    return 'wardrobe/${userId}_$cat-${onlyWearable ? 1 : 0}.json';
  }

  static List<Garment>? get(String? category, bool onlyWearable) {
    final _WardrobeListEntry? e = _map[_key(category, onlyWearable)];
    if (e == null) {
      return null;
    }
    return List<Garment>.from(e.garments);
  }

  static Future<List<Garment>?> loadPersisted(
    String userId,
    String? category,
    bool onlyWearable,
  ) async {
    final Map<String, dynamic>? j = await FitgenieDiskCache.readJson(
      _relativeFile(userId, category, onlyWearable),
    );
    if (j == null) {
      return null;
    }
    final List<dynamic>? items = j['garments'] as List<dynamic>?;
    if (items == null) {
      return null;
    }
    try {
      return items
          .map((dynamic e) {
            if (e is Map<String, dynamic>) {
              return Garment.fromJson(e);
            }
            if (e is Map) {
              return Garment.fromJson(
                e.map(
                  (dynamic k, dynamic v) => MapEntry(k.toString(), v),
                ),
              );
            }
            return null;
          })
          .whereType<Garment>()
          .toList();
    } catch (_) {
      return null;
    }
  }

  /// 仅从磁盘读入时填充会话内存，不重复写盘。
  static void primeMemory(
    String? category,
    bool onlyWearable,
    List<Garment> garments,
  ) {
    _map[_key(category, onlyWearable)] = _WardrobeListEntry(
      List<Garment>.from(garments),
    );
  }

  static void put(
    String? category,
    bool onlyWearable,
    List<Garment> garments, {
    String? userId,
  }) {
    _map[_key(category, onlyWearable)] = _WardrobeListEntry(
      List<Garment>.from(garments),
    );
    if (userId != null && userId.isNotEmpty) {
      unawaited(
        FitgenieDiskCache.writeJson(
          _relativeFile(userId, category, onlyWearable),
          <String, dynamic>{
            'v': 1,
            'garments': garments.map((Garment g) => g.toJson()).toList(),
          },
        ),
      );
    }
  }

  static void clearMemory() {
    _map.clear();
  }

  /// 同内容则列表页可不再 [setState]，避免无差异闪动。
  static String listContentSignature(List<Garment> list) {
    final List<Map<String, dynamic>> maps =
        list.map((Garment g) => g.toJson()).toList();
    maps.sort(
      (Map<String, dynamic> a, Map<String, dynamic> b) =>
          (a['id'] as String).compareTo(b['id'] as String),
    );
    return jsonEncode(maps);
  }
}

class _WardrobeListEntry {
  _WardrobeListEntry(this.garments);
  final List<Garment> garments;
}
