import 'dart:convert';

/// 工作流 `outfit_meta.items[]` 单条，供 App 展示衣物类型标签。
class OutfitMetaItem {
  const OutfitMetaItem({
    required this.garmentId,
    required this.category,
    this.garmentTypeTags = const <String>[],
  });

  final String garmentId;
  final String category;
  final List<String> garmentTypeTags;

  factory OutfitMetaItem.fromJson(Map<String, dynamic> m) {
    final List<String> tags = <String>[];
    final dynamic t = m['garment_type_tags'] ?? m['garmentTypeTags'];
    if (t is List) {
      for (final dynamic x in t) {
        if (x == null) {
          continue;
        }
        final String s = x.toString().trim();
        if (s.isNotEmpty && s != 'null') {
          tags.add(s);
        }
      }
    } else if (t != null) {
      final String s = t.toString().trim();
      if (s.isNotEmpty && s != 'null') {
        tags.add(s);
      }
    }
    return OutfitMetaItem(
      garmentId: (m['garment_id'] ?? m['garmentId'] ?? '').toString().trim(),
      category: (m['category'] ?? '').toString().trim(),
      garmentTypeTags: tags,
    );
  }

  Map<String, Object?> toJson() {
    return <String, Object?>{
      'garment_id': garmentId,
      'category': category,
      'garment_type_tags': garmentTypeTags,
    };
  }
}

/// 工作流 `outfit_meta`：场景、归属人、温暖度与逐件类型（与 Coze 返回 snake_case 一致）。
///
/// `outfit_styles`：大模型**穿搭风格识别**，元素**仅限** App 五场景词（居家、运动、正式、通勤、休闲），
/// **通常 1 个**，不确定时**最多 2 个**；客户端会再次过滤与截断。
class OutfitMeta {
  const OutfitMeta({
    this.scene,
    this.scenes = const <String>[],
    this.sceneDisplay,
    this.outfitStyles = const <String>[],
    this.memberLabel,
    this.warmthLabel,
    this.warmthSummary,
    this.items = const <OutfitMetaItem>[],
  });

  final String? scene;
  final List<String> scenes;
  final String? sceneDisplay;
  /// 工作流 `outfit_styles`：五场景子集，长度 0～2（工作流侧约定 1～2）。
  final List<String> outfitStyles;
  final String? memberLabel;
  final String? warmthLabel;
  final String? warmthSummary;
  final List<OutfitMetaItem> items;

  /// Coze 有时把 `outfit_styles` / `scenes` 打成 `null`、单个 string 或含 `null` 元素的数组；统一为字符串列表。
  static List<String> _coerceStringList(dynamic raw) {
    if (raw == null) {
      return <String>[];
    }
    if (raw is List) {
      final List<String> out = <String>[];
      for (final dynamic x in raw) {
        if (x == null) {
          continue;
        }
        final String t = x.toString().trim();
        if (t.isEmpty || t == 'null') {
          continue;
        }
        out.add(t);
      }
      return out;
    }
    final String t = raw.toString().trim();
    if (t.isEmpty || t == 'null') {
      return <String>[];
    }
    return <String>[t];
  }

  factory OutfitMeta.fromJson(Map<String, dynamic> m) {
    final List<String> scenes = _coerceStringList(m['scenes']);
    final List<OutfitMetaItem> items = <OutfitMetaItem>[];
    final dynamic ir = m['items'];
    if (ir is List) {
      for (final dynamic x in ir) {
        if (x is Map) {
          items.add(
            OutfitMetaItem.fromJson(
              Map<String, dynamic>.from(
                x.map((dynamic k, dynamic v) => MapEntry(k.toString(), v)),
              ),
            ),
          );
        }
      }
    }
    final List<String> outfitStyles =
        _coerceStringList(m['outfit_styles'] ?? m['outfitStyles']);
    return OutfitMeta(
      scene: m['scene']?.toString().trim().isEmpty == true
          ? null
          : m['scene']?.toString(),
      scenes: scenes,
      sceneDisplay: m['scene_display']?.toString().trim().isEmpty == true
          ? null
          : m['scene_display']?.toString(),
      outfitStyles: outfitStyles,
      memberLabel: m['member_label']?.toString().trim().isEmpty == true
          ? null
          : m['member_label']?.toString(),
      warmthLabel: m['warmth_label']?.toString().trim().isEmpty == true
          ? null
          : m['warmth_label']?.toString(),
      warmthSummary: m['warmth_summary']?.toString().trim().isEmpty == true
          ? null
          : m['warmth_summary']?.toString(),
      items: items,
    );
  }

