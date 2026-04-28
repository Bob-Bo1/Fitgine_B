import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 主表 [assets/recognition_runtime.json]；Android 的 Gradle 可能覆盖为不含
/// [OUTFIT_RECOMMENDATION_*] 的旧内容，故再读 [assets/fitgenie_outfit_runtime.json] 做补充合并。
class RecognitionRuntimeCache {
  RecognitionRuntimeCache._();

  static const String _outfitRuntimeAsset = 'assets/fitgenie_outfit_runtime.json';
  static const Set<String> _outfitKeys = <String>{
    'OUTFIT_RECOMMENDATION_ENDPOINT',
    'OUTFIT_RECOMMENDATION_API_KEY',
    'VIRTUAL_TRYON_COZE_URL',
    'VIRTUAL_TRYON_API_KEY',
  };

  static Map<String, dynamic>? _map;
  static Future<void>? _loadFuture;

  static Future<void> ensureLoaded() async {
    _loadFuture ??= _loadInternal();
    await _loadFuture;
  }

  static Future<void> _loadInternal() async {
    if (_map != null) {
      return;
    }
    try {
      final String raw =
          await rootBundle.loadString('assets/recognition_runtime.json');
      final Object? decoded = jsonDecode(raw);
      if (decoded is Map) {
        _map = Map<String, dynamic>.from(
          decoded.map(
            (dynamic k, dynamic v) => MapEntry(k.toString(), v),
          ),
        );
      } else {
        _map = <String, dynamic>{};
      }
    } catch (e, _) {
      if (kDebugMode) {
        debugPrint('[RecognitionRuntimeCache] 主配置读取失败: $e');
      }
      _map = <String, dynamic>{};
    }
    await _mergeOutfitRuntime();
  }

  static Future<void> _mergeOutfitRuntime() async {
    final Map<String, dynamic> base = _map ??= <String, dynamic>{};
    try {
      final String raw = await rootBundle.loadString(_outfitRuntimeAsset);
      final Object? decoded = jsonDecode(raw);
      if (decoded is! Map) {
        return;
      }
      final Map<String, dynamic> overlay = Map<String, dynamic>.from(
        decoded.map(
          (dynamic k, dynamic v) => MapEntry(k.toString(), v),
        ),
      );
      for (final String key in _outfitKeys) {
        if (_nonEmptyString(base[key]) != null) {
          continue;
        }
        final Object? v = overlay[key];
        if (_nonEmptyString(v) == null) {
          continue;
        }
        base[key] = v;
      }
    } catch (e, _) {
      if (kDebugMode) {
        debugPrint('[RecognitionRuntimeCache] 穿搭补全 $_outfitRuntimeAsset: $e');
      }
    }
  }

  static String? _nonEmptyString(Object? v) {
    if (v == null) {
      return null;
    }
    final String t = v.toString().trim();
    return t.isEmpty ? null : t;
  }

  /// 已解析的整表；未加载或失败时为 null。
  static Map<String, dynamic>? get map => _map;

  static String? stringValue(String key) {
    final Object? v = _map?[key];
    if (v == null) {
      return null;
    }
    final String t = v.toString().trim();
    return t.isEmpty ? null : t;
  }
}
