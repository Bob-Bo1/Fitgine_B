import 'dart:convert';

/// Coze 一件穿搭工作流结束节点返回（或包在 `data` / `result` 外层，由服务解包）。
class OutfitRecommendationResult {
  const OutfitRecommendationResult({
    required this.ok,
    this.outfit,
    this.error,
    this.warnings = const <String>[],
    this.contextEcho,
  });

  final bool ok;
  final OutfitBlock? outfit;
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