  Map<String, Object?> toJson() {
    return <String, Object?>{
      if (scene != null) 'scene': scene,
      'scenes': scenes,
      if (sceneDisplay != null) 'scene_display': sceneDisplay,
      'outfit_styles': outfitStyles,
      if (memberLabel != null) 'member_label': memberLabel,
      if (warmthLabel != null) 'warmth_label': warmthLabel,
      if (warmthSummary != null) 'warmth_summary': warmthSummary,
      'items': items.map((OutfitMetaItem i) => i.toJson()).toList(),
    };
  }
}

/// Coze 一件穿搭工作流结束节点返回（或包在 `data` / `result` 外层，由服务解包）。
class OutfitRecommendationResult {
  const OutfitRecommendationResult({
    required this.ok,
    this.outfit,
    this.outfitMeta,
    this.error,
    this.warnings = const <String>[],
    this.contextEcho,
  });

  final bool ok;
  final OutfitBlock? outfit;
  final OutfitMeta? outfitMeta;
  final String? error;
  final List<String> warnings;
  final Map<String, Object?>? contextEcho;

  static String? _optError(dynamic e) {
    if (e == null) {
      return null;
    }
    if (e is String) {
      final String t = e.trim();
      if (t.isEmpty || t == 'null') {
        return null;
      }
      return t;
    }
    if (e is Map) {
      final Map<String, dynamic> m = Map<String, dynamic>.from(
        e.map((dynamic k, dynamic v) => MapEntry(k.toString(), v)),
      );
      for (final String k in <String>['message', 'msg', 'error', 'detail', 'code']) {
        final Object? v = m[k] as Object?;
        if (v != null) {
          final String t = v.toString().trim();
          if (t.isNotEmpty) {
            return t;
          }
        }
      }
      return jsonEncode(m);
    }
    final String s = e.toString().trim();
    if (s.isEmpty || s == 'null') {
      return null;
    }
    return s;
  }

  static List<String> _optWarnings(dynamic wraw) {
    if (wraw == null) {
      return <String>[];
    }
    if (wraw is List) {
      return wraw.map((dynamic x) => x.toString()).toList();
    }
    if (wraw is Map) {
      final List<String> out = <String>[];
      wraw.forEach((dynamic k, dynamic v) {
        out.add('${k.toString()}: ${v.toString()}');
      });
      if (out.isNotEmpty) {
        return out;
      }
    }
    final String t = wraw.toString().trim();
    if (t.isEmpty) {
      return <String>[];
    }
    return <String>[t];
  }

  /// `outfit_meta` 可能是对象、或整段 JSON 字符串（Coze 合并节点常见）。
  static Map<String, dynamic>? _outfitMetaMapFrom(dynamic om) {
    if (om == null) {
      return null;
    }
    if (om is Map<String, dynamic>) {
      return om;
    }
    if (om is Map) {
      return Map<String, dynamic>.from(
        om.map((dynamic k, dynamic v) => MapEntry(k.toString(), v)),
      );
    }
    if (om is String) {
      final String t = om.trim();
      if (t.isEmpty || t == 'null') {
        return null;
      }
      try {
        final dynamic d = jsonDecode(t);
        if (d is Map<String, dynamic>) {
          return d;
        }
        if (d is Map) {
          return Map<String, dynamic>.from(
            d.map((dynamic k, dynamic v) => MapEntry(k.toString(), v)),
          );
        }
      } catch (_) {}
    }
    return null;
  }

  static OutfitRecommendationResult fromJson(Map<String, dynamic> m) {
    final String? e = _optError(m['error']);
    OutfitBlock? ob;
    final dynamic o = m['outfit'] ?? m['Outfit'];
    if (o is Map) {
      ob = OutfitBlock.fromJson(
        Map<String, dynamic>.from(
          o.map(
            (dynamic k, dynamic v) => MapEntry(k.toString(), v),
          ),
        ),
      );
    }
    OutfitMeta? meta;
    final Map<String, dynamic>? metaMap =
        _outfitMetaMapFrom(m['outfit_meta'] ?? m['outfitMeta']);
    if (metaMap != null) {
      meta = OutfitMeta.fromJson(metaMap);
    }
    final List<String> w = _optWarnings(m['warnings']);
    Map<String, Object?>? echo;
    final dynamic c = m['context_echo'] ?? m['contextEcho'];
    if (c is Map) {
      echo = <String, Object?>{};
      c.forEach((dynamic k, dynamic v) {
        echo![k.toString()] = v as Object?;
      });
    }
    final bool success;
    if (e != null) {
      success = false;
    } else if (m['ok'] is bool) {
      success = m['ok'] as bool;
    } else {
      success = ob != null &&
          (ob.garmentIds.isNotEmpty || ob.reason.trim().isNotEmpty);
    }
    return OutfitRecommendationResult(
      ok: success,
      outfit: ob,
      outfitMeta: meta,
      error: e,
      warnings: w,
      contextEcho: echo,
    );
  }

  static OutfitRecommendationResult? tryParseRoot(Map<String, dynamic> root) {
    Map<String, dynamic> m = Map<String, dynamic>.from(root);
    for (int i = 0; i < 6; i++) {
      if (_looksLikeResult(m)) {
        return fromJson(m);
      }
      final String? s = m['result']?.toString() ?? m['output']?.toString();
      if (s != null && s.trim().startsWith('{')) {
        try {
          final dynamic d = jsonDecode(s);
          if (d is Map<String, dynamic>) {
            m = d;
            continue;
          }
          if (d is Map) {
            m = Map<String, dynamic>.from(
              d.map((dynamic k, dynamic v) => MapEntry(k.toString(), v)),
            );
            continue;
          }
        } catch (_) {}
      }
      final Map<String, dynamic>? next = _unwrap(m);
      if (next == null) {
        break;
      }
      m = next;
    }
    if (_looksLikeResult(m)) {
      return fromJson(m);
    }
    return null;
  }

  static bool _looksLikeResult(Map<String, dynamic> m) {
    return m.containsKey('outfit') || m.containsKey('ok') || m.containsKey('error');
  }

  static Map<String, dynamic>? _unwrap(Map<String, dynamic> m) {
    for (final String k in <String>['data', 'result', 'output', 'body']) {
      final dynamic v = m[k];
      if (v is Map<String, dynamic>) {
        return v;
      }
      if (v is Map) {
        return Map<String, dynamic>.from(
          v.map(
            (dynamic k2, dynamic v2) => MapEntry(k2.toString(), v2),
          ),
        );
      }
    }
    return null;
  }
}

class OutfitBlock {
  const OutfitBlock({
    this.title,
    this.garmentIds = const <String>[],
    this.bySlot = const <String, String?>{},
    this.reason = '',
  });

  final String? title;
  final List<String> garmentIds;
  final Map<String, String?> bySlot;
  final String reason;

  factory OutfitBlock.fromJson(Map<String, dynamic> m) {
    final List<String> ids = <String>[];
    final dynamic gi = m['garment_ids'] ?? m['garmentIds'] ?? m['clothes_ids'];
    if (gi is List) {
      for (final dynamic x in gi) {
        final String t = x.toString().trim();
        if (t.isNotEmpty) {
          ids.add(t);
        }
      }
    }
    final Map<String, String?> slots = <String, String?>{};
    final dynamic bs = m['by_slot'] ?? m['bySlot'];
    if (bs is Map) {
      bs.forEach((dynamic k, dynamic v) {
        slots[k.toString()] = v?.toString();
      });
    }
    return OutfitBlock(
      title: m['title']?.toString(),
      garmentIds: ids,
      bySlot: slots,
      reason: m['reason']?.toString() ?? '',
    );
  }
}
